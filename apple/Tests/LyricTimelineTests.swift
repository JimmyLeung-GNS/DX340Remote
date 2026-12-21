import XCTest
@testable import DXProtocol

final class LyricTimelineTests: XCTestCase {
    private let key = String(repeating: "a", count: 64)
    private var input: [String: Any] {
        ["key": key, "offset": 250, "lines": [
            ["ms": 1000, "text": "A", "translation": "一"],
            ["ms": 2000, "text": ""],
            ["ms": 3000, "text": "B"],
            ["ms": 4250, "text": "Past the end"]
        ]]
    }
    private var state: [String: Any] {
        ["lyricsClockKey": key, "position": 500, "duration": 4000, "playing": true,
         "playbackState": 3, "playbackSpeed": 2.0]
    }

    func testTimelineSeeksRateOffsetAndRests() throws {
        let timeline = try XCTUnwrap(LyricTimeline(input: input, state: state))
        let sample = try XCTUnwrap(LyricTimeline.Sample(state: state, key: key, duration: 4000))
        func frame(_ ms: Int) -> LyricTimeline.Frame? { timeline.frame(sample, elapsedMs: ms) }
        XCTAssertEqual(frame(0)?.next, "A")
        XCTAssertEqual(frame(0)?.delayMs, 125)
        XCTAssertEqual(frame(124)?.primary, "")
        XCTAssertEqual(frame(125)?.primary, "A")
        XCTAssertEqual(frame(125)?.translation, "一")
        XCTAssertEqual(frame(125)?.next, "")
        XCTAssertEqual(frame(625)?.primary, "")
        XCTAssertEqual(frame(625)?.next, "B")
        XCTAssertEqual(frame(1125)?.primary, "B")
        XCTAssertEqual(frame(1125)?.next, "")
        XCTAssertEqual(frame(1125)?.delayMs, 625)
        XCTAssertEqual(frame(625)?.primary, "")
        XCTAssertNil(frame(1750))
        XCTAssertNil(frame(-1))
        XCTAssertNil(frame(Int.max))
    }

    func testPauseDoesNotAdvanceAndTicksRequireMatchingSongAndSession() throws {
        var paused = state
        paused["position"] = 1250
        paused["playing"] = false
        paused["playbackState"] = 2
        paused["playbackSpeed"] = 0
        let timeline = try XCTUnwrap(LyricTimeline(input: input, state: paused))
        let sample = try XCTUnwrap(LyricTimeline.Sample(state: paused, key: key, duration: 4000))
        let frame = try XCTUnwrap(timeline.frame(sample, elapsedMs: 50000))
        XCTAssertTrue(frame.paused)
        XCTAssertEqual(frame.primary, "A")
        XCTAssertNil(frame.delayMs)
        let tick: [String: Any] = ["key": key, "token": "session", "position": 1234, "speed": 1]
        func decode(_ data: [String: Any]) -> LyricTimeline.Sample? {
            LyricTimeline.Sample(tick: data, token: "session", key: key, duration: 4000)
        }
        XCTAssertEqual(decode(tick)?.position, 1234)
        for (k, badValue) in [("key","b" as Any), ("token","expired"), ("position",false), ("position",4000),
                               ("speed",true), ("speed",0), ("speed",17), ("speed",Double.nan), ("position",2.5)] {
            var bad = tick
            bad[k] = badValue
            XCTAssertNil(decode(bad), k)
        }
        for (k, badValue) in [("playing",1 as Any), ("playbackState",7), ("playbackSpeed",0),
                               ("duration",2000), ("position",-1), ("lyricsClockKey","wrong")] {
            var bad = state
            bad[k] = badValue
            XCTAssertNil(LyricTimeline.Sample(state: bad, key: key, duration: 4000), k)
        }
    }

    func testSubscriptionStartsFromFreshSampleAndRejectsRaces() throws {
        let start: [String: Any] = ["key": key, "position": 3100, "speed": 1]
        func decode(_ data: [String: Any], _ source: [String: Any]) -> LyricTimeline.Sample? {
            LyricTimeline.Sample(start: data, state: source, key: key, duration: 4000)
        }
        let fresh = try XCTUnwrap(decode(start, state))
        let timeline = try XCTUnwrap(LyricTimeline(input: input, state: state))
        XCTAssertEqual(timeline.frame(fresh, elapsedMs: 0)?.primary, "B")
        XCTAssertEqual(fresh.rate, 1.0)
        for (k, value) in [("key","other" as Any), ("position", -1), ("position", 4000),
                           ("position", true), ("speed", false), ("speed", 17), ("speed", 0)] {
            var invalid = start
            invalid[k] = value
            XCTAssertNil(decode(invalid, state), k)
        }
        var paused = state
        paused["playbackState"] = 2
        paused["playing"] = false
        paused["playbackSpeed"] = 0
        XCTAssertNil(decode(start, paused))
        var stopped = start
        stopped["speed"] = 0
        XCTAssertEqual(decode(stopped, paused)?.position, 3100)
    }

    func testRejectInvalidOrOversizedLines() {
        for rows: [[String: Any]] in [
            [], [["ms": 0, "text": " "]], [["ms": true, "text": "A"]],
            [["ms": 1050, "text": "A"], ["ms": 1050, "text": "B"]],
            [["ms": 1050, "text": "A"], ["ms": 10, "text": "B"]],
            [["ms": 5000, "text": "Past end"]], [["ms": 1, "text": "\u{0000}"]],
            [["ms": 1, "text": String(repeating: "A", count: 769)]],
            (0...600).map { ["ms": $0, "text": "a"] },
            (0..<400).map { ["ms": $0, "text": String(repeating: "音", count: 240)] }
        ] {
            var bad = input
            bad["lines"] = rows
            XCTAssertNil(LyricTimeline(input: bad, state: state))
        }
        for (k, badValue) in [("key", "expired" as Any), ("offset", 15001), ("offset", -15001), ("offset", true)] {
            var bad = input
            bad[k] = badValue
            XCTAssertNil(LyricTimeline(input: bad, state: state))
        }
        let long = LyricTimeline.label(String(repeating: "🎧樂", count: 100))
        XCTAssertLessThanOrEqual(long.utf8.count, 196)
        XCTAssertTrue(long.hasSuffix("…"))
        XCTAssertEqual(LyricTimeline.label("  One\n Two "), "One Two")
    }
}
