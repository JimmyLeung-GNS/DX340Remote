import Foundation
import CoreFoundation
import CoreBluetooth
#if os(iOS)
import UIKit
#endif
import Observation
import CryptoKit

@MainActor @Observable
// CoreBluetooth delivers these delegates on the explicitly configured .main queue.
// Check that legacy protocol assumption at runtime rather than ignoring actor isolation.
final class RemoteConnection: NSObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    private static let dispatchedStatus = "Playback request sent."
    private static let refreshTimeoutStatus = "Player update timed out. Refresh again."
    private static let lostReplyStatus = "No reply. Checking the player without repeating the action…"
    private static let mangoStoppedStatus = "Mango stopped. Try Local folders or refresh Mango’s music index."
    private(set) var mangoStopped = false
    var status = "Find your DX340 to connect directly over Bluetooth."
    var devices: [CBPeripheral] = []
    var authorized = false
    private var controlProposal = ControlProposal()
    private let journal = RequestJournal()
    private let diagnosticSessionId = UUID().uuidString
    var canRequestControl: Bool { !authorized && controlProposal.available && !pending.values.contains("REQUEST_CONTROL") }
    var state: [String: Any] = [:]
    var stateSampleId = ""
    private(set) var mangoTime: MangoTimerReading?
    @ObservationIgnored private(set) var mangoSample: MangoTimerSample?
    @ObservationIgnored var onMangoTime: (() -> Void)?
    @ObservationIgnored private var mangoTimeExpiry: Task<Void, Never>?
    @ObservationIgnored private var mangoTimeSupported = false
    #if os(iOS)
    @ObservationIgnored private var timerSubscription = MangoTimeSubscription()
    #endif

    private func clearMangoTime() {
        mangoTimeExpiry?.cancel()
        mangoTimeExpiry = nil
        mangoSample = nil
        #if os(watchOS)
        mangoCueAnchor = nil
        #endif
        if mangoTime != nil { mangoTime = nil }
    }

    private func receivedTime(_ reply: [String: Any], firstFrame: ContinuousClock.Instant) {
        #if os(watchOS)
        guard wrist.active, wrist.canControl else { return }
        #elseif os(iOS)
        guard !timerSubscription.suspended else { return }
        #endif
        let age = firstFrame.duration(to: .now)
        guard let value = MangoTimerReading.accept(reply, state: state, host: hostEpoch,
            enabled: authorized && visible && mangoTimeSupported, age: age) else { return }
        if let previous = mangoSample, firstFrame < previous.received { return }
        let sample = MangoTimerSample(reading: value, received: firstFrame)
        mangoTimeExpiry?.cancel()
        mangoSample = sample
        mangoTime = value
        #if os(watchOS)
        // A wrong Android start position must not pin the verses to the end.
        // Keep fractional cue scheduling when the two clocks already agree.
        let next = sample.cueAnchor(state: state, ageMs: stateAgeMs, keeping: mangoCueAnchor)
        if next != mangoCueAnchor { mangoCueAnchor = next }
        #endif
        onMangoTime?()
        mangoTimeExpiry = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: firstFrame + MangoTimerReading.lifetime, clock: .continuous) }
            catch { return }
            guard let self, !Task.isCancelled, self.mangoSample == sample else { return }
            self.mangoTime = value.last
            self.onMangoTime?()
        }
    }

    private var stateReceivedAt: ContinuousClock.Instant?
    var stateAgeMs: Int64? {
        guard let received = stateReceivedAt else { return nil }
        let age = received.duration(to: ContinuousClock.now).components
        return max(0, age.seconds * 1_000 + age.attoseconds / 1_000_000_000_000_000)
    }
    var sources: [[String: Any]] = []
    var library: [String: Any] = [:]
    var queue: [[String: Any]] = []
    var queueRevision = ""
    var queuePage: [String: Any] = [:]
    var queueLoading: Bool { activeQueueId.map { pending[$0] != nil } ?? false }
    @ObservationIgnored private var artworkRead = DeferredArtwork()
    private var playbackArt = PlaybackArtwork()
    var artwork: Data? { authorized ? playbackArt.image : nil }
    private var hostEpoch = ""
    private var manager: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var rx: CBCharacteristic?
    private var tx: CBCharacteristic?
    private var serial: UInt16 = 0
    private let writes = AcknowledgedWriteQueue<String>()
    private var writing: Bool { writes.busy }
    private var wantsConnection = false
    private var recovery = PlayerLinkRecovery()
    private var linkSetup = PlayerLinkSetup()
    private var stateCheck = PlayerStateCheck()
    private var actionCheck = PlayerActionCheck()
    private var requestSequence = RequestSequence()
    var volumeReadPending: Bool { actionCheck.waitingForLevel }
    var stateReadPending: Bool { stateCheck.waiting }
    private var retryTask: Task<Void, Never>?
    private var savedScan: UUID?
    private var quickSearch = false
    private var restoredTarget: CBPeripheral?
    private var discardedRestorations: [CBPeripheral] = []
    private var resumeOnOpen: Bool {
        get { UserDefaults.standard.bool(forKey: "resumeApprovedPlayer") }
        set { UserDefaults.standard.set(newValue, forKey: "resumeApprovedPlayer") }
    }
    private var approvedID: UUID? {
        UserDefaults.standard.string(forKey: "approvedPlayerId").flatMap { UUID(uuidString: $0) }
    }
    private var visibleWait = false
    private var connectionTimeout: Task<Void, Never>?
    private var connectionGeneration = 0
    private var connectionPhase = "idle" { didSet { journal.phase(connectionPhase) } }
    private var servicesInvalidated = false
    private var pendingQuickConnect = false
    private var discoveryGeneration = 0
    private var discoveryTimeout: Task<Void, Never>?
    private var approvalRetry = ApprovalRetry()
    private var approvalCheck: Task<Void, Never>?
    private var setupDeadline = ConnectionSetupDeadline()
    private var assistedPageUse = AssistedPageUse()
    private var setupTimeout: Task<Void, Never>?
    private let setupClockOrigin = ContinuousClock.now
    private var setupNowMs: Int64 {
        let elapsed = setupClockOrigin.duration(to: ContinuousClock.now).components
        return elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
    }
    private var writeTimeout: Task<Void, Never>?
    private var pending: [String: String] = [:]
    private let mutations = PlayerActionCheck.mutations
    var mutationPending: Bool { pending.values.contains { mutations.contains($0) } }
    private struct BrowseLocation { let source: String; let epoch: String; let parent: String? }
    private var browseLocations: [String: BrowseLocation] = [:]
    private var activeBrowseId: String?
    private struct QueueLocation { let source: String; let epoch: String; let offset: Int; let revision: String? }
    private var queueLocations: [String: QueueLocation] = [:]
    private var activeQueueId: String?
    var assistedBrowsing: Bool { library["uiAssisted"] as? Bool == true || (state["capabilities"] as? [String: Any])?["browseMode"] as? String == "ui-assisted" }
    private func isAssistedReady(_ snapshot: [String: Any]) -> Bool {
        let caps = snapshot["capabilities"] as? [String: Any] ?? [:]
        return caps[caps["browseMode"] as? String == "ui-assisted" ? "canBrowse" : "canBrowseFolders"] as? Bool == true
    }
    var assistedReady: Bool { authorized && isAssistedReady(state) }
    var sourceScope: String { (state["source"] as? String ?? "") + ":" + (state["sourceEpoch"] as? String ?? "") + ":" + ((state["capabilities"] as? [String: Any])?["browseMode"] as? String ?? "direct") }
    private var assembler = Reassembler()
    override init() {
        super.init()
        #if os(iOS)
        NotificationCenter.default.addObserver(self, selector: #selector(leavingRemote(_:)),
            name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(enteringRemote(_:)),
            name: UIApplication.didBecomeActiveNotification, object: nil)
        #endif
        journal.phase("idle")
        if let bytes = try? Data(contentsOf: snapshotURL()), bytes.count <= 262144, let saved = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            state = saved["state"] as? [String: Any] ?? [:]; sources = saved["sources"] as? [[String: Any]] ?? []; library = saved["library"] as? [String: Any] ?? [:]
            if library["loading"] as? Bool == true { library = [:] }
            if library["uiAssisted"] as? Bool == true { library["invalidated"] = true }
            status = "Cached metadata is stale. Connect to DX340 before controlling playback."
        }
        #if os(watchOS)
        manager = CBCentralManager(delegate: self, queue: .main)
        #else
        manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: "org.dx340.remote.central"])
        #endif
    }
    #if os(watchOS)
    private(set) var mangoCueAnchor: WatchCueAnchor?
    private var wrist = WatchLinkLifecycle()
    private var watchUpdates = WatchStateRefresh()
    private var visible: Bool { wrist.foreground }
    var watchStateVerified: Bool { wrist.canControl }
    private(set) var readerLink = WatchReaderLink()
    var readerRetrying: Bool {
        wantsConnection && resumeOnOpen && approvedID != nil &&
            (peripheral == nil || peripheral?.identifier == approvedID) &&
            ["retrying", "waiting", "connecting"].contains(connectionPhase)
    }

    func watchDidOpen() {
        guard wrist.open() else { return }
        // A watchOS suspension can delay the idle write's callback. Give
        // that same write a bounded wait on return. Never bypass its ACK.
        if writing, writeTimeout == nil, let p = peripheral { armWriteTimeout(p) }
        refreshOnForeground()
    }
    func watchDidDim() {
        let confirmed = wrist.canControl && authorized && wantsConnection && resumeOnOpen &&
            approvedID != nil && approvedID == peripheral?.identifier && !mutationPending && !servicesInvalidated
        guard wrist.dim() else { return }
        readerLink.dim(confirmed: confirmed, sample: stateSampleId)
        clearMangoTime()
        cancelLyrics()
        // Retire only state reads. A timeout or stale reply from the previous
        // wake must neither close a healthy link nor validate a new gesture.
        for id in pending.compactMap({ $0.value == "GET_STATE" ? $0.key : nil }) {
            pending[id] = nil
            stateCheck.clear(id)
            journal.finish(id: id, reason: "session_reset")
        }
        pauseWatchUpdates()
    }
    private func pauseWatchUpdates() {
        guard authorized, watchUpdates.enabled, !servicesInvalidated, !hostEpoch.isEmpty,
              let p = peripheral, p.state == .connected, rx != nil, tx?.isNotifying == true else { return }
        let id = requestSequence.next(bootstrap: false)
        guard id.hasPrefix("dx1-") else { return }
        // No app-level reply while the screen sleeps. Keep the normal ATT
        // acknowledgement and FIFO so a fast reopen always reads after this hint.
        let hint: [String: Any] = ["v": 1, "id": id, "type": WatchStateRefresh.idleTag, "hostEpoch": hostEpoch]
        guard let data = try? JSONSerialization.data(withJSONObject: hint),
              let frames = try? Wire.frames(data, capacity: min(512, p.maximumWriteValueLength(for: .withResponse)), id: serial),
              frames.count == 1 else { return }
        do {
            try writes.enqueue(frames, submission: WatchStateRefresh.idleTag)
            serial &+= 1
            pump()
        } catch { return } // Best effort. Never replace a queued command.
    }
    func watchDidClose() {
        watchDidDim()
        readerLink.release(retrying: false)
        pendingQuickConnect = false
        // Core Bluetooth can retain an approved, subscribed connection during
        // suspension. Leave setup, scanning and reconnect attempts foreground-only.
        let saved = wantsConnection && resumeOnOpen && approvedID != nil && approvedID == peripheral?.identifier
        let ready = manager.state == .poweredOn && peripheral?.state == .connected &&
            !servicesInvalidated && rx != nil && tx?.isNotifying == true
        if !wrist.background(authorized: authorized, saved: saved, ready: ready) {
            releaseLink()
        }
    }
    #else
    private var visible: Bool { UIApplication.shared.applicationState == .active }
    #endif
    var title: String { state["title"] as? String ?? "No track connected" }
    var artist: String { state["artist"] as? String ?? "" }
    func can(_ name: String) -> Bool { authorized && (state["capabilities"] as? [String: Any])?[name] as? Bool == true }
    // Local cache partition only. Never include this identifier in BLE requests or reports.
    private var coverScope: String {
        guard authorized, let id = peripheral?.identifier.uuidString else { return "" }
        return SHA256.hash(data: Data(("cover:" + id).utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
    var connectionSetup: [String: Any] {
        let phase: String
        if CBManager.authorization == .denied || CBManager.authorization == .restricted { phase = "permission" }
        else if manager?.state == .poweredOff { phase = "bluetoothOff" }
        else if authorized { phase = "connected" }
        else if canRequestControl { phase = "busy" }
        else { phase = connectionPhase }
        return ["phase": phase, "coverScope": coverScope, "savedName": UserDefaults.standard.string(forKey: "approvedPlayerName") ?? "Player",
                "hasSavedPlayer": approvedID != nil, "resumeOnOpen": resumeOnOpen]
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            if !authorized && ["bluetoothOff", "permission", "preparing", "unsupported"].contains(connectionPhase) { connectionPhase = "idle" }
            #if os(watchOS)
            // Remember the radio recovered even while the app was offscreen.
            // A saved link may resume on the next open, never in the background.
            guard visible else { return }
            #endif
            if connectionPhase != "searching" && savedScan == nil && central.isScanning { central.stopScan() }
            for device in discardedRestorations { central.cancelPeripheralConnection(device) }
            discardedRestorations = []
            if pendingQuickConnect {
                pendingQuickConnect = false
                if let old = restoredTarget { central.cancelPeripheralConnection(old); restoredTarget = nil }
                connectPlayer(); return
            }
            if let restored = restoredTarget {
                restoredTarget = nil
                if resumeOnOpen && approvedID == restored.identifier && !wantsConnection && !authorized {
                    startLink(restored, resume: true, restored: true)
                    return
                }
                central.cancelPeripheralConnection(restored)
            }
            if resumeSavedPlayer() { return }
            if connectionPhase == "idle" { status = "Bluetooth ready. Connect to your player." }
        } else {
            releaseLink()
            if central.state == .unauthorized { resumeOnOpen = false; pendingQuickConnect = false; connectionPhase = "permission"; status = "Allow Bluetooth access in iPhone Settings." }
            else if central.state == .poweredOff { pendingQuickConnect = false; connectionPhase = "bluetoothOff"; status = "Turn on Bluetooth to connect." }
            else if central.state == .unsupported { pendingQuickConnect = false; wantsConnection = false; connectionPhase = "unsupported"; status = "This device can’t use Bluetooth Low Energy. Use a compatible phone." }
            else { connectionPhase = "preparing"; status = "Preparing Bluetooth…" }
        }
    }
    private func stopDiscovery() {
        discoveryGeneration += 1; discoveryTimeout?.cancel(); discoveryTimeout = nil
        savedScan = nil; quickSearch = false
        if manager?.state == .poweredOn { manager.stopScan() }
    }
    func scan() { searchPlayers() }
    func searchPlayers() { disconnect(); discoverPlayers(automatic: false) }
    func connectPlayer() {
        guard !authorized, !canRequestControl, !["searching", "connecting", "retrying", "waiting", "approval", "busy", "switching"].contains(connectionPhase) else { return }
        guard manager.state == .poweredOn else {
            pendingQuickConnect = manager.state == .unknown || manager.state == .resetting
            connectionPhase = pendingQuickConnect ? "preparing" : (manager.state == .unauthorized ? "permission" : (manager.state == .unsupported ? "unsupported" : "bluetoothOff"))
            status = manager.state == .unsupported ? "Bluetooth is unavailable on this device." : "Allow Bluetooth access and turn on Bluetooth to connect."; return
        }
        if let id = approvedID,
           let device = manager.retrievePeripherals(withIdentifiers: [id]).first(where: { $0.identifier == id }) {
            startLink(device)
        } else { disconnect(); discoverPlayers(automatic: true) }
    }
    @discardableResult private func resumeSavedPlayer() -> Bool {
        guard PlayerLinkRecovery.canResumeOnOpen(wanted: resumeOnOpen, phase: connectionPhase),
              !authorized, !canRequestControl, manager.state == .poweredOn, let id = approvedID else { return false }
        if let device = manager.retrievePeripherals(withIdentifiers: [id]).first(where: { $0.identifier == id }) {
            startLink(device, resume: true)
        } else {
            recovery.beginSavedSearch()
            wantsConnection = true
            findSaved(id)
        }
        return true
    }
    private func discoverPlayers(automatic: Bool) {
        stopDiscovery(); cancelApprovalCheck()
        guard manager.state == .poweredOn else { status = "Enable Bluetooth and allow access to connect."; return }
        let generation = discoveryGeneration
        quickSearch = automatic
        devices = []; connectionPhase = "searching"; status = "Searching for compatible players…"
        manager.scanForPeripherals(withServices: [CBUUID(string: Wire.service)], options: nil)
        discoveryTimeout = Task {
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, discoveryGeneration == generation else { return }
            manager.stopScan(); discoveryTimeout = nil
            let choice = PlayerDiscovery.finish(found: devices.map { $0.identifier.uuidString }, remembered: UserDefaults.standard.string(forKey: "approvedPlayerId"))
            if automatic, let target = choice.target, let device = devices.first(where: { $0.identifier.uuidString == target }) { connect(device) }
            else {
                connectionPhase = devices.isEmpty ? "failed" : "choosing"
                status = devices.isEmpty ? "No compatible player found. Start Companion on your player, keep it nearby, then try again." : "Choose the player you want to control."
            }
        }
    }
    private func rememberApprovedPlayer() {
        guard let peripheral else { return }
        let name = (peripheral.name ?? "Player").unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !(0x202A...0x202E).contains($0.value) && !(0x2066...0x2069).contains($0.value) }
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: "approvedPlayerId")
        let label = String(String.UnicodeScalarView(name)).trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(label.isEmpty ? "Player" : String(label.prefix(60)), forKey: "approvedPlayerName")
        resumeOnOpen = true
        recovery.authorized()
    }
    private func cancelApprovalCheck() {
        approvalRetry.clear(); approvalCheck?.cancel(); approvalCheck = nil
    }
    private func awaitLocalApproval() {
        let ticket = approvalRetry.begin()
        guard approvalCheck == nil else { return }
        approvalCheck = Task {
            while !Task.isCancelled && approvalRetry.current(ticket) {
                try? await Task.sleep(for: .milliseconds(1500), clock: .continuous)
                guard !Task.isCancelled, approvalRetry.current(ticket) else { return }
                if approvalRetry.mayCheck(ticket: ticket, setupActive: setupDeadline.active, authorized: authorized, requestPending: pending.values.contains("AUTHORIZE")) { authorize() }
            }
        }
    }
    func connect(_ device: CBPeripheral) {
        guard manager.state == .poweredOn, ["searching", "choosing"].contains(connectionPhase),
              devices.contains(where: { $0 === device }) else { return }
        startLink(device)
    }
    private func startLink(_ device: CBPeripheral, resume: Bool = false, restored: Bool = false) {
        pendingQuickConnect = false
        let saved = approvedID == device.identifier
        if !saved { resumeOnOpen = false }
        releaseLink()
        recovery.begin(saved: saved, resume: resume)
        peripheral = device; device.delegate = self; wantsConnection = true
        beginConnection(device, restored: restored && saved)
    }
    func disconnect() {
        pendingQuickConnect = false
        resumeOnOpen = false
        if let restoredTarget, manager.state == .poweredOn { manager.cancelPeripheralConnection(restoredTarget) }
        restoredTarget = nil
        releaseLink()
        status = "Disconnected. Cached lists may be stale."
    }
    private func releaseLink(phase: String = "idle") {
        let old = peripheral
        peripheral = nil; wantsConnection = false
        old?.delegate = nil
        clearConnection(phase: phase)
        devices = []
        if let old, manager?.state == .poweredOn, old.state != .disconnected {
            manager.cancelPeripheralConnection(old)
        }
    }
    private func clearConnection(phase: String) {
        mangoTimeSupported = false
        #if os(iOS)
        timerSubscription.resetLink()
        #endif
        clearMangoTime()
        #if os(watchOS)
        readerLink.release(retrying: phase == "retrying")
        wrist.lostLink()
        watchUpdates = WatchStateRefresh()
        #endif
        visibleWait = false
        linkSetup.clear()
        artworkRead.clear()
        playbackArt.select(nil)
        cancelLyrics()
        journal.abandon(); stopDiscovery(); cancelApprovalCheck(); cancelSetupDeadline()
        servicesInvalidated = false; connectionPhase = phase; abandonAssistedPage()
        connectionGeneration += 1
        retryTask?.cancel(); retryTask = nil
        connectionTimeout?.cancel(); connectionTimeout = nil
        writeTimeout?.cancel(); writeTimeout = nil
        authorized = false; mangoStopped = false; controlProposal.clear(); assistedPageUse.clear()
        onLyricStateChanged?()
        let unfinished = clockRequests
        clockRequests.removeAll()
        for request in unfinished.values { request.ready(nil) }
        if library["loading"] as? Bool == true { library = [:] }
        stateCheck.clear(); actionCheck.clear(); requestSequence.clear(); stateSampleId = ""
        rx = nil; tx = nil; writes.clear(); pending = [:]; browseLocations = [:]; queueLocations = [:]
        activeBrowseId = nil; activeQueueId = nil; hostEpoch = ""; assembler.clear()
    }
    private func cancelSetupDeadline() { setupTimeout?.cancel(); setupTimeout = nil; setupDeadline.clear() }
    private func beginSetupDeadline() {
        guard !setupDeadline.active else { return }
        let ticket = setupDeadline.begin(at: setupNowMs)
        setupTimeout = Task {
            try? await Task.sleep(until: .now + .milliseconds(ConnectionSetupDeadline.timeoutMs), clock: .continuous)
            guard !Task.isCancelled else { return }
            expireSetupIfNeeded(ticket: ticket)
        }
    }
    @discardableResult private func expireSetupIfNeeded(ticket: UInt64? = nil) -> Bool {
        guard !authorized, setupDeadline.expired(at: setupNowMs, ticket: ticket) else { return false }
        let reason = ConnectionSetupDeadline.interrupted(phase: connectionPhase) ?? ConnectionSetupDeadline.message
        disconnect(); connectionPhase = "failed"; status = reason
        return true
    }
    #if os(iOS)
    // An app can lose focus during a refresh, or receive a grant for an
    // authorization started offscreen. Reconcile only the current link.
    private func syncMangoTime() {
        guard authorized, mangoTimeSupported, !servicesInvalidated,
              let p = peripheral, p.state == .connected, rx != nil, tx?.isNotifying == true else { return }
        switch timerSubscription.change(visible: visible, waiting: stateCheck.waiting, hasSpace: pending.count < 8) {
        case .pause: send("SUBSCRIBE_STATE", args: ["mangoTime": false])
        case .refresh:
            guard wantsConnection, resumeOnOpen, approvedID == p.identifier else { return }
            send("GET_STATE")
        case nil: break
        }
    }

    @objc private func enteringRemote(_ notification: Notification) {
        timerSubscription.suspended = false
        syncMangoTime()
    }
    #endif

    @objc private func leavingRemote(_ notification: Notification) {
        #if os(iOS)
        timerSubscription.suspended = true
        clearMangoTime()
        syncMangoTime()
        #endif
        if visibleWait { finishRecovery("Open Remote to reconnect.") }
    }
    private func beginConnection(_ device: CBPeripheral, step: PlayerLinkRecovery.Step = .direct,
                                 restored: Bool = false) {
        guard wantsConnection, manager.state == .poweredOn else { return }
        let pending = (step == .wait || step == .visibleWait) && device.state != .connected
        visibleWait = pending && step == .visibleWait
        if visibleWait && !visible {
            finishRecovery("Open Remote to reconnect.")
            return
        }
        connectionPhase = pending ? "waiting" : "connecting"
        if visibleWait { status = "Keep Remote open. Turn on Bluetooth on the player and reopen Companion if it stopped. Remote will wait up to 3 more minutes." }
        else { status = pending ? "If Companion stopped, reopen it once. Remote will try to reconnect automatically." : "Connecting…" }
        let connected = device.state == .connected
        linkSetup.begin(restoredConnected: restored && connected)
        if connected {
            discoverPlayer(device)
        } else {
            armConnectionTimeout(device, waiting: pending)
            if device.state == .disconnected { manager.connect(device) }
        }
    }
    private func armConnectionTimeout(_ device: CBPeripheral, waiting: Bool = false) {
        connectionTimeout?.cancel(); connectionGeneration += 1
        let generation = connectionGeneration
        let seconds = visibleWait ? PlayerLinkRecovery.visibleWaitSeconds :
            (waiting ? PlayerLinkRecovery.waitSeconds : recovery.timeoutSeconds)
        connectionTimeout = Task {
            try? await Task.sleep(for: .seconds(seconds), clock: .continuous)
            guard !Task.isCancelled, connectionGeneration == generation, self.peripheral === device else { return }
            recover(device, reason: "Connection timed out. Check phone control in Companion, then tap Connect.",
                    unavailable: device.state == .connecting || device.state == .disconnected)
        }
    }
    private func finishRecovery(_ message: String) {
        releaseLink(phase: "failed")
        status = message
    }
    private func recover(_ device: CBPeripheral, reason: String, unavailable: Bool = false) {
        guard peripheral === device else { return }
        #if os(watchOS)
        // A real loss during sleep retires the old lease. Opening the app
        // resumes the saved player once, without a background scan loop.
        guard visible else { releaseLink(); return }
        #endif
        let interrupted = ConnectionSetupDeadline.interrupted(phase: connectionPhase)
        let requested = wantsConnection && device.identifier == approvedID
        let step = recovery.afterLoss(samePlayer: requested,
            visible: visible, unavailable: unavailable)
        // Invalidate handles before asking CoreBluetooth to cancel the old connection.
        // A late disconnect must not clear a replacement scan, link or user cancellation.
        // Automatic loss must not look like an explicit Disconnect in reports.
        let retry = manager.state == .poweredOn && step != .stop
        releaseLink(phase: retry ? "retrying" : "failed")
        guard retry else {
            status = interrupted ?? reason
            return
        }
        wantsConnection = true
        status = "Reconnecting to your player…"
        if step == .findSaved {
            findSaved(device.identifier)
            return
        }
        let generation = connectionGeneration
        retryTask = Task {
            try? await Task.sleep(for: .milliseconds(step == .direct ? 300 : 1000), clock: .continuous)
            guard !Task.isCancelled, connectionGeneration == generation, wantsConnection,
                  manager.state == .poweredOn, device.identifier == approvedID else { return }
            retryTask = nil
            peripheral = device; device.delegate = self
            beginConnection(device, step: step)
        }
    }
    private func findSaved(_ id: UUID) {
        stopDiscovery()
        guard wantsConnection, id == approvedID, manager.state == .poweredOn else { return }
        let generation = discoveryGeneration
        savedScan = id; connectionPhase = "retrying"
        status = "Looking for your saved player nearby…"
        manager.scanForPeripherals(withServices: [CBUUID(string: Wire.service)], options: nil)
        discoveryTimeout = Task {
            try? await Task.sleep(for: .seconds(10), clock: .continuous)
            guard !Task.isCancelled, generation == discoveryGeneration, savedScan == id,
                  manager.state == .poweredOn, wantsConnection else { return }
            stopDiscovery()
            if let device = manager.retrievePeripherals(withIdentifiers: [id]).first(where: { $0.identifier == id }) {
                peripheral = device
                // Missing scan results still allow the final known-ID attempt.
                recover(device, reason: "Player unavailable. Reopen Companion and tap Connect.")
            } else { finishRecovery("Player unavailable. Reopen Companion and tap Connect.") }
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard central.isScanning else { return }
        if let id = savedScan {
            guard wantsConnection, id == peripheral.identifier, id == approvedID else { return }
            stopDiscovery()
            self.peripheral = peripheral; peripheral.delegate = self
            beginConnection(peripheral)
            return
        }
        guard connectionPhase == "searching" else { return }
        if !devices.contains(where: { $0.identifier == peripheral.identifier }) { devices.append(peripheral) }
        if quickSearch && peripheral.identifier == approvedID { startLink(peripheral) }
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === self.peripheral, wantsConnection, ["connecting", "waiting"].contains(connectionPhase),
              !servicesInvalidated, peripheral.state == .connected, central.state == .poweredOn else { return }
        discoverPlayer(peripheral)
    }
    private func discoverPlayer(_ peripheral: CBPeripheral) {
        guard linkSetup.accept(.connected) else { return }
        visibleWait = false
        connectionPhase = "connecting"
        armConnectionTimeout(peripheral)
        status = "Discovering the player…"; peripheral.delegate = self
        peripheral.discoverServices([CBUUID(string: Wire.service)])
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral, peripheral.state == .disconnected,
              ["connecting", "waiting"].contains(connectionPhase) else { return }
        recover(peripheral, reason: "Connection failed. Check phone control in Companion and tap Connect.",
                unavailable: (error as? CBError)?.code == .connectionTimeout)
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === self.peripheral, peripheral.state == .disconnected else { return }
        recover(peripheral, reason: "Disconnected. Reopen Companion and tap Connect.")
    }
    #if os(iOS)
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let candidates = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        let id = PlayerLinkRecovery.resumeTarget(wanted: resumeOnOpen, phase: connectionPhase,
            saved: UserDefaults.standard.string(forKey: "approvedPlayerId"), candidates: candidates.map { $0.identifier })
        restoredTarget = candidates.first(where: { $0.identifier == id })
        // CoreBluetooth calls this before updating power state. Do not discover,
        // reconnect or continue a system-restored scan until poweredOn.
        discardedRestorations = candidates.filter { $0 !== restoredTarget }
    }
    #endif
    func refreshOnForeground() {
        if expireSetupIfNeeded() || resumeSavedPlayer() { return }
        guard authorized, let p = peripheral, wantsConnection, resumeOnOpen,
              approvedID == p.identifier else { return }
        guard p.state == .connected, rx != nil, tx?.isNotifying == true else {
            // A subscription can disappear while iOS has us suspended.
            recover(p, reason: "Player updates stopped. Reconnect to refresh.")
            return
        }
        actionCheck.requireLevel()
        if !stateCheck.waiting { send("GET_STATE") }
    }
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard peripheral === self.peripheral, peripheral.state == .connected, !servicesInvalidated,
              invalidatedServices.contains(where: { $0.uuid == CBUUID(string: Wire.service) }) else { return }
        // Invalidate handles, authorization and queued mutations immediately.
        servicesInvalidated = true
        recover(peripheral, reason: "Player service changed. Connect again to refresh.")
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === self.peripheral, peripheral.state == .connected, !servicesInvalidated,
              connectionPhase == "connecting", wantsConnection, rx == nil, linkSetup.accept(.services) else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == CBUUID(string: Wire.service) }) else {
            recover(peripheral, reason: "Player service unavailable. Open Companion on your player."); return
        }
        peripheral.discoverCharacteristics([CBUUID(string: Wire.rx), CBUUID(string: Wire.tx)], for: service)
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === self.peripheral, peripheral.state == .connected, !servicesInvalidated,
              connectionPhase == "connecting", wantsConnection, rx == nil,
              service.uuid == CBUUID(string: Wire.service), peripheral.services?.contains(where: { $0 === service }) == true,
              linkSetup.accept(.characteristics) else { return }
        guard error == nil else { recover(peripheral, reason: "Service discovery failed."); return }
        rx = service.characteristics?.first(where: { $0.uuid == CBUUID(string: Wire.rx) })
        tx = service.characteristics?.first(where: { $0.uuid == CBUUID(string: Wire.tx) })
        guard rx != nil, let tx else { finishRecovery("This player is missing the required Bluetooth services."); return }
        if linkSetup.hasRestoredSubscription(notifying: tx.isNotifying) {
            beginHandshake()
        } else {
            // Normal and reconnected links require a protected CCC write.
            peripheral.setNotifyValue(true, for: tx)
        }
    }
    private static func isLinkLoss(_ error: Error?) -> Bool {
        guard let code = (error as? CBError)?.code else { return false }
        switch code {
        case .peripheralDisconnected, .notConnected, .connectionTimeout, .connectionFailed:
            return true
        default:
            return false
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral, characteristic === tx else { return }
        guard error == nil, characteristic.isNotifying else {
            // The subscription error can arrive before didDisconnect. Keep
            // pairing, permission and unclassified failures on the manual path.
            let savedTarget = wantsConnection && resumeOnOpen && approvedID == peripheral.identifier
            if authorized || recovery.canRecoverSubscription(phase: connectionPhase, currentTarget: savedTarget,
                                                             transportLost: Self.isLinkLoss(error)) {
                recover(peripheral, reason: "Bluetooth updates stopped. Reconnect to refresh.")
                return
            }
            resumeOnOpen = false
            finishRecovery("Pairing failed. Open phone setup in Companion and try again."); return
        }
        beginHandshake()
    }
    private func beginHandshake() {
        guard connectionTimeout != nil, connectionPhase == "connecting", wantsConnection,
              peripheral?.state == .connected, tx?.isNotifying == true,
              linkSetup.accept(.subscribed) else { return }
        connectionTimeout?.cancel(); connectionTimeout = nil
        beginSetupDeadline()
        send("HELLO", bootstrap: true)
    }
    // Clock indications have their own lane. They never become full player
    // observations and cannot acknowledge a playback action or refresh.
    @ObservationIgnored var onLyricStateChanged: (() -> Void)?
    @ObservationIgnored var onLyricClock: (([String: Any]) -> Void)?
    private struct ClockRequest {
        let token: String
        let enabled: Bool
        let ready: ([String: Any]?) -> Void
    }
    @ObservationIgnored private var clockRequests: [String: ClockRequest] = [:]
    func setLyricClock(key: String, token: String, enabled: Bool, ready: @escaping ([String: Any]?) -> Void = { _ in }) {
        guard authorized, pending.count < 8,
              !enabled || (state["lyricsClockKey"] as? String == key && !mutationPending) else {
            ready(nil); return
        }
        let previous = Set(pending.keys)
        send("SUBSCRIBE_STATE", args: ["lyricsClock": token, "key": key, "enabled": enabled])
        guard let id = pending.first(where: { !previous.contains($0.key) && $0.value == "SUBSCRIBE_STATE" })?.key else {
            ready(nil); return
        }
        clockRequests[id] = ClockRequest(token: token, enabled: enabled, ready: ready)
    }
    // Deliver directly to the requesting view, never through state restoration.
    private struct LyricsRequest {
        let owner: UUID?
        let id: String
        let key: String
        let field: String
        let version: String?
        let reply: ([String: Any]) -> Void
    }
    @ObservationIgnored private var lyricsRequest: LyricsRequest?
    func readLyrics(_ key: String, musicFile: Bool = false, version: String? = nil, owner: UUID? = nil, reply: @escaping ([String: Any]) -> Void) {
        let field = musicFile ? "musicLyricsKey" : "lyricsKey"
        guard authorized, key == state[field] as? String,
              key.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else {
            reply(["code": "EXPIRED_ITEM"]); return
        }
        guard !mutationPending, !pending.values.contains("GET_LYRICS"), !pending.values.contains("BROWSE") else {
            reply(["code": "UI_BUSY"]); return
        }
        var arguments: [String: Any] = ["key": key]
        if musicFile { arguments["musicFile"] = true }
        if let version {
            guard musicFile, version == "list" || version.range(of: "^[0-9a-f]{32}$", options: .regularExpression) != nil else {
                reply(["code": "INVALID_ARGUMENT"]); return
            }
            arguments["version"] = version
        }
        send("GET_LYRICS", args: arguments)
        guard let id = pending.first(where: { $0.value == "GET_LYRICS" })?.key else {
            reply(["code": "SOURCE_NOT_READY"]); return
        }
        lyricsRequest = LyricsRequest(owner: owner, id: id, key: key, field: field, version: version, reply: reply)
    }
    func cancelLyrics(for owner: UUID? = nil) {
        guard let request = lyricsRequest, owner == nil || request.owner == owner else { return }
        lyricsRequest = nil
        request.reply(["code": "EXPIRED_ITEM"])
    }
    private func lyricsResult(_ id: String, _ type: String, _ data: [String: Any]) {
        guard let request = lyricsRequest, id == request.id else { return }
        lyricsRequest = nil
        guard authorized, state[request.field] as? String == request.key else {
            request.reply(["code": "EXPIRED_ITEM"]); return
        }
        request.reply(lyricReply(type, data: data, key: request.key,
                                 musicFile: request.field == "musicLyricsKey", version: request.version))
    }
    private func retireQueue() {
        queue = []; queueRevision = ""; queuePage = [:]
        activeQueueId = nil; queueLocations = [:]
    }
    func send(_ type: String, args: [String: Any] = [:], bootstrap: Bool = false) {
        #if os(watchOS)
        guard visible, bootstrap || wrist.active else { return }
        guard !mutations.contains(type) || wrist.canControl else { return }
        #endif
        if expireSetupIfNeeded() { return }
        guard let p = peripheral, let _ = rx, p.state == .connected, bootstrap || authorized else { status = "Connect and authorize before controlling playback."; return }
        if library["invalidated"] as? Bool == true, type == "PLAY_ITEM" || (type == "BROWSE" && args["parent"] is String) {
            status = "This page expired. Browse the library again."; return
        }
        if let check = library["playlistCheckRevision"] as? String,
           type == "PLAY_ITEM" || (type == "BROWSE" && args["parent"] is String &&
               (args["parent"] as? String != "ui:check-playlist" || args["page"] as? Int != library["page"] as? Int ||
                args["revision"] as? String != check)) {
            status = "Check this playlist on the player first."; return
        }
        if type == "GET_STATE", stateCheck.waiting { return }
        guard pending.count < 8 else { status = "Wait for pending replies."; return }
        guard !mutations.contains(type) || !mutationPending else { status = "Wait for the current playback action to finish."; return }
        if type == "ADJUST_VOLUME" && volumeReadPending { status = "Checking player volume…"; return }
        let id = requestSequence.next(bootstrap: bootstrap)
        var payload = args
        if type == "AUTHORIZE" || type == "REQUEST_CONTROL" {
            payload[MusicLyricCompression.capability] = true
        }
        if type == "AUTHORIZE" || type == "REQUEST_CONTROL" || type == "GET_STATE" {
            #if os(iOS)
            payload["mangoTime"] = timerSubscription.enabled(visible: visible)
            #else
            payload["mangoTime"] = visible
            #endif
        }
        #if os(watchOS)
        if type == "AUTHORIZE" || type == "REQUEST_CONTROL" {
            payload["watchUpdates"] = true
            payload["watchLyrics"] = true
        }
        if type == "GET_STATE" { payload["watchRevision"] = watchUpdates.request(id) }
        #endif
        if type == "PLAY_ITEM", assistedReady, library["uiAssisted"] as? Bool == true,
           AssistedPageUse.tracks(source: state["source"] as? String ?? "", item: args["item"] as? String ?? "",
                assisted: true, requestedRevision: args["revision"] as? String ?? "", pageRevision: library["revision"] as? String ?? "") {
            payload["renewPage"] = true
        }
        let request: [String: Any] = ["v": 1, "id": id, "type": type, "hostEpoch": hostEpoch, "source": state["source"] ?? "", "sourceEpoch": state["sourceEpoch"] ?? "", "args": payload]
        journal.begin(id: id, operation: type, source: state["source"] as? String ?? "")
        do {
            let data = try JSONSerialization.data(withJSONObject: request, options: [.sortedKeys])
            let frames = try Wire.frames(data, capacity: min(512, p.maximumWriteValueLength(for: .withResponse)), id: serial)
            guard writes.pendingCount + frames.count <= 12000 else { journal.finish(id: id, reason: "send_failed"); status = "Too many queued messages."; return }
            if type == "BROWSE" || mutations.contains(type) { mangoStopped = false }
            serial &+= 1; pending[id] = type
            actionCheck.begin(id, operation: type)
            if type == "GET_STATE" {
                stateCheck.begin(id)
                #if os(watchOS)
                wrist.requestedState(id)
                #endif
            }
            if type == "PLAY_ITEM" {
                // A folder, playlist or album choice can replace the entire queue.
                retireQueue()
                assistedPageUse.begin(id: id, source: state["source"] as? String ?? "", epoch: state["sourceEpoch"] as? String ?? "",
                                      revision: library["revision"] as? String ?? "",
                                      assisted: AssistedPageUse.tracks(source: state["source"] as? String ?? "", item: args["item"] as? String ?? "",
                                        assisted: assistedBrowsing, requestedRevision: args["revision"] as? String ?? "", pageRevision: library["revision"] as? String ?? ""))
            }
            if type == "GET_QUEUE" { queueLocations[id] = QueueLocation(source: state["source"] as? String ?? "", epoch: state["sourceEpoch"] as? String ?? "", offset: args["offset"] as? Int ?? 0, revision: args["revision"] as? String); activeQueueId = id }
            if type == "BROWSE" {
                browseLocations[id] = BrowseLocation(source: state["source"] as? String ?? "", epoch: state["sourceEpoch"] as? String ?? "", parent: args["parent"] as? String)
                activeBrowseId = id; library = ["loading": true]; status = "Loading library…"
            }
            try writes.enqueue(frames, completion: id, submission: id)
            #if os(iOS)
            timerSubscription.enqueued(type, enabled: payload["mangoTime"] as? Bool)
            #endif
            pump()
            let replyBudget = ReplyBudget.milliseconds(type, item: args["item"] as? String,
                                                       gridReturn: args["appleGridReturn"] as? Bool == true,
                                                       musicFile: args["musicFile"] as? Bool == true)
            let started = setupNowMs
            Task {
                try? await Task.sleep(for: .milliseconds(replyBudget), clock: .continuous)
                while !Task.isCancelled, type == "GET_LYRICS", pending[id] == type, authorized,
                      let read = lyricsRequest, read.id == id, read.field == "musicLyricsKey",
                      read.version != "list", state[read.field] as? String == read.key {
                    let delay = assembler.musicFileWaitMs(id: id, host: hostEpoch, key: read.key,
                                                         elapsedMs: setupNowMs - started)
                    guard delay > 0 else { break }
                    try? await Task.sleep(for: .milliseconds(delay), clock: .continuous)
                }
                guard !Task.isCancelled, pending.removeValue(forKey: id) != nil else { return }
                #if os(iOS)
                defer { syncMangoTime() }
                #endif
                journal.finish(id: id, reason: "timeout")
                commandFinished(type)
                if type == "GET_ARTWORK" { return }
                if type == "SUBSCRIBE_STATE" {
                    clockRequests.removeValue(forKey: id)?.ready(nil)
                    return
                }
                if type == "GET_LYRICS" {
                    lyricsResult(id, "ERROR", ["code": "SOURCE_TIMEOUT"]); return
                }
                if bootstrap { recover(p, reason: "Approval check interrupted. Tap Connect to try again."); return }
                if type == "GET_STATE" {
                    switch stateCheck.expired(id, approvedLink: authorized && resumeOnOpen && wantsConnection,
                                              otherPending: !pending.isEmpty) {
                    case .recover: recover(p, reason: "The player stopped responding. Connect again to refresh.")
                    case .inconclusive: status = Self.refreshTimeoutStatus
                    case .noChange, .freshState: break
                    }
                    return
                }
                retireAssistedPage(id); browseLocations[id] = nil; queueLocations[id] = nil
                if id == activeBrowseId { library = [:] }
                switch actionCheck.expired(id, approvedLink: authorized && wantsConnection && resumeOnOpen &&
                                           p === peripheral && approvedID == p.identifier, readPending: stateCheck.waiting) {
                case .reconnect:
                    // Clear any unsent frames with the old connection.
                    recover(p, reason: "Bluetooth write interrupted. Check the player before trying again.")
                case .read:
                    status = Self.lostReplyStatus
                    send("GET_STATE")
                case .none:
                    status = stateCheck.waiting ? Self.lostReplyStatus : "No reply. Check the player before trying again."
                }
            }
        } catch {
            pending[id] = nil
            commandFinished(type)
            actionCheck.finish(id)
            stateCheck.clear(id)
            journal.finish(id: id, reason: "send_failed")
            if bootstrap { recover(p, reason: "Connection interrupted. Connect again."); return }
            retireAssistedPage(id); browseLocations[id] = nil; queueLocations[id] = nil
            if id == activeBrowseId { library = [:]; activeBrowseId = nil }
            if id == activeQueueId { activeQueueId = nil }
            status = "Cannot encode Bluetooth message."
        }
    }
    private func pump() {
        guard let p = peripheral, let rx, let frame = writes.next() else { return }
        p.writeValue(frame, for: rx, type: .withResponse)
        if let id = writes.submitted() {
            #if os(watchOS)
            if id == WatchStateRefresh.idleTag {
                // This single-frame hint has no application-level timeout.
                // A quick reopen may already have queued a fresh read behind it.
                if wrist.active { armWriteTimeout(p) }
                return
            }
            #endif
            journal.writeSubmitted(id: id)
        }
        armWriteTimeout(p)
    }
    private func armWriteTimeout(_ p: CBPeripheral) {
        writeTimeout?.cancel()
        writeTimeout = Task {
            try? await Task.sleep(for: .seconds(10), clock: .continuous)
            if !Task.isCancelled && writing { recover(p, reason: "Bluetooth write timed out. Refresh before retrying.") }
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral, characteristic === rx, writing else { return }
        writeTimeout?.cancel(); writeTimeout = nil
        if error != nil { recover(peripheral, reason: "Write failed. Reconnect before retrying.") }
        else {
            if let id = writes.acknowledge() {
                journal.writeAcknowledged(id: id)
                stateCheck.acknowledge(id)
                actionCheck.delivered(id)
            }
            pump()
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === self.peripheral, characteristic === tx else { return }
        guard error == nil, let bytes = characteristic.value else { recover(peripheral, reason: "Bluetooth read failed."); return }
        do {
            if let value = try assembler.acceptTimed(bytes) {
                try receive(value.bytes, firstFrame: ContinuousClock.now - .seconds(value.assembly))
            }
        }
        catch { disconnect(); status = "Invalid Bluetooth reply. Reconnect." }
    }
    func authorize() {
        guard !authorized, !hostEpoch.isEmpty, pending.isEmpty, !expireSetupIfNeeded() else { return }
        controlProposal.clear()
        send("AUTHORIZE", bootstrap: true)
    }
    func readQueue(offset: Int = 0) {
        send("GET_QUEUE", args: ["offset": offset, "revision": offset == 0 ? NSNull() : queueRevision as Any])
    }
    func requestControl() {
        guard canRequestControl, pending.isEmpty, !expireSetupIfNeeded(), let revision = controlProposal.consume() else { return }
        connectionPhase = "switching"
        #if os(watchOS)
        status = "Requesting control on this Watch…"
        #else
        status = "Requesting control on this phone…"
        #endif
        send("REQUEST_CONTROL", args: ["ownershipRevision": revision], bootstrap: true)
        if connectionPhase == "switching", !pending.values.contains("REQUEST_CONTROL") {
            finishRecovery("The player couldn’t confirm control. Connect again.")
        }
    }
    func browse(parent: String? = nil, page: Int = 0, section: String? = nil, knownCovers: [String]? = nil,
                songQuery: String? = nil) {
        var args: [String: Any] = ["parent": parent.map { $0 as Any } ?? NSNull(), "page": page,
                                   "revision": parent == nil ? NSNull() : (library["revision"] ?? state["sourceEpoch"] ?? "")]
        if parent == "ui:check-playlist", let check = library["playlistCheckRevision"] as? String {
            args["revision"] = check
        }
        if let section { args["section"] = section }
        if let songQuery { args["songQuery"] = songQuery }
        if canReopenAppleLibrary && can("appleGridReturn") &&
            ReplyBudget.supportsGridReturn(section: section, page: page, root: parent == nil) {
            args["appleGridReturn"] = true
        }
        if let knownCovers { args["knownCovers"] = Array(knownCovers.prefix(96)) }
        send("BROWSE", args: args)
    }
    private func abandonAssistedPage() {
        // A pending browse has no cached page to retain after its request dies.
        if library["loading"] as? Bool == true { library = [:] }
        if assistedPageUse.abandon(source: state["source"] as? String ?? "", epoch: state["sourceEpoch"] as? String ?? "", revision: library["revision"] as? String ?? "") || library["uiAssisted"] as? Bool == true {
            library["invalidated"] = true
        }
    }
    private func retireAssistedPage(_ id: String, renewal: [String: Any]? = nil) {
        let source = state["source"] as? String ?? "", epoch = state["sourceEpoch"] as? String ?? ""
        guard assistedPageUse.finish(id: id, source: source, epoch: epoch, revision: library["revision"] as? String ?? "") else { return }
        if assistedReady, let renewal, let fresh = MangoRenewal.updated(library: library, renewal: renewal, source: source, epoch: epoch) {
            library = fresh
        } else {
            library["invalidated"] = true
        }
    }
    /// User-initiated export only; excluded from the ordinary observed Flutter snapshot.
    func diagnostics() throws -> Data {
        var report = journal.report()
        report["modelInstanceId"] = diagnosticSessionId
        #if os(watchOS)
        report["platform"] = "watchos"
        #else
        report["platform"] = "ios"
        #endif
        report["authorized"] = authorized
        report["connectionPhase"] = connectionSetup["phase"]
        report["timingScope"] = "Native send start to first CoreBluetooth withResponse write invocation, last successful ATT request-write response callback, protocol ACCEPTED, and matched decoded reply measured separately. Includes encoding, queue and callback delay; reply also includes reassembly. No UI-tap or acoustic timing."
        report["privacy"] = "Current model instance only. No music metadata, arguments, Bluetooth identities or credentials. Process restart clears this history."
        return try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    }
    private func receive(_ value: Data, firstFrame: ContinuousClock.Instant) throws {
        if expireSetupIfNeeded() { return }
        guard let reply = try JSONSerialization.jsonObject(with: value) as? [String: Any], reply["v"] as? Int == 1,
              let type = reply["type"] as? String, let payload = reply["data"] as? [String: Any] else { throw WireError.malformed }
        #if os(watchOS)
        var data = payload
        #else
        let data = payload
        #endif
        let id = reply["id"] as? String ?? "", operation = pending[id], location = browseLocations[id]
        if type == "MANGO_TIME" {
            receivedTime(reply, firstFrame: firstFrame)
            return
        }
        if type == "LYRICS_CLOCK" {
            if authorized, reply["id"] as? String == "", !hostEpoch.isEmpty,
               reply["hostEpoch"] as? String == hostEpoch { onLyricClock?(data) }
            return
        }
        if type == "CONTROL_CHANGED" {
            if authorized, reply["hostEpoch"] as? String == hostEpoch, data["code"] as? String == "CONTROL_MOVED" {
                disconnect(); connectionPhase = "moved"
                status = "Control moved to another device. Music stays on your player."
            }
            return
        }
        let route = HostReplyGate.classify(type: type, operation: operation, expectedHost: hostEpoch,
            replyHost: reply["hostEpoch"] as? String ?? "", authorized: authorized)
        if route == .ignore { return }
        if route == .reconnect {
            disconnect(); connectionPhase = "failed"
            status = HostReplyGate.changedMessage; return
        }
        #if os(iOS)
        // The read slot is only available after the terminal reply clears
        // stateCheck. An ATT acknowledgement alone must never retry a read.
        defer { if operation != nil && type != "ACCEPTED" { syncMangoTime() } }
        #endif
        #if os(watchOS)
        if authorized, type == "RESULT", operation == "GET_STATE", data["state"] == nil,
           let fresh = watchUpdates.refreshed(data, id: id, current: state) {
            data["state"] = fresh
        }
        #endif
        if type != "ACCEPTED" { stateCheck.clear(id) }
        if type == "ACCEPTED" { actionCheck.delivered(id) } else { actionCheck.finish(id) }
        stateCheck.heardFromPlayer(stateUpdated: type == "STATE_CHANGED" || data["state"] is [String: Any])
        journal.reply(id: id, type: type, outcome: data["outcome"] as? String ?? "", error: data["code"] as? String ?? "")
        let queueLocation = queueLocations[id]
        if type != "ACCEPTED" { queueLocations[id] = nil }
        if type != "ACCEPTED", let completed = pending.removeValue(forKey: id) {
            commandFinished(completed)
        }
        if type != "ACCEPTED", reply["hostEpoch"] as? String == hostEpoch {
            let renew = type == "RESULT" && operation == "PLAY_ITEM" && data["outcome"] as? String == "dispatched"
            retireAssistedPage(id, renewal: renew ? data["renewal"] as? [String: Any] : nil)
        }
        if operation == "SUBSCRIBE_STATE" {
            if type != "ACCEPTED", let clock = clockRequests.removeValue(forKey: id) {
                journal.markTerminalApplied(id: id)
                let enabled = data["enabled"] as? NSNumber
                let accepted = authorized && type == "RESULT" && data["lyricsClock"] as? String == clock.token &&
                    enabled.map { isBoolean($0) && $0.boolValue == clock.enabled } == true
                clock.ready(accepted ? data : nil)
            }
            return
        }
        if operation == "GET_LYRICS" {
            if type != "ACCEPTED" {
                journal.markTerminalApplied(id: id)
                lyricsResult(id, type, data)
            }
            return
        }
        if route == .hello { journal.markTerminalApplied(id: id); controlProposal.clear(); hostEpoch = reply["hostEpoch"] as? String ?? ""; authorize(); return }
        if type == "ERROR", operation == "HELLO" {
            journal.markTerminalApplied(id: id)
            resumeOnOpen = false
            finishRecovery(errorMessage(data["code"] as? String ?? "Source error")); return
        }
        if let operation, operation == "AUTHORIZE" || operation == "REQUEST_CONTROL" {
            let code = data["code"] as? String ?? ""
            let grant = data["authorized"] as? NSNumber
            let granted = grant.map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false
            let decision = controlProposal.reply(operation: operation, type: type, granted: granted, code: code,
                                                 replyHost: reply["hostEpoch"] as? String ?? "", expectedHost: hostEpoch,
                                                 value: data["ownershipRevision"] as? String ?? "")
            switch decision {
            case .pending: return
            case .failed:
                journal.markTerminalApplied(id: id)
                resumeOnOpen = false
                let message = ["STALE_CONTROL", "CONTROL_REQUEST_USED"].contains(code)
                    ? errorMessage(code) : "The player couldn’t confirm control. Connect again."
                finishRecovery(message); return
            case .offer, .approval:
                #if os(watchOS)
                readerLink.release(retrying: false)
                #endif
                resumeOnOpen = false; wantsConnection = false
                if decision == .offer {
                    cancelApprovalCheck(); connectionPhase = "busy"
                } else {
                    connectionPhase = "approval"; awaitLocalApproval()
                }
                status = errorMessage(code); journal.markTerminalApplied(id: id); return
            case .granted:
                authorized = true; cancelSetupDeadline(); cancelApprovalCheck()
                mangoTimeSupported = (data["mangoTime"] as? NSNumber).map { isBoolean($0) && $0.boolValue } == true
                #if os(watchOS)
                if readerLink.checkingWake { readerLink.release(retrying: false) }
                watchUpdates.grant(data)
                wrist.receivedGrant(withState: data["state"] is [String: Any])
                #endif
                requestSequence.install(data["requestSeries"] as? String, position: data["requestCursor"] as? String)
                rememberApprovedPlayer(); connectionPhase = "connected"
                wantsConnection = true; status = "Connected to player"
                #if os(watchOS)
                if !wrist.active { pauseWatchUpdates() }
                #endif
            }
        }
        if type == "ERROR" {
            if reply["hostEpoch"] as? String == hostEpoch, let fresh = data["state"] as? [String: Any] {
                applyState(fresh, firstFrame: firstFrame, notifyLibraryChange: false)
                if let list = data["sources"] as? [[String: Any]] { sources = list }
            }
            if operation == "GET_ARTWORK" { journal.markTerminalApplied(id: id); return }
            browseLocations[id] = nil
            if id == activeBrowseId { library = [:] }
            if id == activeQueueId { queue = []; queueRevision = ""; queuePage = [:] }
            let code = data["code"] as? String ?? "Source error"
            if operation == "PLAY_QUEUE_ITEM", code == "STALE_LIBRARY" || code == "EXPIRED_ITEM" {
                // Drop a late continuation too. The user can request a new list.
                retireQueue()
            }
            mangoStopped = code == "MANGO_PLAYBACK_STOPPED" && operation == "PLAY_ITEM" &&
                state["source"] as? String == "com.ibasso.music" && [1, 7].contains(state["playbackState"] as? Int ?? 0)
            status = errorMessage(code, operation: operation)
            if operation == "ADJUST_VOLUME" && volumeReadPending { send("GET_STATE") }
            journal.markTerminalApplied(id: id); return
        }
        if type == "ACCEPTED" { status = "Waiting for source…"; return }
        guard reply["hostEpoch"] as? String == hostEpoch else { disconnect(); return }
        if let new = data["state"] as? [String: Any] {
            applyState(new, firstFrame: firstFrame, notifyLibraryChange: !["AUTHORIZE", "REQUEST_CONTROL"].contains(operation ?? ""))
        }
        if type == "STATE_CHANGED" { applyState(data, firstFrame: firstFrame) }
        #if os(watchOS)
        if type == "RESULT", operation == "GET_STATE" {
            if data["state"] is [String: Any] {
                if wrist.receivedState(id) { readerLink.refreshed(sample: stateSampleId) }
            } else {
                wrist.lostLink()
                if watchUpdates.needsFullRead(id) { send("GET_STATE") }
                else { status = Self.refreshTimeoutStatus }
            }
        }
        #endif
        if type == "RESULT", operation == "GET_STATE", data["state"] is [String: Any],
           status == Self.dispatchedStatus || status == Self.refreshTimeoutStatus || status == Self.lostReplyStatus {
            // This confirms a state refresh, not that the earlier command took effect.
            status = "Player state refreshed."
        }
        if let list = data["sources"] as? [[String: Any]] { sources = list }
        if operation == "BROWSE" {
            browseLocations[id] = nil
            guard id == activeBrowseId, let location, location.source == state["source"] as? String, location.epoch == state["sourceEpoch"] as? String else { return }
            library = data; library["requestedParent"] = location.parent ?? ""; library["scopeSource"] = location.source; library["scopeEpoch"] = location.epoch
            retireCoveredPage()
            status = "Library loaded. Offline availability depends on the source."
        }
        if operation == "GET_QUEUE", id == activeQueueId, let location = queueLocation, location.source == state["source"] as? String, location.epoch == state["sourceEpoch"] as? String {
            guard let items = data["items"] as? [[String: Any]], let revision = data["revision"] as? String else { throw WireError.malformed }
            let offset = data["offset"] as? Int ?? 0, total = data["total"] as? Int ?? items.count
            let next = data["nextOffset"] as? Int
            guard !revision.isEmpty, location.revision == nil || location.revision == revision,
                  offset == location.offset, (0...10000).contains(offset), items.count <= 50,
                  total >= offset + items.count, total <= 10000,
                  next == nil ? offset + items.count == total : (!items.isEmpty && next == offset + items.count && next! < total) else { throw WireError.malformed }
            queue = items; queueRevision = revision
            queuePage = ["offset": offset, "total": total, "nextOffset": next as Any? ?? NSNull()]
            status = "Queue loaded."
        }
        #if !os(watchOS)
        if operation == "GET_ARTWORK" {
            if let key = data["key"] as? String, let encoded = data["base64"] as? String {
                playbackArt.receive(key, encoded: encoded)
            }
        }
        #endif
        if data["outcome"] as? String == "dispatched" {
            // An older refresh cannot stand in for a post-action sample.
            stateCheck.clear()
            status = Self.dispatchedStatus
            send("GET_STATE")
        }
        if operation == "ADJUST_VOLUME" {
            if volumeReadPending { send("GET_STATE") }
            else if data["outcome"] as? String == "observed" { status = "Volume updated." }
        } else if data["outcome"] as? String == "observed" { status = "Playback state confirmed by source." }
        let cachedLibrary: [String: Any] = (library["loading"] as? Bool == true || library["uiAssisted"] as? Bool == true) ? [:] : library
        if let snapshot = try? JSONSerialization.data(withJSONObject: ["state": state, "sources": sources, "library": cachedLibrary]), snapshot.count <= 262144 { try? snapshot.write(to: snapshotURL(), options: .atomic) }
        journal.markTerminalApplied(id: id)
    }
    private func retireCoveredPage() {
        if BrowseContextTransition.covered(source: state["source"] as? String, epoch: state["sourceEpoch"] as? String,
                                           pageSource: library["scopeSource"] as? String, pageEpoch: library["scopeEpoch"] as? String,
                                           revision: (library["playlistCheckRevision"] ?? library["revision"]) as? String,
                                           covered: state["appleCoveredRevision"] as? String,
                                           assisted: library["uiAssisted"] as? Bool == true) {
            library["invalidated"] = true
        }
    }
    private func commandFinished(_ type: String) {
        if type == "GET_ARTWORK" { artworkRead.complete() }
        scheduleArtwork()
    }

    private func scheduleArtwork() {
        #if !os(watchOS)
        guard let ticket = artworkRead.schedule(idle: authorized && pending.isEmpty) else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard let self, !Task.isCancelled,
                  let key = artworkRead.take(ticket, idle: authorized && pending.isEmpty) else { return }
            if playbackArt.needs(key) { send("GET_ARTWORK", args: ["key": key]) }
            if !pending.values.contains("GET_ARTWORK") { artworkRead.complete() }
        }
        #endif
    }

    private func applyState(_ new: [String: Any], firstFrame: ContinuousClock.Instant, notifyLibraryChange: Bool = true) {
        #if os(watchOS)
        var new = new
        let sameRevision = watchUpdates.observe(&new)
        #endif
        if authorized { journal.playback(liveState: new) }
        if let request = lyricsRequest, request.key != (new[request.field] as? String) { cancelLyrics() }
        func context(_ value: [String: Any]) -> BrowseContext {
            BrowseContext(source: value["source"] as? String ?? "", epoch: value["sourceEpoch"] as? String ?? "",
                          mode: (value["capabilities"] as? [String: Any])?["browseMode"] as? String ?? "", assistedReady: isAssistedReady(value))
        }
        let transition = BrowseContextTransition.evaluate(context(state), context(new),
            hasLibrary: !library.isEmpty || activeBrowseId != nil,
            hasQueue: !queue.isEmpty || !queuePage.isEmpty || !queueRevision.isEmpty || activeQueueId != nil,
            assistedLibrary: assistedBrowsing || activeBrowseId.flatMap({ browseLocations[$0]?.parent })?.hasPrefix("mango-ui:") == true,
            notify: notifyLibraryChange && authorized)
        if transition.reset == .all {
            library = [:]; activeBrowseId = nil; browseLocations = [:]; retireQueue()
        } else if transition.reset == .assisted {
            library = [:]; activeBrowseId = nil; browseLocations = [:]
        }
        if let message = transition.message { status = message }
        if mangoStopped, transition.reset == .all || ![1, 7].contains(new["playbackState"] as? Int ?? 0) {
            mangoStopped = false
            if status == Self.mangoStoppedStatus { status = "Player state refreshed." }
        }
        if let reading = mangoTime, MangoTimerReading.activeKey(new) != reading.key ||
            state["sourceEpoch"] as? String != new["sourceEpoch"] as? String ||
            state["duration"] as? Int != new["duration"] as? Int {
            clearMangoTime()
        }
        #if os(watchOS)
        let previousState = state
        #endif
        state = new
        retireCoveredPage()
        let artKey = new["artworkKey"] as? String
        playbackArt.select(artKey)
        #if !os(watchOS)
        artworkRead.select(artKey.flatMap { playbackArt.needs($0) ? $0 : nil })
        scheduleArtwork()
        #endif
        stateReceivedAt = firstFrame
        #if os(watchOS)
        mangoCueAnchor = mangoSample?.refreshedCueAnchor(previous: previousState, state: new,
                                                        ageMs: stateAgeMs, existing: mangoCueAnchor,
                                                        sameRevision: sameRevision)
        #endif
        actionCheck.observedState()
        stateSampleId = UUID().uuidString
        onLyricStateChanged?()
    }
    private var canReopenAppleLibrary: Bool {
        assistedReady && state["source"] as? String == "com.apple.android.music" &&
            can("appleSections") && can("canWakeForLibrary")
    }

    private func errorMessage(_ code: String, operation: String? = nil) -> String {
        switch code {
        case "CONTROLLER_BUSY": return "Another approved controller has control. Open Setup to take control on this phone."
        case "REQUEST_EXPIRED", "REQUEST_ID_REUSED": return "This action has expired. Check the player before trying again."
        case "STALE_REQUEST_SERIES": return "This connection changed. Connect again to check the current player."
        case "STALE_CONTROL", "CONTROL_REQUEST_USED": return "Control changed. Connect again to check who has control."
        case "STALE_VOLUME": return "Volume changed on the player. Check the new level before adjusting."
        case "VOLUME_AT_BOUNDARY": return "This is the edge of the locally confirmed range. Recheck volume on DX340 to use another range."
        case "VOLUME_PROFILE_CHANGED": return "The audio output changed. Check the new level before adjusting."
        case "VOLUME_VERIFICATION_REQUIRED", "VOLUME_SOURCE_NOT_READY": return "Check the selected output and volume limits in Companion."
        case "UI_PERMISSION_REQUIRED": return "On DX340, enable the selected player's optional browsing service in Accessibility settings."
        case "UI_SCREEN_UNLOCK_REQUIRED":
            return operation == "BROWSE" && canReopenAppleLibrary
                ? "Try Library again. If it stays closed, unlock the player."
                : "Wake and unlock DX340 for assisted browsing."
        case "APPLE_REGION_NOTICE": return "Apple Music has a region notice. Dismiss it on the player, then reload."
        case "APPLE_SESSION_STARTED": return "Apple Music reopened. Tap Library to load your music."
        case "APPLE_SELECTION_UNCONFIRMED": return "The song may already be playing. Check Player before choosing again."
        case "UI_PLAYER_COVERED": return "Now Playing covered the list. Tap Library to reopen it and choose a song."
        case "UI_UNEXPECTED_SCREEN": return "Browse again. Check player for prompts."
        case "UI_FOREGROUND_REQUIRED", "UI_SETUP_REQUIRED", "UI_STORAGE_CONTEXT_REQUIRED":
            return canReopenAppleLibrary
                ? "Tap Library to reopen Apple Music. If it still won’t open, check the player for a prompt."
                : "Open the music app’s library on the player, then refresh."
        case "UI_VERSION_UNVERIFIED": return "The selected player changed. Assisted browsing needs revalidation."
        case "UI_ACTIVE_PAGE_UNVERIFIED", "UI_TREE_CHANGED", "UI_ACTION_TIMEOUT", "UI_ACTION_INTERRUPTED": return "The player's screen changed or did not settle. Refresh the library before retrying."
        case "UI_MODE_DISABLED": return "On DX340, enable the selected player's optional browsing mode."
        case "MANGO_PLAYBACK_STOPPED": return Self.mangoStoppedStatus
        case "MISSING_SOURCE": return "This music app is unavailable. Check the player or choose another app."
        case "SOURCE_NOT_READY": return "Choose a song in Library to start playback on the player."
        case "OUTPUT_CHANGED": return operation == "ADJUST_VOLUME"
            ? "The audio output changed. Check the new level before adjusting."
            : "Audio output changed. Check the track before pressing Play."
        case "STALE_SOURCE": return "The player changed. Check the current track before trying again."
        case "OTHER_SOURCE_PLAYING": return "Pause the other music app first."
        case "MANGO_PLAYBACK_UNCONFIRMED": return "Mango didn’t confirm this track. Check what’s playing."
        case "STALE_LIBRARY", "EXPIRED_ITEM":
            if operation == "PLAY_QUEUE_ITEM" || operation == "GET_QUEUE" {
                return "Queue changed. Refresh queue and choose the song again."
            }
            if library["musicFolder"] as? Bool == true { return "List changed. Reload the folder." }
            return canReopenAppleLibrary
                ? "The list changed. Tap Library and choose the song again."
                : "The library changed. Refresh before selecting a track."
        case "UI_BUSY", "SOURCE_BUSY": return "Wait for the current action to finish."
        case "LOCAL_APPROVAL_REQUIRED": return "On the player, open pairing and approve this phone. Connection will finish automatically."
        default: return "Action failed (\(code)). Refresh the player to check its state."
        }
    }
    private func snapshotURL() -> URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("dx340-metadata.json") }

}
