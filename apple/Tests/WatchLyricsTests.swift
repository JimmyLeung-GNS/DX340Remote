import XCTest
@testable import DXProtocol

final class WatchLyricsTests: XCTestCase {
    private let file = String(repeating: "d", count: 64)
    private let clock = String(repeating: "a", count: 64)
    private var state: [String: Any] {
        ["source": "com.apple.android.music", "sourceEpoch": "1", "musicLyricsKey": file,
         "lyricsClockKey": clock, "playing": true, "playbackState": 3, "position": 500,
         "duration": 48_000, "playbackSpeed": 1.5]
    }
    private func reply(_ text: String) -> [String: Any] {
        ["key": file, "format": "music-lrc", "excerpt": false, "text": text]
    }

    func testOnlyFullFilesForTheSameRecording() throws {
        let input = reply("[00:03]A")
        let doc = try XCTUnwrap(WatchLyrics(reply: input, state: state))
        XCTAssertFalse(doc.fromPhone)
        for (name, value) in ["excerpt": true, "version": "other", "format": "panel", "key": clock,
                              "code": "EXPIRED_ITEM", "excerptNumber": 0] as [String: Any] {
            var bad = input
            bad[name == "excerptNumber" ? "excerpt" : name] = value
            XCTAssertNil(WatchLyrics(reply: bad, state: state))
        }
        var changed = state
        changed["musicLyricsKey"] = clock
        XCTAssertFalse(doc.matches(changed))
        XCTAssertNil(doc.current(state: changed, ageMs: 7000))
        for (name, value) in ["sourceEpoch": "", "source": "third-party", "musicLyricsKey": "other",
                              "playbackState": true] as [String: Any] {
            var other = state
            other[name] = value
            XCTAssertNil(WatchLyrics.fileKey(other))
        }
    }

    func testTimedFileFollowsLiveSpeedRestOffsetTranslationAndSeek() throws {
        var mango = state
        mango["source"] = "com.ibasso.music"
        let text = "\u{FEFF}[ti:Fixture]\r\n[ar:Test]\r\n[offset:100]\r\n" +
            "[00:01.20]<00:01.20>A<00:02.00>B\r\n[00:01.2]一\n[00:03.500]\n[00:05][00:12]C"
        let doc = try XCTUnwrap(WatchLyrics(reply: reply(text), state: mango))
        XCTAssertEqual(doc.lines.map(\.text), ["AB\n一", "", "C", "C"])
        XCTAssertEqual(doc.lines.map(\.time), [1100, 3400, 4900, 11900])
        XCTAssertNil(doc.current(state: mango, ageMs: 399))
        XCTAssertEqual(doc.current(state: mango, ageMs: 400), 0)
        XCTAssertNil(doc.current(state: mango, ageMs: 2000))
        XCTAssertEqual(doc.current(state: mango, ageMs: 7600), 3)
        XCTAssertNil(doc.current(state: mango, ageMs: 40_000))
        mango["playing"] = false
        mango["playbackState"] = 2
        mango["position"] = 6400
        XCTAssertEqual(doc.current(state: mango, ageMs: 200_000), 2)
        mango["position"] = 1180
        XCTAssertEqual(doc.current(state: mango, ageMs: 0), 0)
        mango["position"] = true
        XCTAssertNil(doc.current(state: mango, ageMs: 0))
    }

    func testUnmarkedLinesStayReadableAndLimitsAreEnforced() throws {
        let mixed = try XCTUnwrap(WatchLyrics(reply: reply("[00:01.5]A\nB"), state: state))
        XCTAssertFalse(mixed.timed)
        XCTAssertEqual(mixed.lines.map(\.text), ["A", "B"])
        XCTAssertNil(mixed.current(state: state, ageMs: 500))
        for bad in ["", "[ar:artist]\n[00:21]", "a\u{01}", "[offset:70000]\nA",
                    String(repeating: "A", count: 769), String(repeating: "A\n", count: 601),
                    String(repeating: "[00:01]", count: 601) + "A",
                    String(repeating: String(repeating: "A", count: 99) + "\n", count: 450)] {
            XCTAssertNil(WatchLyrics(reply: reply(bad), state: state))
        }
    }

    func testPairedPhoneCanSendOneBoundedDocumentWithoutFolderAccess() throws {
        var phoneOnly = state
        phoneOnly.removeValue(forKey: "musicLyricsKey")
        let lines: [[String: Any]] = [["ms": 0, "text": "A"], ["ms": 4000, "text": "B\n二"]]
        func message(_ content: [[String: Any]], _ token: String, _ offset: Any) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["key": token, "lines": content, "offset": offset])
        }
        let payload = try message(lines, clock, 500)
        let doc = try XCTUnwrap(WatchLyrics(transfer: payload, state: phoneOnly))
        XCTAssertTrue(doc.fromPhone)
        XCTAssertTrue(doc.matches(phoneOnly))
        XCTAssertEqual(doc.current(state: phoneOnly, ageMs: 2000), 1)
        XCTAssertEqual(doc.lines.last?.text, "B\n二")
        let plain = try XCTUnwrap(WatchLyrics(transfer: message([["text": "A"]], clock, 0), state: phoneOnly))
        XCTAssertFalse(plain.timed)
        for bad in [try message(lines, file, 0), try message(lines.reversed(), clock, 0),
                    try message(lines, clock, 15001), try message(lines, clock, true),
                    try message([["text": "A", "ms": 5], ["text": "B"]], clock, 0),
                    try message([["text": "A", "ms": false]], clock, 0),
                    try message([["text": "A", "credits": "panel"]], clock, 0),
                    Data(repeating: 0, count: 61_441)] {
            XCTAssertNil(WatchLyrics(transfer: bad, state: phoneOnly))
        }
        phoneOnly["lyricsClockKey"] = file
        XCTAssertFalse(doc.matches(phoneOnly))
        XCTAssertNil(WatchLyrics(transfer: payload, state: phoneOnly))
    }
}
