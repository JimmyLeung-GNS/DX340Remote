import Foundation
#if !os(Windows)
import CryptoKit
#endif

/// A saved link can keep a sheet across a foreground retry or a wrist dim.
/// Both invalidate the file request and the interactive iPhone inbox.
struct WatchReaderLink: Equatable {
    private(set) var session = UUID()
    private(set) var lease = UUID()
    private var beforeDim: String?
    var checkingWake: Bool { beforeDim != nil }

    mutating func dim(confirmed: Bool, sample: String) {
        guard confirmed, !sample.isEmpty, !checkingWake else { return release(retrying: false) }
        lease = UUID()
        beforeDim = sample
    }

    // Only the matching GET_STATE may finish this check, never a push.
    mutating func refreshed(sample: String) {
        guard let beforeDim, !sample.isEmpty, sample != beforeDim else { return }
        self.beforeDim = nil
    }

    mutating func release(retrying: Bool) {
        lease = UUID()
        if !retrying || checkingWake { session = UUID() }
        beforeDim = nil
    }
}

struct WatchReaderPage: Identifiable {
    enum Status { case waiting, dimmed, checking, ready, closed }

    let track: WatchLyricTrack
    let player: String
    let opening: WatchReaderLink
    let sample: String
    var id: UUID { opening.session }

    func status(link: WatchReaderLink, player current: String, authorized: Bool,
                verified: Bool, sample latest: String, retrying: Bool, state: [String: Any]) -> Status {
        guard opening.session == link.session, !player.isEmpty, !sample.isEmpty else { return .closed }
        guard authorized else { return retrying && link != opening && !link.checkingWake ? .waiting : .closed }
        guard current == player else { return .closed }
        if link.checkingWake { return track.sameSession(state) ? .checking : .closed }
        // A retained dictionary from before a retry cannot validate a new reader.
        guard verified, !latest.isEmpty, link == opening || latest != sample else { return .waiting }
        return track.sameSession(state) ? .ready : .closed
    }
}

/// The open sheet belongs to one media session. Its reader belongs to
/// one recording, independently of position updates. Queue item changes can
/// change both handles while the outgoing metadata is still on screen.
struct WatchLyricTrack: Hashable, Identifiable {
    private struct Recording: Hashable {
        let title: String
        let artist: String?
        let album: String?
        let duration: Int?

        init?(_ state: [String: Any]) {
            guard let title = state["title"] as? String, title != "No active track",
                  !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self.title = title
            artist = state["artist"] as? String
            album = state["album"] as? String
            duration = WatchLyrics.number(state["duration"])
        }
    }

    private let recording: Recording?
    let source: String
    let epoch: String
    let clock: String?
    let file: String?
    var id: Self { self }

    init?(_ state: [String: Any]) {
        guard let source = state["source"] as? String, let epoch = state["sourceEpoch"] as? String else { return nil }
        self.source = source
        self.epoch = epoch
        recording = Recording(state)
        clock = WatchLyrics.clockKey(state)
        file = WatchLyrics.fileKey(state)
        if clock == nil && file == nil { return nil }
    }

    func sameSession(_ state: [String: Any]) -> Bool {
        source == state["source"] as? String && epoch == state["sourceEpoch"] as? String
    }

    func matches(_ state: [String: Any]) -> Bool { Self(state) == self }

    // A local file may already be in flight before a usable position exists.
    // Keep the same reader for the first clock on that exact file. A known
    // clock changing under unchanged metadata is still rejected by reader(for:).
    private struct ReaderID: Hashable {
        let source: String
        let epoch: String
        let recording: Recording?
        let file: String?
        let phoneOnlyClock: String?
    }

    var readerID: some Hashable {
        ReaderID(source: source, epoch: epoch, recording: recording, file: file,
                 phoneOnlyClock: file == nil ? clock : nil)
    }

    func acceptsFileCompletion(_ state: [String: Any]) -> Bool {
        guard file != nil, let live = reader(for: state) else { return false }
        return readerID == live.readerID
    }

    /// An interactive iPhone choice follows the recording clock. A later
    /// Music file must not silently replace the version the user just sent.
    struct PhoneChoice {
        private let track: WatchLyricTrack
        private let document: WatchLyrics

        init?(transfer: Data, state: [String: Any]) {
            guard let track = WatchLyricTrack(state),
                  let document = WatchLyrics(transfer: transfer, state: state) else { return nil }
            self.track = track
            self.document = document
        }

        func lyrics(for live: WatchLyricTrack?) -> WatchLyrics? {
            guard let live, live.source == track.source, live.epoch == track.epoch,
                  live.recording == track.recording, live.clock == document.key else { return nil }
            return document
        }
    }

    func reader(for state: [String: Any]) -> Self? {
        guard sameSession(state), let next = Self(state) else { return nil }
        if next == self { return self }
        if let recording {
            guard let incoming = next.recording else { return nil }
            if incoming == recording {
                // A delayed local file can complete the same recording. A
                // different handle with the same tags is still ambiguous.
                if let clock, clock != next.clock { return nil }
                if let file, let nextFile = next.file, file != nextFile { return nil }
                return next
            }
        }
        // A change of metadata may arrive before the matching handles.
        if let clock, clock == next.clock { return nil }
        if let file, file == next.file { return nil }
        return next
    }

    // Only a completed search can establish that Music had no match.
    static func readNotice(_ code: String?) -> String {
        switch code {
        case "LYRICS_UNAVAILABLE": return "No matching LRC in Music."
        case "INVALID_LYRICS": return "File incomplete. Try again."
        case "SOURCE_TIMEOUT": return "Music check timed out."
        case "UI_BUSY", "SOURCE_BUSY": return "Player busy. Try again."
        case "EXPIRED_ITEM": return "Song changed."
        case "MUSIC_FOLDER_UNAVAILABLE", "STALE_LIBRARY": return "Check Music folder access."
        default: return "Couldn’t read lyrics."
        }
    }

    // A progressing native request we left behind can occupy the link for 45 s.
    // One last check after its deadline, only for a clean busy reply.
    static func retryDelay(_ reply: [String: Any], after attempts: Int) -> Int? {
        let waits = [350, 700, 1_400, 2_800] + Array(repeating: 4_000, count: 10)
        guard reply.count == 1, let code = reply["code"] as? String,
              code == "UI_BUSY" || code == "SOURCE_BUSY", waits.indices.contains(attempts) else { return nil }
        return waits[attempts]
    }
}

// The cue scheduler may interpolate. The label always uses the displayed second.
typealias WatchCueAnchor = MangoTimerSample

extension MangoTimerSample {
    /// A projection of the same source sample adds no timing information.
    /// Keep an established correction for that recording without refreshing
    /// the label. Without a revision, only a repeated clamped end qualifies.
    func refreshedCueAnchor(previous: [String: Any], state: [String: Any], ageMs: Int64?,
                            existing: WatchCueAnchor?, sameRevision: Bool = false,
                            now: ContinuousClock.Instant = .now) -> WatchCueAnchor? {
        if let existing, !existing.reading.stale, existing.reading.key == reading.key,
           existing.received <= received, received <= now, reading.key == MangoTimerReading.activeKey(state),
           let track = WatchLyricTrack(previous), track.matches(state),
           let old = WatchPlaybackTime(state: previous, ageMs: 0),
           let next = WatchPlaybackTime(state: state, ageMs: 0),
           old.rate > 0, old.rate == next.rate, next.position >= old.position,
           let ageMs, (0...86_400_000).contains(ageMs),
           sameRevision || old.position == Double(old.duration) {
            return existing
        }
        return cueAnchor(state: state, ageMs: ageMs, now: now)
    }

    /// After a state refresh re-check the latest direct reading against the
    /// new playback clock. Do not inherit an old correction across songs.
    func cueAnchor(state: [String: Any], ageMs: Int64?, keeping anchor: WatchCueAnchor? = nil,
                   now: ContinuousClock.Instant = .now) -> WatchCueAnchor? {
        guard let frameAge = self.ageMs(at: now), reading.key == MangoTimerReading.activeKey(state),
              let clock = WatchPlaybackTime(state: state, ageMs: ageMs, anchor: anchor, now: now),
              reading.position <= clock.duration else { return nil }
        if clock.needsCorrection(reading, ageMs: frameAge) { return self }
        return anchor?.reading.key == reading.key ? anchor : nil
    }
}

/// Only the cue index applies a lyric offset. Mango's visible elapsed label
/// is deliberately independent of this rate-based clock.
struct WatchPlaybackTime {
    let position: Double
    let duration: Int
    let rate: Double

    init?(state: [String: Any], ageMs: Int64?, anchor: WatchCueAnchor? = nil,
          now: ContinuousClock.Instant = .now) {
        guard let end = WatchLyrics.number(state["duration"]), end > 0,
              let start = WatchLyrics.number(state["position"]), start <= end,
              let playing = state["playing"] as? NSNumber, isBoolean(playing),
              WatchLyrics.number(state["playbackState"]) == (playing.boolValue ? 3 : 2),
              let ageMs, (0...86_400_000).contains(ageMs) else { return nil }
        if playing.boolValue {
            guard let speed = state["playbackSpeed"] as? NSNumber, !isBoolean(speed),
                  speed.doubleValue > 0, speed.doubleValue <= 16 else { return nil }
            rate = speed.doubleValue
        } else {
            rate = 0
        }
        duration = end
        if let anchor, !anchor.reading.stale, rate > 0,
           anchor.reading.key == MangoTimerReading.activeKey(state), anchor.received <= now {
            let age = anchor.received.duration(to: now).components
            let ms = Double(age.seconds) * 1_000 + Double(age.attoseconds) / 1e15
            position = min(Double(end), Double(anchor.reading.position) + ms * rate)
        } else {
            position = min(Double(end), Double(start) + Double(ageMs) * rate)
        }
    }

    func needsCorrection(_ reading: MangoTimerReading, ageMs: Int64 = 0) -> Bool {
        let atReceipt = min(Double(duration), Double(reading.position) + Double(ageMs) * rate)
        return !reading.stale && rate > 0 && abs(position - atReceipt) > 1_500
    }

    static func mangoLabel(state: [String: Any], reading: MangoTimerReading?) -> String {
        if state["playbackState"] as? Int == 2,
           let paused = Self(state: state, ageMs: 0), paused.rate == 0 {
            return paused.elapsed
        }
        guard let reading, reading.key == MangoTimerReading.activeKey(state) else { return "–:––" }
        return (reading.stale ? "Last " : "") + format(reading.position)
    }

    var elapsed: String { Self.format(Int(position)) }

    private static func format(_ ms: Int) -> String {
        let seconds = ms / 1_000
        if seconds >= 3600 {
            return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
        }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    func wait(until boundary: Int) -> Int? {
        guard rate > 0, position < Double(duration) else { return nil }
        let ms = ((Double(min(boundary, duration)) - position) / rate).rounded(.up)
        return Int(min(86_400_000, max(1, ms)))
    }

    var nextSecondMs: Int? { wait(until: (Int(position) / 1_000 + 1) * 1_000) }
}

/// A Watch never opens a player panel. The only accepted BLE result is a
/// complete shared Music file for the current, authorized recording.
struct WatchLyrics: Equatable {
    struct Line: Equatable {
        let time: Int?
        let text: String
    }

    let key: String
    let fromPhone: Bool
    let lines: [Line]
    var timed: Bool { lines.first?.time != nil }

    static func fileKey(_ state: [String: Any]) -> String? { handle(state, field: "musicLyricsKey") }
    static func clockKey(_ state: [String: Any]) -> String? { handle(state, field: "lyricsClockKey") }
    private static func handle(_ state: [String: Any], field: String) -> String? {
        guard let source = state["source"] as? String,
              ["com.apple.android.music", "com.ibasso.music"].contains(source),
              let epoch = state["sourceEpoch"] as? String, !epoch.isEmpty,
              let key = state[field] as? String, key.utf8.count == 64,
              key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              let code = number(state["playbackState"]), code == 2 || code == 3 else { return nil }
        return key
    }

    init?(reply: [String: Any], state: [String: Any]) {
        guard let key = Self.fileKey(state), reply.count == 4,
              reply["key"] as? String == key, reply["format"] as? String == "music-lrc",
              let partial = reply["excerpt"] as? NSNumber, isBoolean(partial), !partial.boolValue,
              let text = reply["text"] as? String, (1...40_960).contains(text.utf8.count),
              let lines = Self.parse(text) else { return nil }
        self.key = key
        self.fromPhone = false
        self.lines = lines
    }

    // Single, interactive iPhone -> Watch message for the same live track.
    // No media tags, disk keys or raw file are transferred. No deferred inbox.
    static let transferLimit = 60 * 1024
    init?(transfer: Data, state: [String: Any]) {
        guard transfer.count <= Self.transferLimit,
              let input = try? JSONSerialization.jsonObject(with: transfer) as? [String: Any],
              let key = Self.clockKey(state), input.count == 3, input["key"] as? String == key,
              let value = input["offset"] as? NSNumber, !isBoolean(value), let offset = Int(exactly: value),
              (-15_000...15_000).contains(offset),
              let rows = input["lines"] as? [[String: Any]], (1...600).contains(rows.count) else { return nil }
        var result = [Line]()
        let timed = rows[0]["ms"] != nil
        for row in rows {
            guard row.count == (timed ? 2 : 1),
                  let text = row["text"] as? String, text.utf16.count <= 1537,
                  !text.unicodeScalars.contains(where: {
                      CharacterSet.controlCharacters.contains($0) && !CharacterSet.whitespacesAndNewlines.contains($0)
                  }) else { return nil }
            var at: Int?
            if timed {
                guard let n = Self.number(row["ms"]), n - offset > (result.last?.time ?? -15_001) else { return nil }
                at = n - offset
            }
            result.append(Line(time: at, text: text))
        }
        guard result.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else { return nil }
        self.key = key
        self.fromPhone = true
        self.lines = result
    }

    func matches(_ state: [String: Any]) -> Bool {
        (fromPhone ? Self.clockKey(state) : Self.fileKey(state)) == key
    }

    fileprivate static func number(_ value: Any?) -> Int? {
        guard let value = value as? NSNumber, !isBoolean(value), let n = Int(exactly: value),
              (0...86_400_000).contains(n) else { return nil }
        return n
    }

    struct Cue: Equatable {
        let index: Int?
        let waitMs: Int?
        static let idle = Cue(index: nil, waitMs: nil)
    }

    func current(state: [String: Any], ageMs: Int64?) -> Int? {
        cue(state: state, ageMs: ageMs).index
    }

    /// Read the current line and schedule just the next timestamp. Recompute
    /// from the player's sample on every wake so late wakeups never accumulate.
    func cue(state: [String: Any], ageMs: Int64?, earlierMs: Int = 0,
             anchor: WatchCueAnchor? = nil) -> Cue {
        guard timed, matches(state), (-15_000...15_000).contains(earlierMs),
              let time = WatchPlaybackTime(state: state, ageMs: ageMs, anchor: anchor),
              time.position < Double(time.duration) else { return .idle }
        let next = lines.partitioningIndex(after: Int(time.position) + earlierMs)
        let index = next > 0 && !lines[next - 1].text.isEmpty ? next - 1 : nil
        // Empty lines mark rests. Wake both at their start and at the next
        // sung line. Apply the offset to cues, never to the end of playback.
        let nextTime = next < lines.count ? lines[next].time : nil
        let boundary = nextTime.map { $0 - earlierMs } ?? time.duration
        return Cue(index: index, waitMs: time.wait(until: boundary))
    }

    private static let stamp = try! NSRegularExpression(pattern: #"^(?:\[(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?\]|<(\d{1,3}):([0-5]?\d)(?:[.:](\d{1,3}))?>)"#)
    private static let word = try! NSRegularExpression(pattern: #"<\d{1,3}:[0-5]?\d(?:[.:]\d{1,3})?>"#)
    private static let tag = try! NSRegularExpression(pattern: #"^\[(ar|artist|ti|title|al|album|by|au|author|length|re|ve|la|language|tool|id|offset|kana|tool_version|version|encoder|composer|lyricist|ms|encoding)\s*:\s*([^\]]*)\]$"#, options: .caseInsensitive)

    private static func parse(_ text: String) -> [Line]? {
        guard !text.unicodeScalars.contains(where: {
            ($0.value < 32 && ![9, 10, 13].contains($0.value)) || (127...159).contains($0.value)
        }) else { return nil }
        var plain: [Line] = []
        var groups: [Int: [String]] = [:]
        var offset = 0, count = 0, bytes = 0
        var mixed = false
        let source = text.first == "\u{FEFF}" ? String(text.dropFirst()) : text
        let rows = source.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        guard rows.count <= 601 else { return nil }
        for raw in rows {
            guard raw.utf16.count <= 768 else { return nil }
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let m = tag.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)) {
                if (line as NSString).substring(with: m.range(at: 1)).lowercased() == "offset" {
                    offset = Int((line as NSString).substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)) ?? 0
                    guard (-60_000...60_000).contains(offset) else { return nil }
                }
                continue
            }
            var times: [Int] = []
            while let m = stamp.firstMatch(in: line, range: NSRange(location: 0, length: line.utf16.count)) {
                let angle = line.first == "<"
                if angle && !times.isEmpty { break }
                let start = angle ? 4 : 1
                let value = line as NSString
                guard let min = Int(value.substring(with: m.range(at: start))),
                      let sec = Int(value.substring(with: m.range(at: start + 1))) else { return nil }
                let fraction = m.range(at: start + 2)
                let digits = fraction.location == NSNotFound ? "" : value.substring(with: fraction)
                guard let ms = Int((digits + "000").prefix(3)) else { return nil }
                times.append((min * 60 + sec) * 1_000 + ms)
                count += 1
                if count > 600 { return nil }
                line = value.substring(from: m.range.length).trimmingCharacters(in: .whitespaces)
                if angle { break }
            }
            if !times.isEmpty {
                line = word.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: line.utf16.count),
                                                     withTemplate: "").trimmingCharacters(in: .whitespaces)
            }
            if !line.isEmpty {
                plain.append(Line(time: nil, text: line))
                if times.isEmpty { mixed = true }
            }
            for time in times {
                var parts = groups[time] ?? []
                if !line.isEmpty && !parts.contains(line) {
                    bytes += line.utf8.count
                    guard bytes <= 65_536 else { return nil }
                    parts.append(line)
                }
                groups[time] = parts
            }
        }
        guard (1...600).contains(plain.count) else { return nil }
        if mixed || groups.isEmpty { return plain }
        var result: [Line] = []
        for time in groups.keys.sorted() {
            let adjusted = max(0, time - offset)
            if let last = result.last, last.time == adjusted {
                if !last.text.isEmpty { return plain }
                result.removeLast()
            }
            result.append(Line(time: adjusted, text: groups[time]!.joined(separator: "\n")))
        }
        return result
    }
}

#if !os(Windows)
/// Remember only a numeric correction for this player, recording and cue
/// schedule. A different cut or an already adjusted iPhone version starts fresh.
struct WatchLyricTiming {
    static let step = 250
    static let range = -15_000...15_000
    private static let preference = "watchLyricTiming.v1"
    private let key: String?
    private(set) var earlierMs = 0

    init() { key = nil }

    init(document: WatchLyrics, state: [String: Any], player: String,
         defaults: UserDefaults = .standard) {
        guard document.timed, document.matches(state), player.utf8.count == 32,
              let source = state["source"] as? String,
              let title = state["title"] as? String, let artist = state["artist"] as? String,
              let album = state["album"] as? String,
              [title, artist, album].allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              let duration = WatchLyrics.number(state["duration"]), duration > 0,
              let input = try? JSONSerialization.data(withJSONObject:
                [player, source, title, artist, album, duration, document.lines.compactMap(\.time)] as [Any])
        else { key = nil; return }
        let fingerprint = SHA256.hash(data: input).map { String(format: "%02x", $0) }.joined()
        key = fingerprint
        if let value = Self.entries(defaults).first(where: { $0[fingerprint] != nil })?[fingerprint],
           Self.range.contains(value), value.isMultiple(of: Self.step) {
            earlierMs = value
        }
    }

    private static func entries(_ defaults: UserDefaults) -> [[String: Int]] {
        defaults.array(forKey: preference) as? [[String: Int]] ?? []
    }

    mutating func set(_ value: Int, defaults: UserDefaults = .standard) {
        guard Self.range.contains(value), value.isMultiple(of: Self.step) else { return }
        earlierMs = value
        guard let key else { return }
        var entries = Self.entries(defaults).filter { $0[key] == nil }
        if value != 0 { entries.insert([key: value], at: 0) }
        defaults.set(Array(entries.prefix(64)), forKey: Self.preference)
    }
}
#endif

private extension Array where Element == WatchLyrics.Line {
    func partitioningIndex(after ms: Int) -> Int {
        var low = 0, high = count
        while low < high {
            let mid = low + (high - low) / 2
            if let time = self[mid].time, time <= ms { low = mid + 1 }
            else { high = mid }
        }
        return low
    }
}
