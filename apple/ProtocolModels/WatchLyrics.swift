import Foundation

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

    private static func number(_ value: Any?) -> Int? {
        guard let value = value as? NSNumber, !isBoolean(value), let n = Int(exactly: value),
              (0...86_400_000).contains(n) else { return nil }
        return n
    }

    /// Advance locally while visible. A state change resets the elapsed time.
    /// Do not guess a line for a stale clock, an intro, a rest or plain text.
    func current(state: [String: Any], ageMs: Int64?) -> Int? {
        guard timed, matches(state),
              let duration = Self.number(state["duration"]), duration > 0,
              let position = Self.number(state["position"]), position < duration,
              let playing = state["playing"] as? NSNumber, isBoolean(playing),
              playing.boolValue == (Self.number(state["playbackState"]) == 3),
              let ageMs, (0...86_400_000).contains(ageMs) else { return nil }
        var now = position
        if playing.boolValue {
            guard let speed = state["playbackSpeed"] as? NSNumber, !isBoolean(speed),
                  speed.doubleValue > 0, speed.doubleValue <= 16 else { return nil }
            now += Int(Double(ageMs) * speed.doubleValue)
        }
        guard now < duration else { return nil }
        let index = lines.partitioningIndex(after: now) - 1
        return index >= 0 && !lines[index].text.isEmpty ? index : nil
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
