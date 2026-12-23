import Foundation

/// A watch gesture is valid only for the live state that displayed it. Neither
/// the cache nor a newly connected controller can supply missing arguments.
struct WatchControls {
    typealias JSON = [String: Any]
    enum Action: Equatable {
        case play, pause, previous, next, quieter, louder
        case level(Int, confirmed: Bool)
    }
    struct Command {
        let type: String
        let args: JSON
    }
    struct Volume: Identifiable, Equatable {
        enum Mode: Equatable { case player(token: String, output: String), limited(profile: String) }
        let id: String
        let current: Int
        let range: ClosedRange<Int>
        let output: String
        let mode: Mode

        var canChooseLevel: Bool {
            if case .player = mode { return true }
            return false
        }
        func needsConfirmation(_ target: Int) -> Bool { target > current && target - current > 5 }
    }

    let sample: String
    let source: String
    let title: String
    let artist: String
    let playing: Bool
    let restarts: Bool
    let reportedLevel: Int?
    let volume: Volume?
    let live: Bool
    private let ready: Bool
    private let capabilities: JSON
    private let snapshot: JSON
    private let route: String?

    init(state: JSON, sample: String, authorized: Bool, active: Bool,
         pending: Bool = false, reading: Bool = false, checkingLevel: Bool = false) {
        self.sample = sample
        snapshot = state
        let caps = state["capabilities"] as? JSON ?? [:]
        capabilities = caps
        let app = state["source"] as? String ?? ""
        switch app {
        case "com.apple.android.music": source = "Apple Music"
        case "com.ibasso.music": source = "Mango Player"
        default: source = ""
        }
        title = state["title"] as? String ?? ""
        artist = state["artist"] as? String ?? ""
        let playback = Self.flag(state["playing"])
        playing = playback == true
        restarts = Self.flag(caps["restartCurrent"]) == true
        route = Self.revision(state["outputRevision"])
        live = active && authorized && !sample.isEmpty && !source.isEmpty &&
            Self.identifier(state["sourceEpoch"]) != nil && playback != nil
        ready = live && !pending && !reading
        let data = state["volume"] as? JSON ?? [:]
        reportedLevel = Self.level(data["current"])
        guard live, !checkingLevel, Self.flag(caps["canAdjustVolume"]) == true,
              let level = reportedLevel, let verified = Self.flag(data["verified"]),
              let low = Self.level(data[verified ? "verifiedMinimum" : "minimum"]),
              let high = Self.level(data[verified ? "verifiedMaximum" : "maximum"]),
              low < high, low <= level, level <= high else { volume = nil; return }
        let mode: Volume.Mode
        if verified {
            guard playing, let profile = Self.identifier(data["profileId"]) else { volume = nil; return }
            mode = .limited(profile: profile)
        } else {
            guard let route, let token = Self.identifier(data["levelToken"]), token.utf8.count <= 64
            else { volume = nil; return }
            mode = .player(token: token, output: route)
        }
        volume = Volume(id: sample, current: level, range: low...high,
                        output: data["outputLabel"] as? String ?? "", mode: mode)
    }

    private static func flag(_ value: Any?) -> Bool? {
        guard let n = value as? NSNumber, isBoolean(n) else { return nil }
        return n.boolValue
    }
    private static func level(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber, !isBoolean(n), let v = Int(exactly: n),
              v >= 0, v <= Int32.max else { return nil }
        return v
    }
    private static func identifier(_ value: Any?) -> String? {
        guard let value = value as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }
    private static func revision(_ value: Any?) -> String? {
        guard let s = value as? String, s.utf8.count == 32,
              s.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return s
    }
    func allows(_ action: Action) -> Bool { command(action, issuedFor: sample) != nil }

    func command(_ action: Action, issuedFor stamp: String) -> Command? {
        guard ready, stamp == sample else { return nil }
        func can(_ key: String) -> Bool { Self.flag(capabilities[key]) == true }
        switch action {
        case .pause:
            guard playing, can("canPause") else { return nil }
            return Command(type: "SET_PLAYING", args: ["playing": false])
        case .play:
            guard !playing, can("canPlay"), let route else { return nil }
            return Command(type: "SET_PLAYING", args: ["playing": true, "outputRevision": route])
        case .previous, .next:
            let next = action == .next
            guard can(next ? "canNext" : "canPrevious"), let route else { return nil }
            if snapshot["source"] as? String == "com.ibasso.music", snapshot.keys.contains("mangoAdjacent") {
                // An idle Mango neighbor is a checked play offer. Never fall
                // back to an ordinary skip when this offer expires or is bad.
                let direction = next ? "next" : "previous"
                guard !playing, let state = Self.level(snapshot["playbackState"]),
                      state == 2 || (restarts && [0, 1, 6].contains(state)),
                      can("canPlayNativeItem"), can("canReadQueue"),
                      let offer = snapshot["mangoAdjacent"] as? JSON,
                      Self.flag(offer["next"]) != nil, Self.flag(offer["previous"]) != nil,
                      Self.flag(offer[direction]) == true, let revision = Self.revision(offer["revision"]) else { return nil }
                return Command(type: "PLAY_ADJACENT",
                               args: ["direction": direction, "revision": revision, "outputRevision": route])
            }
            return Command(type: next ? "NEXT" : "PREVIOUS", args: ["outputRevision": route])
        case .quieter, .louder, .level:
            guard let volume else { return nil }
            let target: Int
            var confirm = false
            switch action {
            case .quieter where volume.current > volume.range.lowerBound: target = volume.current - 1
            case .louder where volume.current < volume.range.upperBound: target = volume.current + 1
            case .level(let value, let approved) where volume.canChooseLevel: target = value; confirm = approved
            default: return nil
            }
            guard volume.range.contains(target), volume.current != target else { return nil }
            var args: JSON = ["expectedVolume": volume.current]
            switch volume.mode {
            case .limited(let profile):
                args["delta"] = target - volume.current
                args["profileId"] = profile
            case .player(let token, let output):
                if volume.needsConfirmation(target) {
                    guard confirm else { return nil }
                    args["confirmIncrease"] = true
                }
                args["targetVolume"] = target
                args["levelToken"] = token
                args["outputRevision"] = output
            }
            return Command(type: "ADJUST_VOLUME", args: args)
        }
    }
}
