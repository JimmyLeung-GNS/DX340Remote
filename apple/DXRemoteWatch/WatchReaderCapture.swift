#if DEBUG && targetEnvironment(simulator)
import SwiftUI
import Observation

/// Simulator-only input to the same SwiftUI reader shown by the Watch app.
/// This route constructs no Bluetooth manager and does not start WCSession.
struct WatchReaderCapture: View {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--capture-lyrics") }
    @State private var source = CaptureSource()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        WatchLyricsView(connection: source, track: source.original)
            .task(id: phase) {
                guard phase == .active else { return }
                do {
                    try await source.run()
                } catch is CancellationError {
                    return
                } catch {
                    try? CaptureSource.mark("failed")
                }
            }
    }
}

@MainActor @Observable private final class CaptureSource: WatchLyricSource {
    private enum Failure: Error { case invalid }
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dx340-reader")
    private static func url(_ name: String) -> URL { folder.appendingPathComponent(name) }
    static func mark(_ step: String) throws {
        try Data(step.utf8).write(to: url(step), options: .atomic)
    }

    private static func sample(_ number: Int) -> [String: Any] {
        let isLong = number == 1
        return [
            "source": "com.ibasso.music", "sourceEpoch": "capture", "title": ["First", "Long", "Missing", "Next"][number],
            "artist": "Studio", "album": "Demo", "duration": isLong ? 594_000 : 90_000,
            "position": isLong ? 594_000 : 4_000, "playing": isLong,
            "playbackState": isLong ? 3 : 2, "playbackSpeed": isLong ? 1.0 : 0.0,
            "musicLyricsKey": String(repeating: ["7", "8", "9", "0"][number], count: 64),
            "lyricsClockKey": String(repeating: ["a", "d", "e", "f"][number], count: 64),
        ]
    }

    let authorized = true
    let watchStateVerified = true
    let lyricPlayer = ""
    let original = WatchLyricTrack(CaptureSource.sample(0))!
    var state: [String: Any] = CaptureSource.sample(0)
    var stateSampleId = "first"
    var stateAgeMs: Int64? { 0 }
    var mangoTime: MangoTimerReading?
    var mangoCueAnchor: WatchCueAnchor?
    private var requests = 0

    func cancelLyrics(for owner: UUID?) {}

    func readLocalFile(_ key: String, owner: UUID, reply: @escaping ([String: Any]) -> Void) {
        guard requests < 4, WatchLyrics.fileKey(Self.sample(requests)) == key else {
            reply(["code": "EXPIRED_ITEM"])
            try? Self.mark("failed")
            return
        }
        let current = requests
        requests += 1
        if current == 2 {
            reply(["code": "LYRICS_UNAVAILABLE"])
            try? Self.mark("no-match")
            return
        }
        var data: [String: Any] = ["key": key, "excerpt": false, "format": "music-lrc"]
        switch current {
        case 0: data["text"] = "[00:00]City lights\n[00:04]Paper boats\n[00:08]Night ferry"
        case 1:
            data["format"] = "music-lrc-zlib"
            data["zlib"] = try? String(contentsOf: Self.url("long.b64"), encoding: .utf8)
        default: data["text"] = "[00:00]Ocean air\n[00:04]Morning bell\n[00:08]Sunrise"
        }
        let value = lyricReply("RESULT", data: data, key: key, musicFile: true)
        guard let doc = WatchLyrics(reply: value, state: state),
              doc.lines.count == (current == 1 ? 135 : 3) else {
            reply(["code": "INVALID_LYRICS"])
            try? Self.mark("failed")
            return
        }
        reply(value)
        try? Self.mark("loaded-\(current)")
    }

    private func wait(_ step: String) async throws {
        for _ in 0..<1800 {
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: Self.url(step).path) { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw Failure.invalid
    }

    func run() async throws {
        try await wait("advance")
        let bytes = try Data(contentsOf: Self.url("offer.bin"))
        // A correct file for the second recording must be rejected on the first.
        guard requests == 1, !WatchLyricInbox.shared.offerFixture(bytes) else { throw Failure.invalid }
        // A public file can arrive before the first usable playback sample.
        // Keep the words while timing starts, without issuing a second read.
        var early = Self.sample(1)
        early["lyricsClockKey"] = nil
        early["position"] = -1
        state = early
        stateSampleId = "before-time"
        try await wait("loaded-1")
        guard requests == 2, !WatchLyricInbox.shared.offerFixture(bytes) else { throw Failure.invalid }
        try Self.mark("file-before-clock")
        state = Self.sample(1)
        stateSampleId = "second"
        let now = ContinuousClock.now
        let reading = MangoTimerReading(key: String(repeating: "d", count: 64), position: 410_000, stale: false)
        let sample = MangoTimerSample(reading: reading, received: now)
        mangoTime = reading
        mangoCueAnchor = sample.cueAnchor(state: state, ageMs: 0, now: now)
        try await Task.sleep(until: now + MangoTimerReading.lifetime, clock: .continuous)
        mangoTime = reading.last
        mangoCueAnchor = sample.refreshedCueAnchor(previous: state, state: Self.sample(1),
                                                  ageMs: 0, existing: mangoCueAnchor)
        stateSampleId = "repeated-end"
        guard requests == 2, mangoCueAnchor == sample else { throw Failure.invalid }
        try Self.mark("expired")
        try await wait("offer")
        guard WatchLyricInbox.shared.offerFixture(bytes) else { throw Failure.invalid }
        try Self.mark("accepted")
        try await wait("missing")
        mangoCueAnchor = nil
        mangoTime = nil
        state = Self.sample(2)
        stateSampleId = "missing"
        try await wait("no-match")
        guard requests == 3, !WatchLyricInbox.shared.offerFixture(bytes) else { throw Failure.invalid }
        try Self.mark("missing-rejected-late")
        try await wait("next")
        state = Self.sample(3)
        stateSampleId = "next"
        try await wait("loaded-3")
        guard requests == 4, !WatchLyricInbox.shared.offerFixture(bytes) else { throw Failure.invalid }
        try Self.mark("rejected-late")
    }
}
#endif
