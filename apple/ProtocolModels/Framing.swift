import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif
#if canImport(zlib)
import zlib
#elseif !os(Windows)
#error("The Apple SDK zlib module is required for local lyrics")
#endif

func isBoolean(_ number: NSNumber) -> Bool {
    #if canImport(CoreFoundation)
    return CFGetTypeID(number) == CFBooleanGetTypeID()
    #else
    // Windows Foundation encodes decoded JSON booleans as chars.
    return number.objCType.pointee == NSNumber(value: true).objCType.pointee
    #endif
}

/// Keep the last Mango timer request in BLE write order. A foreground read
/// must follow a queued pause, even if the pre-sleep read has not replied.
struct MangoTimeSubscription {
    enum Change { case pause, refresh }
    var suspended = false
    private var requested: Bool?

    func enabled(visible: Bool) -> Bool { visible && !suspended }

    mutating func resetLink() { requested = nil }

    mutating func enqueued(_ operation: String, enabled: Bool?) {
        guard let enabled, ["AUTHORIZE", "REQUEST_CONTROL", "GET_STATE", "SUBSCRIBE_STATE"].contains(operation)
        else { return }
        requested = enabled
    }

    func change(visible: Bool, waiting: Bool, hasSpace: Bool) -> Change? {
        guard hasSpace, let requested, requested != enabled(visible: visible) else { return nil }
        if requested { return .pause }
        return waiting ? nil : .refresh
    }
}

/// A value actually displayed by Mango. Never derive this number from a media-session
/// timestamp. The receiver has to retire it on suspension, track change or disconnect.
struct MangoTimerReading: Equatable {
    let key: String
    let position: Int
    let stale: Bool
    static let lifetime = Duration.seconds(3)

    private static func number(_ value: Any?) -> Int? {
        guard let raw = value as? NSNumber, !isBoolean(raw), let n = Int(exactly: raw),
              (0...86_400_000).contains(n) else { return nil }
        return n
    }

    static func activeKey(_ state: [String: Any]) -> String? {
        guard state["source"] as? String == "com.ibasso.music",
              let epoch = state["sourceEpoch"] as? String, !epoch.isEmpty,
              let playing = state["playing"] as? NSNumber, isBoolean(playing), playing.boolValue,
              number(state["playbackState"]) == 3, let key = state["lyricsClockKey"] as? String,
              key.utf8.count == 64, key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return nil }
        return key
    }

    static func accept(_ reply: [String: Any], state: [String: Any], host: String,
                       enabled: Bool, age: Duration) -> Self? {
        guard enabled, !host.isEmpty, age >= .zero, age < lifetime,
              number(reply["v"]) == 1, reply["type"] as? String == "MANGO_TIME",
              reply["id"] as? String == "", reply["hostEpoch"] as? String == host,
              let data = reply["data"] as? [String: Any], data.count == 2,
              let key = activeKey(state), data["key"] as? String == key,
              let duration = number(state["duration"]), duration > 0,
              let position = number(data["position"]), position <= duration, position % 1_000 == 0
        else { return nil }
        return Self(key: key, position: position, stale: false)
    }

    var last: Self { Self(key: key, position: position, stale: true) }
}

/// Keep the first fragment's time across snapshot refreshes. Replaying this
/// observation to a newly delivered Flutter state cannot renew its lifetime.
struct MangoTimerSample: Equatable {
    let reading: MangoTimerReading
    let received: ContinuousClock.Instant

    func ageMs(at now: ContinuousClock.Instant) -> Int64? {
        let age = received.duration(to: now)
        guard !reading.stale, age >= .zero, age < MangoTimerReading.lifetime else { return nil }
        let parts = age.components
        return parts.seconds * 1_000 + parts.attoseconds / 1_000_000_000_000_000
    }

    func event(state: [String: Any], sampleID: String, now: ContinuousClock.Instant = .now) -> [String: Any]? {
        guard !sampleID.isEmpty, reading.key == MangoTimerReading.activeKey(state), received <= now else { return nil }
        let age = ageMs(at: now)
        return ["bridgeVersion": 1, "kind": "mangoTime", "stateSampleId": sampleID,
                "key": reading.key, "position": reading.position, "stale": age == nil, "ageMs": age ?? 0]
    }
}

/// A single zlib stream with its checksum, no trailing bytes, and a fixed output
/// bound. A truncated packet must never be displayed as a complete document.
enum MusicLyricCompression {
    static let capability = "musicLyricsZlib"
    static let format = "music-lrc-zlib"
    static let maximum = 40_960

    static func unpack(_ value: String) -> String? {
        #if canImport(zlib)
        guard (4...maximum).contains(value.utf8.count), value.utf8.count % 4 == 0,
              let bytes = Data(base64Encoded: value), bytes.base64EncodedString() == value else { return nil }
        var output = [UInt8](repeating: 0, count: maximum + 1)
        var count = uLongf(output.count)
        var consumed = uLong(bytes.count)
        let status = bytes.withUnsafeBytes { input in
            uncompress2(&output, &count, input.bindMemory(to: UInt8.self).baseAddress, &consumed)
        }
        guard status == Z_OK, Int(consumed) == bytes.count, (1...maximum).contains(Int(count)) else { return nil }
        return String(bytes: output.prefix(Int(count)), encoding: .utf8)
        #else
        return nil
        #endif
    }
}

/// Reject stale, mixed, malformed or wrong-version results before exposing any words.
func lyricReply(_ type: String, data: [String: Any], key: String, musicFile: Bool = false,
                version: String? = nil) -> [String: Any] {
    if type == "RESULT", data["code"] == nil, data["key"] as? String == key {
        let compressed = data["format"] as? String == MusicLyricCompression.format
        if !compressed && data["zlib"] == nil { return data }
        guard compressed, musicFile, version != "list",
              data.count == (version == nil ? 4 : 5),
              data["version"] as? String == version,
              let excerpt = data["excerpt"] as? NSNumber, isBoolean(excerpt), !excerpt.boolValue,
              let encoded = data["zlib"] as? String, let text = MusicLyricCompression.unpack(encoded)
        else { return ["code": "INVALID_LYRICS"] }
        var reply: [String: Any] = ["key": key, "format": "music-lrc", "text": text, "excerpt": false]
        if let version { reply["version"] = version }
        return reply
    }
    if type == "ERROR", data.count == 1, data["code"] is String { return data }
    return ["code": "EXPIRED_ITEM"]
}

/// One optional image read when the link is idle. A command that starts
/// during the grace period gets priority. Its terminal reply can rearm
/// the timer without replaying an image read that already went out.
struct DeferredArtwork {
    final class Ticket {
        let key: String
        init(_ key: String) { self.key = key }
    }
    private var waiting: String?
    private var scheduled: Ticket?
    private var inFlight: String?

    mutating func select(_ missing: String?) {
        waiting = missing == inFlight ? nil : missing
        if scheduled?.key != waiting { scheduled = nil }
    }

    mutating func schedule(idle: Bool) -> Ticket? {
        guard idle, scheduled == nil, inFlight == nil, let waiting else { return nil }
        let ticket = Ticket(waiting)
        scheduled = ticket
        return ticket
    }

    mutating func take(_ ticket: Ticket, idle: Bool) -> String? {
        guard scheduled === ticket else { return nil }
        scheduled = nil
        guard idle else { return nil }
        waiting = nil
        inFlight = ticket.key
        return ticket.key
    }

    mutating func complete() { inFlight = nil }
    mutating func clear() { self = DeferredArtwork() }
}

public enum HostReplyDecision: String { case ignore, hello, current, reconnect }

/// Run before ERROR/ACCEPTED dispatch or publishing reply state.
public enum HostReplyGate {
    public static let changedMessage = "Player connection changed. Connect again to refresh."
    public static func classify(type: String, operation: String?, expectedHost: String, replyHost: String, authorized: Bool) -> HostReplyDecision {
        if type == "STATE_CHANGED" {
            if !authorized { return .ignore }
        } else if operation == nil { return .ignore }
        if type == "HELLO" {
            return operation == "HELLO" && !replyHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .hello : .reconnect
        }
        if expectedHost.isEmpty { return operation == "HELLO" && type == "ERROR" ? .current : .reconnect }
        return replyHost == expectedHost ? .current : .reconnect
    }
}

/// Saved intent is distinct from a remembered identifier. Explicit Disconnect,
/// a handoff or a pending local approval must never silently start a new link.
public struct PlayerLinkRecovery {
    public enum Step: Equatable { case direct, findSaved, finalAttempt, wait, lastDirect, visibleWait, stop }
    public static let waitSeconds = 60
    public static let visibleWaitSeconds = 180
    private var canWait = false
    private var next: Step = .stop
    public private(set) var saved = false
    public var timeoutSeconds: Int { saved ? 8 : 30 }

    public init() {}
    public mutating func begin(saved: Bool, resume: Bool = false) {
        self.saved = saved
        canWait = saved && resume
        next = saved ? .findSaved : .stop
    }
    /// A launch without a cached peripheral starts at the exact-ID scan.
    /// Use the same recovery budget as a failed direct connection.
    mutating func beginSavedSearch() {
        begin(saved: true, resume: true)
        next = .finalAttempt
    }
    public mutating func authorized() {
        saved = true
        canWait = true
        next = .direct
    }
    /// A lost link during protected subscription can use the remaining saved
    /// attempts. This does not renew the budget or authorize the new link.
    func canRecoverSubscription(phase: String, currentTarget: Bool, transportLost: Bool) -> Bool {
        saved && canWait && phase == "connecting" && currentTarget && transportLost
    }
    /// Extend only a failed connection to a missing player with Remote active.
    /// Never extend service discovery, subscription, approval or handoff.
    public mutating func afterLoss(samePlayer: Bool, visible: Bool = false, unavailable: Bool = false) -> Step {
        if !saved || !samePlayer { next = .stop }
        let step = next == .visibleWait && (!visible || !unavailable) ? Step.stop : next
        switch step {
        case .direct: next = .findSaved
        case .findSaved: next = .finalAttempt
        case .finalAttempt: next = canWait ? .wait : .stop
        case .wait: next = .lastDirect
        case .lastDirect: next = .visibleWait
        case .visibleWait, .stop: next = .stop
        }
        return step
    }
    static func canResumeOnOpen(wanted: Bool, phase: String) -> Bool {
        // A waiting CoreBluetooth connection is already pending. Starting
        // another link here would cancel it and reset the recovery budget.
        wanted && ["idle", "failed"].contains(phase)
    }
    public static func resumeTarget(wanted: Bool, phase: String, saved: String?, candidates: [UUID]) -> UUID? {
        guard canResumeOnOpen(wanted: wanted, phase: phase), let saved,
              let id = UUID(uuidString: saved), candidates.contains(id) else { return nil }
        return id
    }
}

/// One setup sequence per live peripheral. A restored connection and
/// didConnect can both report the link. Only the first starts discovery.
struct PlayerLinkSetup {
    enum Event { case connected, services, characteristics, subscribed }
    private var next: Event?
    private var restored = false
    mutating func begin(restoredConnected: Bool = false) {
        next = .connected
        restored = restoredConnected
    }
    mutating func clear() {
        next = nil
        restored = false
    }

    /// Reuse only an active subscription on the original restored connection.
    /// This can start a fresh HELLO, never grant access or replay a command.
    func hasRestoredSubscription(notifying: Bool) -> Bool {
        next == .subscribed && restored && notifying
    }

    mutating func accept(_ event: Event) -> Bool {
        guard next == event else { return false }
        switch event {
        case .connected: next = .services
        case .services: next = .characteristics
        case .characteristics: next = .subscribed
        case .subscribed: next = nil
        }
        return true
    }
}

/// A foreground/Refresh request also checks the approved link. No polling,
/// retained payloads or automatic playback retries.
public struct PlayerStateCheck {
    public enum Outcome: String {
        case noChange = "no_change", freshState = "fresh_state", inconclusive, recover
    }
    private var id: String?
    private var acknowledged = false
    private var heard = false
    private var fresh = false
    public init() {}
    public var waiting: Bool { id != nil }

    public mutating func begin(_ request: String) {
        guard !request.isEmpty, !waiting else { return }
        id = request
    }
    public mutating func acknowledge(_ request: String) {
        if request == id { acknowledged = true }
    }
    public mutating func heardFromPlayer(stateUpdated: Bool) {
        guard waiting else { return }
        heard = true
        fresh = fresh || stateUpdated
    }
    public mutating func clear(_ request: String? = nil) {
        if let request, request != id { return }
        self = Self()
    }
    public mutating func expired(_ request: String, approvedLink: Bool, otherPending: Bool) -> Outcome {
        guard request == id else { return .noChange }
        defer { clear() }
        guard approvedLink else { return .noChange }
        if fresh { return .freshState }
        if !acknowledged || heard || otherPending { return .inconclusive }
        return .recover
    }
}

/// Optional ordered ids are used only after the approved player offers a series.
public struct RequestSequence {
    private var series: String?
    private var cursor: Int32 = 0
    public init() {}
    public mutating func install(_ value: String?, position: String?) {
        guard let value, value.utf8.count == 36, value.hasPrefix("dx1-"),
              value.utf8.dropFirst(4).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              let position, let base = Int32(position), base >= 0, String(base) == position else {
            clear()
            return
        }
        cursor = series == value ? max(cursor, base) : base
        series = value
    }
    public mutating func next(bootstrap: Bool) -> String {
        guard !bootstrap, let series, cursor < Int32.max else { return UUID().uuidString }
        cursor += 1
        return "\(series)-\(cursor)"
    }
    public mutating func clear() { self = Self() }
}

/// Only request ids and delivery evidence. Neither a write nor ACCEPTED proves playback.
public struct PlayerActionCheck {
    public enum Next: String { case none, read, reconnect }
    public static let mutations: Set<String> = ["SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK",
                                               "SELECT_SOURCE", "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME"]
    private var delivery: [String: Bool] = [:]
    private var volumeID: String?
    public private(set) var waitingForLevel = false
    public init() {}

    public mutating func begin(_ id: String, operation: String) {
        guard !id.isEmpty, delivery[id] == nil,
              Self.mutations.contains(operation) || operation == "BROWSE" || operation == "GET_QUEUE" else { return }
        delivery[id] = false
        if operation == "ADJUST_VOLUME" {
            volumeID = id
            waitingForLevel = true
        }
    }
    public mutating func delivered(_ id: String) {
        if delivery[id] != nil { delivery[id] = true }
    }
    public mutating func finish(_ id: String) {
        delivery[id] = nil
        if volumeID == id { volumeID = nil }
    }
    public mutating func requireLevel() { waitingForLevel = true }
    public mutating func observedState() {
        if volumeID == nil { waitingForLevel = false }
    }
    public mutating func expired(_ id: String, approvedLink: Bool, readPending: Bool) -> Next {
        guard let delivered = delivery[id] else { return .none }
        finish(id)
        guard approvedLink else { return .none }
        if !delivered { return .reconnect }
        return readPending ? .none : .read
    }
    public mutating func clear() { self = Self() }
}

public struct PlayerChoice: Equatable {
    public let target: String?
    public let choose: Bool
}
public enum PlayerDiscovery {
    public static func finish(found: [String], remembered: String?) -> PlayerChoice {
        let ids = Array(Set(found.filter { !$0.isEmpty }))
        let saved = remembered.flatMap { $0.isEmpty ? nil : $0 }
        if let saved, ids.contains(saved) { return PlayerChoice(target: saved, choose: false) }
        if saved == nil, ids.count == 1 { return PlayerChoice(target: ids[0], choose: false) }
        return PlayerChoice(target: nil, choose: !ids.isEmpty)
    }
}
/// This gate never extends the host/client setup deadline or replays a source command.
public struct ApprovalRetry {
    private var generation: UInt64 = 0
    public private(set) var active = false
    public init() {}
    public mutating func begin() -> UInt64 {
        if !active { generation &+= 1; active = true }; return generation
    }
    public mutating func clear() { generation &+= 1; active = false }
    public func current(_ ticket: UInt64) -> Bool { active && ticket == generation }
    public func mayCheck(ticket: UInt64, setupActive: Bool, authorized: Bool, requestPending: Bool) -> Bool {
        current(ticket) && setupActive && !authorized && !requestPending
    }
}

/// An assisted selection consumes source UI action IDs, not the controller grant.
public struct AssistedPageUse {
    public static func tracks(source: String, item: String, assisted: Bool, requestedRevision: String, pageRevision: String) -> Bool {
        let sourceItem = (source == "com.ibasso.music" && item.hasPrefix("mango-ui:")) ||
            (source == "com.apple.android.music" && item.hasPrefix("ui:"))
        return sourceItem && assisted && !pageRevision.isEmpty && requestedRevision == pageRevision
    }
    private struct Use { let id: String, source: String, epoch: String, revision: String }
    private var pending: Use?
    public init() {}
    public mutating func begin(id: String, source: String, epoch: String, revision: String, assisted: Bool) {
        pending = assisted && !id.isEmpty && !revision.isEmpty ? Use(id: id, source: source, epoch: epoch, revision: revision) : nil
    }
    public mutating func clear() { pending = nil }
    public mutating func abandon(source: String, epoch: String, revision: String) -> Bool {
        guard let use = pending else { return false }
        return finish(id: use.id, source: source, epoch: epoch, revision: revision)
    }
    public mutating func finish(id: String, source: String, epoch: String, revision: String) -> Bool {
        guard let use = pending, id == use.id else { return false }
        pending = nil
        return source == use.source && epoch == use.epoch && revision == use.revision
    }
}

/// A fresh set of controls for identical visible Mango or Apple Music rows.
public enum MangoRenewal {
    public struct Frame {
        public let revision: String, parent: String, back: String, ids: [String]
        public let previousId: String?
        public let playlistPlayId: String?, playlistShuffleId: String?
        public init(revision: String, parent: String, back: String, ids: [String], previousId: String? = nil,
                    playlistPlayId: String? = nil, playlistShuffleId: String? = nil) {
            self.previousId = previousId
            self.playlistPlayId = playlistPlayId
            self.playlistShuffleId = playlistShuffleId
            self.revision = revision; self.parent = parent; self.back = back; self.ids = ids
        }
    }
    public static func valid(source: String, previous: String, old: Frame, fresh: Frame) -> Bool {
        let apple = source == "com.apple.android.music"
        let prefix = apple ? "ui:" : "mango-ui:"
        let end = apple ? "ui:current" : "mango-ui:root"
        guard apple || source == "com.ibasso.music", previous == old.revision, old.revision != fresh.revision,
              old.ids.count == fresh.ids.count, (old.previousId == nil) == (fresh.previousId == nil),
              (old.playlistPlayId == nil) == (fresh.playlistPlayId == nil),
              (old.parent == end) == (fresh.parent == end) else { return false }
        func controls(_ frame: Frame) -> Set<String>? {
            guard !frame.revision.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  frame.revision.utf16.count <= 256, (1...50).contains(frame.ids.count) else { return nil }
            var values = frame.ids + [frame.back] + (frame.parent == end ? [] : [frame.parent])
            if let previous = frame.previousId { values.append(previous) }
            let playlist = [frame.playlistPlayId, frame.playlistShuffleId].compactMap { $0 }
            guard playlist.isEmpty || (apple && playlist.count == 2 && frame.ids.count >= 2) else { return nil }
            values.append(contentsOf: playlist)
            guard values.allSatisfy({ (10...128).contains($0.utf16.count) && $0.hasPrefix(prefix) &&
                $0 != end && $0 != "mango-ui:playlists" }) else { return nil }
            let unique = Set(values)
            return unique.count == values.count ? unique : nil
        }
        guard let used = controls(old), let renewed = controls(fresh) else { return false }
        return renewed.isDisjoint(with: used)
    }

    public static func updated(library: [String: Any], renewal: [String: Any], source: String,
                               epoch: String) -> [String: Any]? {
        guard !epoch.isEmpty, library["scopeSource"] as? String == source,
              library["scopeEpoch"] as? String == epoch, library["uiAssisted"] as? Bool == true,
              library["invalidated"] as? Bool != true, var rows = library["items"] as? [[String: Any]],
              (1...50).contains(rows.count), library["playlistCheckRevision"] == nil,
              let previous = renewal["previousRevision"] as? String else { return nil }
        if let check = renewal["playlistCheckRevision"] {
            guard source == "com.apple.android.music", renewal.count == 2,
                  let token = check as? String, UUID(uuidString: token)?.uuidString.lowercased() == token,
                  !previous.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  previous == library["revision"] as? String, token != previous, token != library["viewRevision"] as? String,
                  let flag = library["applePlaylistReturn"] as? NSNumber, isBoolean(flag), flag.boolValue,
                  library["appleLayout"] as? String == "tracks", library["albumTracks"] as? Bool != true,
                  library["appleSection"] == nil || library["appleSection"] is NSNull,
                  let page = library["page"] as? NSNumber, !isBoolean(page), page == 0 || page == 1, rows.count >= 2,
                  let play = library["playlistPlayId"] as? String, let shuffle = library["playlistShuffleId"] as? String,
                  play != shuffle else { return nil }
            var value = library
            value["playlistCheckRevision"] = token
            return value
        }
        guard let ids = renewal["itemIds"] as? [String], ids.count == rows.count else { return nil }
        let buttons = ["playlistPlayId", "playlistShuffleId"]
        for page in [library, renewal] {
            if let token = page["previousId"], !(token is NSNull), !(token is String) { return nil }
            for key in buttons where page[key] != nil && !(page[key] is String) { return nil }
        }
        if buttons.contains(where: { library[$0] != nil }) {
            guard library["appleLayout"] as? String == "tracks", library["albumTracks"] as? Bool != true,
                  library["appleSection"] == nil || library["appleSection"] is NSNull else { return nil }
        }
        func frame(_ page: [String: Any], _ controls: [String]) -> Frame {
            Frame(revision: page["revision"] as? String ?? "", parent: page["parent"] as? String ?? "",
                  back: page["backId"] as? String ?? "", ids: controls, previousId: page["previousId"] as? String,
                  playlistPlayId: page["playlistPlayId"] as? String, playlistShuffleId: page["playlistShuffleId"] as? String)
        }
        let old = frame(library, rows.map { $0["id"] as? String ?? "" })
        let fresh = frame(renewal, ids)
        guard valid(source: source, previous: previous, old: old, fresh: fresh) else { return nil }
        var value = library
        value["viewRevision"] = library["viewRevision"] ?? old.revision
        value["viewParent"] = library["viewParent"] ?? old.parent
        value["revision"] = fresh.revision
        value["parent"] = fresh.parent
        value["backId"] = fresh.back
        value["previousId"] = fresh.previousId
        value["playlistPlayId"] = fresh.playlistPlayId
        value["playlistShuffleId"] = fresh.playlistShuffleId
        for index in rows.indices { rows[index]["id"] = ids[index] }
        value["items"] = rows
        return value
    }
}

public struct BrowseContext: Equatable {
    public let source: String
    public let epoch: String
    public let mode: String
    public let assistedReady: Bool
    public init(source: String, epoch: String, mode: String, assistedReady: Bool) {
        self.source = source; self.epoch = epoch; self.mode = mode; self.assistedReady = assistedReady
    }
}
public enum BrowseReset: String { case none = "NONE", all = "ALL", assisted = "ASSISTED" }
public struct BrowseInvalidation {
    public let reset: BrowseReset
    public let message: String?
}
/// Presentation invalidation only; never sends a request or retries playback.
public enum BrowseContextTransition {
    // Check both arrival orders. Only this exact Apple page loses its controls.
    public static func covered(source: String?, epoch: String?, pageSource: String?, pageEpoch: String?,
                               revision: String?, covered: String?, assisted: Bool) -> Bool {
        assisted && source == "com.apple.android.music" && source == pageSource &&
            epoch?.isEmpty == false && epoch == pageEpoch && revision?.isEmpty == false && revision == covered
    }

    public static func evaluate(_ old: BrowseContext, _ new: BrowseContext, hasLibrary: Bool, hasQueue: Bool,
                                assistedLibrary: Bool, notify: Bool) -> BrowseInvalidation {
        if old.source != new.source || old.epoch != new.epoch || old.mode != new.mode {
            return BrowseInvalidation(reset: .all, message: notify && (hasLibrary || hasQueue) ? "Library changed. Browse again or refresh Queue." : nil)
        }
        if old.assistedReady != new.assistedReady && assistedLibrary {
            let guidance = new.assistedReady
                ? "Tap Library to load a fresh list."
                : "Library access paused. Check browsing on the player."
            return BrowseInvalidation(reset: .assisted, message: notify && hasLibrary ? guidance : nil)
        }
        return BrowseInvalidation(reset: .none, message: nil)
    }
}

public enum WireError: Error { case malformed, incompatible, outOfOrder, limit }
/// Client recovery only. This never extends the host's pairing/authorization windows.
public struct ConnectionSetupDeadline {
    public static let timeoutMs: Int64 = 60000
    public static let message = "Connection timed out. Tap Connect to try again."
    /// Capture this before releasing a link and clearing its offer.
    public static func interrupted(phase: String) -> String? {
        switch phase {
        case "busy": return "The offer to switch control ended. Tap Connect to check who has control."
        case "switching": return "The player didn’t confirm the switch. Tap Connect to check who has control."
        case "approval": return "Phone approval didn’t finish. Open phone setup in Companion, then tap Connect."
        default: return nil
        }
    }
    private var generation: UInt64 = 0
    private var startedAt: Int64?
    public init() {}
    public var active: Bool { startedAt != nil }
    public mutating func begin(at nowMs: Int64) -> UInt64 {
        precondition(nowMs >= 0)
        generation &+= 1; startedAt = nowMs
        return generation
    }
    public mutating func clear() { generation &+= 1; startedAt = nil }
    public func expired(at nowMs: Int64, ticket: UInt64? = nil) -> Bool {
        guard let start = startedAt, ticket == nil || ticket == generation else { return false }
        return nowMs < start || nowMs - start >= Self.timeoutMs
    }
}
/// Pending observation only; host authorization, source deadlines and no-replay rules stay separate.
public enum ReplyBudget {
    public static func supportsGridReturn(section: String?, page: Int, root: Bool) -> Bool {
        root && page == 0 && ["Playlists", "Artists", "Albums", "Songs"].contains(section ?? "")
    }
    public static func milliseconds(_ operation: String, item: String? = nil, gridReturn: Bool = false,
                                    musicFile: Bool = false) -> Int64 {
        if operation == "GET_ARTWORK" { return 75000 }
        if operation == "GET_LYRICS", musicFile { return 30000 }
        if operation == "PLAY_ITEM", item?.hasPrefix("mango-ui:") == true { return 30000 }
        if operation == "BROWSE", gridReturn { return 20000 }
        return 12000
    }
}
public enum Wire {
    public static let service = "e7e01000-4a76-4b53-9c8f-c7a12b00d340"
    public static let info = "e7e01001-4a76-4b53-9c8f-c7a12b00d340"
    public static let rx = "e7e01002-4a76-4b53-9c8f-c7a12b00d340"
    public static let tx = "e7e01003-4a76-4b53-9c8f-c7a12b00d340"
    public static func frames(_ data: Data, capacity: Int, id: UInt16) throws -> [Data] {
        guard !data.isEmpty, data.count <= 65536, (9...512).contains(capacity) else { throw WireError.limit }
        let width = capacity - 8
        let count = (data.count + width - 1) / width
        guard count <= 65535 else { throw WireError.limit }
        return (0..<count).map { index in
            let header: [UInt8] = [0x44, 1, UInt8(id >> 8), UInt8(id & 255), UInt8(index >> 8), UInt8(index & 255), UInt8(count >> 8), UInt8(count & 255)]
            return Data(header) + data.subdata(in: (index * width)..<min((index + 1) * width, data.count))
        }
    }
}

/// A handoff proposal is bound to the observed host and consumed only by a user action.
public struct ControlProposal {
    private var revision: String?
    public init() {}
    public var available: Bool { revision != nil }
    public mutating func observeBusy(replyHost: String, expectedHost: String, value: String) {
        let bytes = Array(value.utf8)
        let valid = (1...64).contains(bytes.count) && bytes.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 }
        revision = !expectedHost.isEmpty && replyHost == expectedHost && valid ? value : nil
    }
    public enum Reply { case pending, approval, offer, granted, failed }

    /// Only for a matched access reply on the current host. Never infer a grant from metadata.
    public mutating func reply(operation: String, type: String, granted: Bool, code: String,
                               replyHost: String, expectedHost: String, value: String) -> Reply {
        clear()
        guard ["AUTHORIZE", "REQUEST_CONTROL"].contains(operation), !expectedHost.isEmpty,
              replyHost == expectedHost else { return .failed }
        if type == "ACCEPTED" { return .pending }
        if type == "RESULT", granted { return .granted }
        guard type == "ERROR", operation == "AUTHORIZE" else { return .failed }
        if code == "LOCAL_APPROVAL_REQUIRED" { return .approval }
        if code == "CONTROLLER_BUSY" { observeBusy(replyHost: replyHost, expectedHost: expectedHost, value: value) }
        return available ? .offer : .failed
    }

    public mutating func consume() -> String? { let value = revision; revision = nil; return value }
    public mutating func clear() { revision = nil }
}

public final class Reassembler {
    private struct Partial { let count: Int; let start: TimeInterval; var lastProgress: TimeInterval; var pieces: Int; var bytes: Data }
    private var partials: [Int: Partial] = [:]
    private let now: () -> TimeInterval
    public init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.now = now }
    public func clear() { partials.removeAll() }
    /// Only the current Companion's ordered envelope and key can earn extra
    /// time. Do not parse or display any words from an unfinished document.
    func musicFileWaitMs(id: String, host: String, key: String, elapsedMs: Int64) -> Int64 {
        guard (30_000..<45_000).contains(elapsedMs), (1...64).contains(id.utf8.count),
              (1...128).contains(host.utf8.count), key.utf8.count == 64,
              key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return 0 }
        let prefix = #"{"v":1,"id":"\#(id)","hostEpoch":"\#(host)","type":"RESULT","data":{"key":"\#(key)","#.utf8
        let time = now()
        for p in partials.values where p.pieces >= 2 && p.bytes.starts(with: prefix) {
            let idle = time - p.lastProgress
            guard idle >= 0, idle < 10, time - p.start <= Double(elapsedMs) / 1_000 else { continue }
            return min(45_000 - elapsedMs, 10_000 - Int64(idle * 1_000))
        }
        return 0
    }

    public func accept(_ data: Data) throws -> Data? {
        try acceptTimed(data)?.bytes
    }
    /// The playback snapshot predates even its first fragment. Account for
    /// measured assembly time without guessing at radio or source latency.
    public func acceptTimed(_ data: Data) throws -> (bytes: Data, assembly: TimeInterval)? {
        let time = now(); partials = partials.filter { time >= $0.value.lastProgress && time - $0.value.lastProgress < 10 && time - $0.value.start < 60 }
        guard time.isFinite, (9...512).contains(data.count) else { throw WireError.malformed }
        let b = [UInt8](data)
        guard b[0] == 0x44, b[1] == 1 else { throw WireError.incompatible }
        let id = Int(b[2]) * 256 + Int(b[3]), index = Int(b[4]) * 256 + Int(b[5]), count = Int(b[6]) * 256 + Int(b[7])
        guard count > 0, index < count else { throw WireError.malformed }
        if partials[id] == nil {
            guard index == 0, partials.count < 4 else { throw WireError.outOfOrder }
            partials[id] = Partial(count: count, start: time, lastProgress: time, pieces: 0, bytes: Data())
        }
        var p = partials[id]!
        guard p.count == count, p.pieces == index, p.bytes.count + b.count - 8 <= 65536 else {
            partials[id] = nil; throw WireError.malformed
        }
        p.bytes.append(contentsOf: b.dropFirst(8)); p.pieces += 1
        p.lastProgress = time
        if p.pieces == count { partials[id] = nil; return (p.bytes, time - p.start) }
        partials[id] = p; return nil
    }
}

/// Main-thread FIFO. A successful final frame completes its logical write.
public final class AcknowledgedWriteQueue<Tag> {
    private struct Frame { let bytes: Data; let completion: Tag?; var submission: Tag? }
    private let capacity: Int
    private var pending: [Frame] = []
    private var flight: Frame?
    public init(capacity: Int = 12000) { precondition((1...12000).contains(capacity)); self.capacity = capacity }
    public var pendingCount: Int { pending.count }
    public var busy: Bool { flight != nil }
    public func enqueue(_ frames: [Data], completion: Tag? = nil, submission: Tag? = nil) throws {
        guard !frames.isEmpty, frames.count <= capacity - pending.count else { throw WireError.limit }
        pending.append(contentsOf: frames.enumerated().map { Frame(bytes: $0.element, completion: $0.offset == frames.count - 1 ? completion : nil, submission: $0.offset == 0 ? submission : nil) })
    }
    public func next() -> Data? {
        guard flight == nil, !pending.isEmpty else { return nil }
        flight = pending.removeFirst(); return flight?.bytes
    }
    public func acknowledge() -> Tag? {
        let current = flight; flight = nil; return current?.completion
    }
    /// Records only the first platform submission, without advancing the FIFO.
    public func submitted() -> Tag? {
        let tag = flight?.submission; flight?.submission = nil; return tag
    }
    public func clear() { pending.removeAll(); flight = nil }
}

/// Bounded observations only. Never authorizes, sends or retries a command.
public final class RequestJournal {
    private let capacity: Int
    private let now: () -> Int64
    private let origin: Int64
    private struct Entry {
        let id: String, operation: String, source: String
        let start: Int64
        var accepted = false
        var acceptedAfter: Int64?, finishedAfter: Int64?, writeAcknowledgedAfter: Int64?, firstWriteSubmittedAfter: Int64?
        var submissionSeen = false
        var result = "pending", outcome = "none"
        var terminalApplied = false
        var error: String?
    }
    private var entries: [String: Entry] = [:]
    private var order: [String] = []
    private var connections: [[String: Any]] = []
    private var evictedRequests: Int64 = 0, evictedConnections: Int64 = 0
    private struct Observation: Equatable {
        let source: String, state: String, restart: Bool, revision: String?
    }
    private var previous: Observation?
    private var playbackEvents: [[String: Any]] = []
    private var evictedPlayback: Int64 = 0
    private static let clockOrigin = ContinuousClock.now
    public static func monotonicMilliseconds() -> Int64 {
        let elapsed = clockOrigin.duration(to: ContinuousClock.now).components
        return elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
    }
    public init(capacity: Int = 256, now: @escaping () -> Int64 = RequestJournal.monotonicMilliseconds) {
        precondition((1...512).contains(capacity)); self.capacity = capacity; self.now = now; origin = now()
    }
    private func elapsed(_ end: Int64, _ start: Int64) -> Int64? { end >= start && start >= 0 ? end - start : nil }
    public func begin(id: String, operation: String, source: String) {
        guard !id.isEmpty, id.utf8.count <= 64, id.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95 }), entries[id] == nil else { return }
        if order.count == capacity { entries.removeValue(forKey: order.removeFirst()); evictedRequests += 1 }
        order.append(id); entries[id] = Entry(id: id, operation: Self.operations.contains(operation) ? operation : "OTHER", source: Self.sourceCategory(source), start: now())
    }
    public func phase(_ value: String) {
        let phase = Self.phases.contains(value) ? value : "other"
        guard connections.last?["phase"] as? String != phase else { return }
        if connections.count == capacity { connections.removeFirst(); evictedConnections += 1 }
        connections.append(["atMs": elapsed(now(), origin) as Any? ?? NSNull(), "phase": phase])
    }
    /// NSNumber bridges both JSON numbers and booleans. A true value must
    /// never look like a stopped track, nor a numeric flag like Restart.
    public func playback(liveState: [String: Any]) {
        let value = liveState["playbackState"] as? NSNumber
        let state: Int? = value.flatMap { isBoolean($0) ? nil : Int(exactly: $0) }
        let caps = liveState["capabilities"] as? [String: Any]
        let restart = (caps?["restartCurrent"] as? NSNumber).map {
            isBoolean($0) && $0.boolValue
        } ?? false
        playback(source: liveState["source"] as? String ?? "", state: state,
                 restart: restart, output: liveState["outputRevision"] as? String)
    }
    /// Record changes in an authorized, live state only. A revision is never exported.
    public func playback(source: String, state: Int?, restart: Bool, output: String?) {
        let category: String
        switch state {
        case 0: category = "none"
        case 1: category = "stopped"
        case 2: category = "paused"
        case 3: category = "playing"
        case 6: category = "buffering"
        case 7: category = "error"
        default: category = "unknown"
        }
        let token = output.flatMap { value -> String? in
            guard value.utf8.count == 32,
                  value.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
            return value
        }
        let next = Observation(source: Self.sourceCategory(source), state: category, restart: restart, revision: token)
        guard next != previous else { return }
        let change: String
        if token == nil { change = "unknown" }
        else if previous?.revision == nil { change = "baseline" }
        else { change = previous?.revision == token ? "same" : "changed" }
        previous = next
        if playbackEvents.count == min(capacity, 256) { playbackEvents.removeFirst(); evictedPlayback += 1 }
        playbackEvents.append(["atMs": elapsed(now(), origin) as Any? ?? NSNull(), "source": next.source,
                               "state": category, "restart": restart, "output": change])
    }
    @discardableResult public func reply(id: String, type: String, outcome: String = "", error: String = "") -> [String: Any]? {
        guard var entry = entries[id], entry.result == "pending" else { return nil }
        if type == "ACCEPTED" {
            guard !entry.accepted else { return nil }
            entry.accepted = true; entry.acceptedAfter = elapsed(now(), entry.start)
        } else {
            entry.finishedAfter = elapsed(now(), entry.start)
            entry.result = ["HELLO", "RESULT"].contains(type) ? "result" : type == "ERROR" ? "error" : "other_reply"
            entry.outcome = ["observed", "dispatched"].contains(outcome) ? outcome : "none"
            entry.error = type == "ERROR" ? (Self.errors.contains(error) ? error : "OTHER") : nil
        }
        entries[id] = entry; return snapshot(entry)
    }
    public func markTerminalApplied(id: String) {
        guard var entry = entries[id], ["result", "error", "other_reply"].contains(entry.result) else { return }
        entry.terminalApplied = true; entries[id] = entry
    }
    public func writeAcknowledged(id: String) {
        guard var entry = entries[id], entry.writeAcknowledgedAfter == nil,
              ["pending", "result", "error", "other_reply"].contains(entry.result) else { return }
        entry.writeAcknowledgedAfter = elapsed(now(), entry.start); entries[id] = entry
    }
    public func writeSubmitted(id: String) {
        guard var entry = entries[id], !entry.submissionSeen,
              ["pending", "result", "error", "other_reply"].contains(entry.result) else { return }
        entry.submissionSeen = true; entry.firstWriteSubmittedAfter = elapsed(now(), entry.start)
        entries[id] = entry
    }
    @discardableResult public func finish(id: String, reason: String) -> [String: Any]? {
        guard var entry = entries[id], entry.result == "pending" else { return nil }
        entry.result = Self.endings.contains(reason) ? reason : "other"; entry.finishedAfter = elapsed(now(), entry.start)
        entries[id] = entry; return snapshot(entry)
    }
    @discardableResult public func abandon(reason: String = "connection_lost") -> [[String: Any]] {
        previous = nil
        return order.compactMap { finish(id: $0, reason: reason) }
    }
    private func snapshot(_ e: Entry) -> [String: Any] {
        ["id": e.id, "operation": e.operation, "source": e.source, "startedMs": elapsed(e.start, origin) as Any? ?? NSNull(),
         "writeAcknowledgedAfterMs": e.writeAcknowledgedAfter as Any? ?? NSNull(),
         "firstWriteSubmittedAfterMs": e.firstWriteSubmittedAfter as Any? ?? NSNull(),
         "accepted": e.accepted, "acceptedAfterMs": e.acceptedAfter as Any? ?? NSNull(), "finishedAfterMs": e.finishedAfter as Any? ?? NSNull(),
         "result": e.result, "terminalApplied": e.terminalApplied, "hostOutcome": e.outcome, "error": e.error as Any? ?? NSNull()]
    }
    public func report() -> [String: Any] {
        var result: [String: Any] = ["formatVersion": 1, "clock": "monotonic_ms_relative_to_model", "capacity": capacity,
         "evictedRequests": evictedRequests, "evictedConnections": evictedConnections,
         "requests": order.compactMap { entries[$0].map(snapshot) }, "connections": connections]
        if !playbackEvents.isEmpty {
            result["evictedPlayback"] = evictedPlayback
            result["playback"] = playbackEvents
        }
        return result
    }
    private static let operations: Set<String> = ["HELLO", "AUTHORIZE", "REQUEST_CONTROL", "GET_STATE", "GET_QUEUE", "GET_ARTWORK", "GET_LYRICS", "GET_CAPABILITIES", "LIST_SOURCES", "SUBSCRIBE_STATE", "SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK", "SELECT_SOURCE", "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME", "BROWSE", "SEARCH", "SET_SHUFFLE", "SET_REPEAT"]
    // Wire source IDs are package names. Export only these fixed categories.
    private static func sourceCategory(_ source: String) -> String {
        switch source {
        case "com.ibasso.music", "mango": return "mango"
        case "com.apple.android.music", "apple": return "apple"
        case "none", "": return source
        default: return "other"
        }
    }
    private static let errors: Set<String> = ["AUTHORIZATION_DENIED", "LOCAL_APPROVAL_REQUIRED", "CONTROLLER_BUSY", "STALE_HOST", "STALE_CONTROL", "STALE_REQUEST_SERIES", "REQUEST_EXPIRED", "REQUEST_ID_REUSED", "SESSION_LIMIT", "VOLUME_CONFIRMATION_REQUIRED", "VOLUME_NOT_OBSERVED", "INVALID_VOLUME_STEP", "CONTROL_REQUEST_USED", "STALE_SOURCE", "SOURCE_UNAVAILABLE", "SOURCE_NOT_READY", "SOURCE_BUSY", "UNSUPPORTED", "UNSUPPORTED_CAPABILITY", "MISSING_SOURCE", "SOURCE_TIMEOUT", "OTHER_SOURCE_PLAYING", "STALE_LIBRARY", "EXPIRED_ITEM", "STALE_QUEUE", "STALE_ARTWORK", "INVALID_REQUEST", "BAD_REQUEST", "MALFORMED_REQUEST", "PROTOCOL_MISMATCH", "STALE_VOLUME", "VOLUME_AT_BOUNDARY", "VOLUME_PROFILE_CHANGED", "VOLUME_VERIFICATION_REQUIRED", "VOLUME_SOURCE_NOT_READY", "UI_PERMISSION_REQUIRED", "UI_SCREEN_UNLOCK_REQUIRED", "UI_FOREGROUND_REQUIRED", "UI_SETUP_REQUIRED", "UI_UNEXPECTED_SCREEN", "UI_STORAGE_CONTEXT_REQUIRED", "UI_VERSION_UNVERIFIED", "UI_ACTIVE_PAGE_UNVERIFIED", "UI_TREE_CHANGED", "UI_ACTION_TIMEOUT", "UI_ACTION_INTERRUPTED", "UI_MODE_DISABLED", "UI_BUSY", "APPLE_SESSION_STARTED", "APPLE_SELECTION_UNCONFIRMED", "UI_PLAYER_COVERED", "APPLE_REGION_NOTICE", "OUTPUT_CHANGED", "MANGO_PLAYBACK_STOPPED", "MANGO_PLAYBACK_UNCONFIRMED", "LYRICS_UNAVAILABLE", "MUSIC_FOLDER_UNAVAILABLE", "RESPONSE_TOO_LARGE"]
    private static let phases: Set<String> = ["idle", "preparing", "searching", "choosing", "connecting", "retrying", "waiting", "approval", "busy", "switching", "moved", "connected", "permission", "bluetoothOff", "unsupported", "failed"]
    private static let endings: Set<String> = ["timeout", "send_failed", "connection_lost", "session_reset"]
}
