import Flutter
import UIKit
import Observation
import CoreBluetooth
import UniformTypeIdentifiers

/// Retained by AppDelegate. CoreBluetooth remains native when Flutter UI is suspended.
@MainActor final class PhoneBridge: NSObject, FlutterStreamHandler, UIDocumentPickerDelegate {
    private let remote: RemoteConnection
    private let live: LiveLyrics
    private let watchLyrics = WatchLyricSender()
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    private var translation: Task<Void, Never>?
    private var fileReply: FlutterResult?
    private weak var lyricsPicker: UIDocumentPickerViewController?
    override init() {
        let connection = RemoteConnection()
        remote = connection
        live = LiveLyrics(remote: connection)
        super.init()
        // Send a tiny event rather than serializing artwork, lists and actions
        // for every new second. The Dart side checks the same live sample.
        connection.onMangoTime = { [weak self] in self?.emitMangoTime() }
        watchLyrics.prepare()
    }
    private var events: FlutterEventSink?
    private var deliveredSample = ""
    private func emitMangoTime() {
        guard deliveredSample == remote.stateSampleId, remote.authorized,
              UIApplication.shared.applicationState == .active,
              let event = remote.mangoSample?.event(state: remote.state, sampleID: deliveredSample) else { return }
        events?(event)
    }
    private var commands: FlutterMethodChannel?
    private var channel: FlutterEventChannel?
    private var observationGeneration = 0
    private var exportingDiagnostics = false
    private let operations: Set<String> = ["GET_STATE", "GET_QUEUE", "SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK", "SELECT_SOURCE", "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME"]

    func attach(_ messenger: FlutterBinaryMessenger) {
        commands = FlutterMethodChannel(name: "org.dx340.remote/commands", binaryMessenger: messenger)
        channel = FlutterEventChannel(name: "org.dx340.remote/events", binaryMessenger: messenger)
        channel?.setStreamHandler(self)
        commands?.setMethodCallHandler { [weak self] call, result in
            MainActor.assumeIsolated { self?.handle(call, result: result) }
        }
    }
    private func snapshot() -> String {
        let value: [String: Any] = [
            "bridgeVersion": 1, "status": remote.status, "authorized": remote.authorized,
            "remoteVersion": version, "remoteBuild": build,
            "mangoTimeDirect": true, "liveLyricKey": live.activeKey,
            "mutationPending": remote.mutationPending, "state": remote.state,
            "volumeReadPending": remote.volumeReadPending,
            "stateReadPending": remote.stateReadPending,
            "controlRequestAvailable": remote.canRequestControl,
            "connectionSetup": remote.connectionSetup, "mangoStopped": remote.mangoStopped,
            "stateSampleId": remote.stateSampleId, "stateAgeMs": remote.stateAgeMs as Any? ?? NSNull(),
            "sources": remote.sources, "library": remote.library, "queue": remote.queue,
            "queueRevision": remote.queueRevision, "queuePage": remote.queuePage, "queueLoading": remote.queueLoading,
            "devices": remote.devices.map { ["id": $0.identifier.uuidString, "name": $0.name ?? "Player"] },
            "artworkBase64": remote.artwork?.base64EncodedString() as Any? ?? NSNull()
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: value), let json = String(data: data, encoding: .utf8) else {
            return "{\"bridgeVersion\":1,\"status\":\"Cannot read native connection data. Reopen the remote.\",\"authorized\":false}"
        }
        return json
    }
    private func observe(_ generation: Int) {
        guard generation == observationGeneration, let events else { return }
        let json = withObservationTracking { snapshot() } onChange: { [weak self] in
            // Observation fires before the mutation; emit after it on the native main actor.
            Task { @MainActor [weak self] in self?.observe(generation) }
        }
        let previous = deliveredSample
        deliveredSample = remote.stateSampleId
        events(json)
        // Observation emits on a later main-actor turn. A direct reading may
        // have won that race. Deliver it only after its matching snapshot.
        if previous != deliveredSample { emitMangoTime() }
    }
    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        deliveredSample = ""
        observationGeneration += 1; self.events = events; observe(observationGeneration); return nil
    }
    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        observationGeneration += 1; events = nil; return nil
    }
    private func openLyricsFile(_ result: @escaping FlutterResult) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        guard fileReply == nil, let presenter = windows.first(where: { $0.isKeyWindow })?.rootViewController,
              presenter.presentedViewController == nil else {
            result(FlutterError(code: "BUSY", message: "Return to Remote and close the current sheet.", details: nil))
            return
        }
        // Some providers advertise LRC as data. Validate the extension and
        // bounded stream ourselves. No persistent bookmark or file copy.
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        fileReply = result
        lyricsPicker = picker
        presenter.present(picker, animated: true)
    }
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        guard controller === lyricsPicker else { return }
        let reply = fileReply
        fileReply = nil
        reply?(nil)
    }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard controller === lyricsPicker, let result = fileReply else { return }
        guard urls.count == 1, let url = urls.first, url.isFileURL,
              ["lrc", "txt"].contains(url.pathExtension.lowercased()) else {
            fileReply = nil
            result(FlutterError(code: "INVALID_LYRICS", message: "Choose an LRC or TXT file.", details: nil))
            return
        }
        Task {
            let bytes = await Task.detached(priority: .userInitiated) { () -> Data? in
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                var value: Data?
                var error: NSError?
                NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { target in
                    guard let info = try? target.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                          info.isRegularFile == true, let size = info.fileSize, (1...65536).contains(size),
                          let input = try? FileHandle(forReadingFrom: target) else { return }
                    defer { try? input.close() }
                    if let data = try? input.read(upToCount: 65537), data.count == size { value = data }
                }
                return error == nil ? value : nil
            }.value
            fileReply = nil
            if let bytes { result(FlutterStandardTypedData(bytes: bytes)) }
            else { result(FlutterError(code: "INVALID_LYRICS", message: "Choose an LRC or TXT file up to 64 KB.", details: nil)) }
        }
    }
    private func exportDiagnostics(_ result: @escaping FlutterResult) {
        guard !exportingDiagnostics else { result(FlutterError(code: "BUSY", message: "A connection report is already open.", details: nil)); return }
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
        guard var presenter = windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            result(FlutterError(code: "REPORT_WINDOW", message: "Return to the app to share a connection report.", details: nil)); return
        }
        while let presented = presenter.presentedViewController { presenter = presented }
        guard !presenter.isBeingDismissed, !(presenter is UIActivityViewController) else {
            result(FlutterError(code: "BUSY", message: "Close the current sharing sheet first.", details: nil)); return
        }
        do {
            guard var report = try JSONSerialization.jsonObject(with: remote.diagnostics()) as? [String: Any] else { throw WireError.malformed }
            report["app"] = ["id": Bundle.main.bundleIdentifier ?? "", "versionName": version, "versionCode": build]
            report["os"] = ["version": UIDevice.current.systemVersion, "model": UIDevice.current.model]
            let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            guard data.count <= 262144 else { throw CocoaError(.fileWriteOutOfSpace) }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dx340-connection-reports", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Keep at most three of our own temporary reports. Never touch destination copies.
            let old = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])
                .filter { $0.lastPathComponent.hasPrefix("connection-") && $0.pathExtension == "json" }
                .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            for file in old.dropFirst(2) { try? FileManager.default.removeItem(at: file) }
            let file = directory.appendingPathComponent("connection-\(UUID().uuidString).json")
            try data.write(to: file, options: [.atomic])
            let activity = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            if let popover = activity.popoverPresentationController {
                popover.sourceView = presenter.view
                popover.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.maxY - 1, width: 1, height: 1)
                popover.permittedArrowDirections = []
            }
            exportingDiagnostics = true
            activity.completionWithItemsHandler = { [weak self] _, _, _, _ in
                Task { @MainActor [weak self] in self?.exportingDiagnostics = false }
            }
            presenter.present(activity, animated: true) { result("Choose where to save or share the connection report.") }
        } catch {
            exportingDiagnostics = false
            result(FlutterError(code: "REPORT_SAVE", message: "Could not prepare the connection report. Try again.", details: nil))
        }
    }
    private func storageDirectory(_ component: String) throws -> String {
        var path = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
            .appendingPathComponent(component, isDirectory: true)
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        var properties = URLResourceValues()
        properties.isExcludedFromBackup = true
        try path.setResourceValues(properties)
        return path.path
    }
    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {
        case "snapshot": result(snapshot()); return
        case "pickLyricsFile": openLyricsFile(result); return
        #if DEBUG && targetEnvironment(simulator)
        case "lyricCaptureDirectory":
            // Exercise the same protected storage as the app, in a unique
            // sibling folder. Never accept a path from the capture client.
            let launch = ProcessInfo.processInfo.arguments
            let prefix = "--lyric-capture-id="
            guard launch.contains("--capture-tab=lyrics-save") || launch.contains("--capture-tab=lyrics-reopen"),
                  let token = launch.first(where: { $0.hasPrefix(prefix) }),
                  let id = UUID(uuidString: String(token.dropFirst(prefix.count))) else {
                result(FlutterMethodNotImplemented); return
            }
            result(try? storageDirectory("dx340-lyrics-" + id.uuidString))
            return
        case "watchOfferProbe":
            // Exercise the real encoder on synthetic input only. No WCSession
            // send and no fake acknowledgement from a simulated Watch.
            guard ProcessInfo.processInfo.arguments.contains("--capture-tab=lyrics-reopen"),
                  let bytes = WatchLyricSender.encode(args, for: String(repeating: "d", count: 64)),
                  bytes.count <= 60 * 1024 else { result(FlutterMethodNotImplemented); return }
            result(FlutterStandardTypedData(bytes: bytes))
            return
        case "lyricDecodeProbe":
            // Use the production wire decoder in this one synthetic capture.
            // Never access a player, the saved lyric directory or the network.
            guard ProcessInfo.processInfo.arguments.contains("--capture-tab=lyrics-change"),
                  let encoded = args["zlib"] as? String, encoded.utf8.count <= 4096 else {
                result(FlutterMethodNotImplemented); return
            }
            let key = String(repeating: "8", count: 64)
            result(lyricReply("RESULT", data: [
                "key": key, "format": "music-lrc-zlib", "excerpt": false, "zlib": encoded
            ], key: key, musicFile: true))
            return
        case "liveLyricsProbe":
            guard ProcessInfo.processInfo.arguments.contains(where: { $0.hasPrefix("--capture-tab=report-") }) else {
                result(FlutterMethodNotImplemented); return
            }
            Task { result(await LiveLyrics.probe()) }
            return
        #endif
        case "lyricDirectory", "coverCacheDirectory":
            result(try? storageDirectory(call.method == "lyricDirectory" ? "DX340Lyrics" : "DX340Covers"))
            return
        case "sendWatchLyrics":
            watchLyrics.send(args, remote: remote) { message in result(message) }
            return
        case "startLiveLyrics":
            live.start(args) { success in result(success) }
            return
        case "stopLiveLyrics":
            if args["key"] as? String == live.activeKey { live.stop() }
            result(nil)
            return
        case "translateLyrics":
            guard remote.authorized, let lines = args["lines"] as? [String],
                  let target = args["target"] as? String else { result(nil); return }
            translation?.cancel()
            translation = Task {
                let value = await LyricTranslation.translated(lines, target: target)
                result(Task.isCancelled ? nil : value)
            }
            return
        case "cancelTranslation":
            translation?.cancel()
            translation = nil
            result(nil)
            return
        case "previousCoverDirectory":
            result(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("DX340Covers").path)
            return
        case "diagnostics":
            do { result(String(decoding: try remote.diagnostics(), as: UTF8.self)) }
            catch { result(FlutterError(code: "REPORT_READ", message: "Could not read the connection report.", details: nil)) }
            return
        case "exportDiagnostics": exportDiagnostics(result); return
        case "permissions":
            // CBCentralManager initialization invokes Apple's own permission flow.
            result(CBManager.authorization == .allowedAlways || CBManager.authorization == .notDetermined); return
        case "captureTab":
            #if DEBUG
            result(ProcessInfo.processInfo.arguments.first { $0.hasPrefix("--capture-tab=") }?.components(separatedBy: "=").last)
            #else
            result(nil)
            #endif
            return
        case "scan": remote.scan()
        case "connectPlayer": remote.connectPlayer()
        case "searchPlayers": remote.searchPlayers()
        case "bluetoothSettings", "appSettings":
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        case "connect":
            guard let id = args["id"] as? String, let device = remote.devices.first(where: { $0.identifier.uuidString == id }) else {
                result(FlutterError(code: "DEVICE_EXPIRED", message: "Find DX340 again before connecting.", details: nil)); return
            }
            remote.connect(device)
        case "disconnect": remote.disconnect()
        case "authorize": remote.authorize()
        case "requestControl": remote.requestControl()
        case "lyrics":
            guard UIApplication.shared.applicationState == .active else {
                result(FlutterError(code: "READER_INACTIVE", message: nil, details: nil))
                return
            }
            remote.readLyrics(args["key"] as? String ?? "", musicFile: args["musicFile"] as? Bool == true,
                              version: args["version"] as? String) { data in
                guard UIApplication.shared.applicationState == .active else {
                    result(FlutterError(code: "READER_INACTIVE", message: nil, details: nil))
                    return
                }
                guard let encoded = try? JSONSerialization.data(withJSONObject: data) else { result(nil); return }
                result(String(decoding: encoded, as: UTF8.self))
            }
            return
        case "cancelLyrics": remote.cancelLyrics()
        case "resume": remote.refreshOnForeground()
        case "browse":
            let page = (args["page"] as? NSNumber)?.intValue ?? 0
            guard (0...100000).contains(page) else { result(FlutterError(code: "BAD_PAGE", message: "Invalid page.", details: nil)); return }
            remote.browse(parent: args["parent"] as? String, page: page, section: args["section"] as? String,
                          knownCovers: args["knownCovers"] as? [String], songQuery: args["songQuery"] as? String)
        case "send":
            guard let type = args["type"] as? String, operations.contains(type) else {
                result(FlutterError(code: "BAD_COMMAND", message: "Unsupported bridge command.", details: nil)); return
            }
            if type == "ADJUST_VOLUME",
               UIApplication.shared.applicationState != .active || remote.volumeReadPending || remote.mutationPending {
                result(FlutterError(code: "VOLUME_BUSY", message: "Check the player volume before adjusting.", details: nil))
                return
            }
            remote.send(type, args: args["args"] as? [String: Any] ?? [:])
            if type == "ADJUST_VOLUME", !remote.mutationPending {
                result(FlutterError(code: "VOLUME_UNAVAILABLE", message: remote.status, details: nil))
                return
            }
        default: result(FlutterMethodNotImplemented); return
        }
        result(nil)
    }
}
