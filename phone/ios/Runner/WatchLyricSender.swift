import UIKit
import WatchConnectivity

/// No background delivery, queued transfer, network lookup or shared file.
/// Keep one bounded interactive offer until acknowledgement or cancellation.
@MainActor
final class WatchLyricSender: NSObject, WCSessionDelegate {
    private var request: UUID?
    private var completion: ((String) -> Void)?
    private var timeout: Task<Void, Never>?

    func prepare() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        if session.activationState == .notActivated { session.activate() }
    }

    static func encode(_ args: [String: Any], for key: String) -> Data? {
        guard args["key"] as? String == key, key.utf8.count == 64,
              args.count == 3, let lines = args["lines"] as? [[String: Any]], (1...600).contains(lines.count),
              JSONSerialization.isValidJSONObject(args) else { return nil }
        return try? JSONSerialization.data(withJSONObject: args, options: [.withoutEscapingSlashes])
    }

    func send(_ args: [String: Any], remote: RemoteConnection, done: @escaping (String) -> Void) {
        guard request == nil else { done("busy"); return }
        guard WCSession.isSupported(), UIApplication.shared.applicationState == .active,
              remote.authorized, let key = remote.state["lyricsClockKey"] as? String,
              let bytes = Self.encode(args, for: key)
        else { done("unavailable"); return }
        guard bytes.count <= 60 * 1024 else { done("large"); return }
        let session = WCSession.default
        guard session.activationState == .activated else {
            prepare()
            done("activating")
            return
        }
        guard session.isPaired else { done("notPaired"); return }
        guard session.isWatchAppInstalled else { done("notInstalled"); return }
        guard session.isReachable else { done("unreachable"); return }
        let id = UUID()
        request = id
        completion = done
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.finish(id, "timeout") }
        }
        session.sendMessageData(bytes) { [weak self, weak remote] data in
            Task { @MainActor in
                let same = remote?.authorized == true && remote?.state["lyricsClockKey"] as? String == key
                self?.finish(id, same && data == Data([1]) ? "shown" : "changed")
            }
        } errorHandler: { [weak self] _ in
            Task { @MainActor in self?.finish(id, "unreachable") }
        }
    }

    private func finish(_ id: UUID, _ message: String) {
        guard id == request else { return }
        timeout?.cancel()
        timeout = nil
        request = nil
        let reply = completion
        completion = nil
        reply?(message)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {}
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        Task { @MainActor [weak self] in
            if let id = self?.request { self?.finish(id, "changed") }
            self?.prepare()
        }
    }
}
