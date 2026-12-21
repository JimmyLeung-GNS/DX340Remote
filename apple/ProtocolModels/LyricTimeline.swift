import Foundation

/// In-memory presentation only. No song metadata or text is included in a clock request.
struct LyricTimeline {
    struct Frame: Equatable {
        let primary: String
        let translation: String
        let next: String
        let paused: Bool
        let delayMs: Int?
    }
    struct Sample: Equatable {
        let position: Int
        let rate: Double

        init?(state: [String: Any], key: String, duration: Int) {
            guard state["lyricsClockKey"] as? String == key,
                  LyricTimeline.integer(state["duration"]) == duration,
                  let code = LyricTimeline.integer(state["playbackState"]), [2, 3].contains(code),
                  let playing = state["playing"] as? NSNumber, isBoolean(playing), playing.boolValue == (code == 3),
                  let position = LyricTimeline.integer(state["position"]), position < duration,
                  let speed = state["playbackSpeed"] as? NSNumber, !isBoolean(speed),
                  (code == 2 ? speed.doubleValue == 0 : speed.doubleValue > 0 && speed.doubleValue <= 16)
            else { return nil }
            self.position = position
            self.rate = speed.doubleValue
        }

        init?(tick: [String: Any], token: String, key: String, duration: Int) {
            guard !token.isEmpty, tick["token"] as? String == token, tick["key"] as? String == key,
                  let position = LyricTimeline.integer(tick["position"]), position < duration,
                  let speed = tick["speed"] as? NSNumber, !isBoolean(speed),
                  speed.doubleValue > 0, speed.doubleValue <= 16 else { return nil }
            self.position = position
            self.rate = speed.doubleValue
        }

        /// Only the precise position and rate are refreshed by the subscription.
        /// Reject a pause or track transition that raced the start request.
        init?(start: [String: Any], state: [String: Any], key: String, duration: Int) {
            guard let previous = Self(state: state, key: key, duration: duration),
                  start["key"] as? String == key,
                  let position = LyricTimeline.integer(start["position"]), position < duration,
                  let speed = start["speed"] as? NSNumber, !isBoolean(speed),
                  speed.doubleValue >= 0, speed.doubleValue <= 16,
                  (speed.doubleValue == 0) == (previous.rate == 0) else { return nil }
            self.position = position
            self.rate = speed.doubleValue
        }
    }

    private struct Line {
        let ms: Int
        let primary: String
        let translation: String
    }
    let key: String
    let duration: Int
    private let lines: [Line]
    private let offset: Int

    private static func integer(_ raw: Any?, range: ClosedRange<Int> = 0...86_400_000) -> Int? {
        guard let number = raw as? NSNumber, !isBoolean(number), let n = Int(exactly: number.doubleValue),
              range.contains(n) else { return nil }
        return n
    }

    /// Bound bytes, not just graphemes. ActivityKit has a 4 KB total budget.
    static func label(_ value: String, bytes: Int = 196) -> String {
        let cleaned = value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if cleaned.utf8.count <= bytes { return cleaned }
        var result = ""
        for c in cleaned {
            if result.utf8.count + c.utf8.count + 3 > bytes { break }
            result.append(c)
        }
        return result + "…"
    }

    init?(input: [String: Any], state: [String: Any]) {
        guard let key = input["key"] as? String, key.utf8.count == 64,
              key.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              state["lyricsClockKey"] as? String == key,
              let duration = Self.integer(state["duration"]), duration > 0,
              let offset = Self.integer(input["offset"], range: -15_000...15_000),
              let rows = input["lines"] as? [[String: Any]], (1...600).contains(rows.count) else { return nil }
        var lines: [Line] = []
        var bytes = 0
        for row in rows {
            guard let ms = Self.integer(row["ms"]), ms > (lines.last?.ms ?? -1),
                  let text = row["text"] as? String, let second = (row["translation"] ?? "") as? String,
                  text.utf16.count <= 768, second.utf16.count <= 768,
                  ![text, second].contains(where: { value in
                      value.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) && !CharacterSet.whitespacesAndNewlines.contains($0) }
                  }) else { return nil }
            bytes += text.utf8.count + second.utf8.count
            guard bytes <= 131_072 else { return nil }
            let trimmed = Self.label(text)
            lines.append(Line(ms: ms, primary: trimmed, translation: trimmed.isEmpty ? "" : Self.label(second)))
        }
        guard lines.contains(where: { !$0.primary.isEmpty && $0.ms - offset < duration }) else { return nil }
        self.key = key
        self.offset = offset
        self.duration = duration
        self.lines = lines
    }

    /// Compute a fresh line on each sample, including backward seeks. Empty lines are real rests.
    func frame(_ sample: Sample, elapsedMs: Int) -> Frame? {
        guard (0...3_600_000).contains(elapsedMs) else { return nil }
        let position = sample.position + Int(Double(elapsedMs) * sample.rate)
        guard position < duration else { return nil }
        let ms = position + offset
        var low = 0, high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if lines[mid].ms <= ms { low = mid + 1 } else { high = mid }
        }
        let current = low > 0 ? lines[low - 1] : nil
        let upcoming = low < lines.count && lines[low].ms - offset < duration ? lines[low] : nil
        let until = (upcoming.map { $0.ms - offset } ?? duration) - position
        let delay = sample.rate == 0 ? nil : Int(min(3_600_000.0, (Double(until) / sample.rate).rounded(.up)))
        return Frame(primary: current?.primary ?? "", translation: current?.translation ?? "",
                     next: upcoming?.primary ?? "", paused: sample.rate == 0, delayMs: delay)
    }
}
