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

    func testMangoSingleIndicationKeepsFullHostAndRecordingChecks() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["duration"] = 86_400_000
        let host = "ABEiM0RVZneImaq7zN3u_w"
        let legacy = "00112233-4455-6677-8899-aabbccddeeff"
        let reply: [String: Any] = ["v": 1, "id": "", "hostEpoch": host, "type": "MANGO_TIME",
                                     "data": ["key": clock, "position": 86_400_000]]
        let bytes = try JSONSerialization.data(withJSONObject: reply)
        let frames = try Wire.frames(bytes, capacity: 182, id: 1)
        XCTAssertEqual(frames.map(\.count), [182])
        let receiver = Reassembler(now: { 0.0 })
        let packet = try XCTUnwrap(receiver.acceptTimed(try XCTUnwrap(frames.first)))
        let value = try XCTUnwrap(JSONSerialization.jsonObject(with: packet.bytes) as? [String: Any])
        func observe(_ epoch: String, age: Duration = .zero) -> MangoTimerReading? {
            MangoTimerReading.accept(value, state: song, host: epoch, enabled: true, age: age)
        }
        XCTAssertEqual(observe(host)?.position, 86_400_000)
        XCTAssertNil(observe(legacy))
        XCTAssertNil(observe("ABEiM0RVZneImaq7zN3u_g"))
        XCTAssertNil(observe(host, age: .seconds(3)))
        song["lyricsClockKey"] = String(repeating: "a", count: 63) + "b"
        XCTAssertNil(observe(host))
    }

    func testMangoTimeInterleavedWithSlowFileDoesNotInheritItsAgeOrNextSong() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["title"] = "First"
        song["duration"] = 594_000
        song["position"] = 594_000  // Android can project the old track's end.
        song["playbackSpeed"] = 1.0
        let host = "11111111-2222-3333-4444-555555555555"
        let lines = (0..<188).map {
            String(format: "[%02d:%02d.00]Marker %03d ", $0 / 60, $0 % 60, $0)
                + String(repeating: "x", count: 31)
        }.joined(separator: "\n")
        let result: [String: Any] = ["v": 1, "id": "file", "hostEpoch": host,
                                     "type": "RESULT", "data": reply(lines)]
        let bytes = try JSONSerialization.data(withJSONObject: result)
        let start = ContinuousClock.now
        for capacity in [512, 182] {
            let parts = try Wire.frames(bytes, capacity: capacity, id: 1)
            if capacity == 512 { XCTAssertEqual(parts.count, 21) }
            var now = 0.0
            let receiver = Reassembler(now: { now })
            var samples: [MangoTimerSample] = []
            let seconds = [8, 11, 16, 21]
            for (index, part) in parts.dropLast().enumerated() {
                now = Double(index) * 24 / Double(parts.count - 1)
                XCTAssertNil(try receiver.acceptTimed(part))
                let stride = capacity == 512 ? 3 : 6
                guard (index + 1) % stride == 0, samples.count < seconds.count else { continue }
                let ms = seconds[samples.count] * 1_000
                let event: [String: Any] = ["v": 1, "id": "", "hostEpoch": host, "type": "MANGO_TIME",
                                             "data": ["key": clock, "position": ms]]
                let frames = try Wire.frames(JSONSerialization.data(withJSONObject: event),
                                             capacity: capacity, id: UInt16(samples.count + 2))
                XCTAssertEqual(frames.count, capacity == 512 ? 1 : 2)
                for frame in frames.dropLast() {
                    XCTAssertNil(try receiver.acceptTimed(frame))
                    now += 0.125
                }
                let packet = try XCTUnwrap(receiver.acceptTimed(try XCTUnwrap(frames.last)))
                XCTAssertEqual(packet.assembly, capacity == 512 ? 0 : 0.125, accuracy: 0.0001)
                let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: packet.bytes) as? [String: Any])
                let reading = try XCTUnwrap(MangoTimerReading.accept(decoded, state: song, host: host,
                    enabled: true, age: .seconds(packet.assembly)))
                XCTAssertEqual(reading.position, ms)
                let sample = MangoTimerSample(reading: reading, received: start + .seconds(now - packet.assembly))
                XCTAssertEqual(sample.event(state: song, sampleID: "first", now: start + .seconds(now))?["stale"] as? Bool, false)
                samples.append(sample)
            }
            now = 24
            let complete = try XCTUnwrap(receiver.acceptTimed(try XCTUnwrap(parts.last)))
            XCTAssertEqual(complete.bytes, bytes)
            XCTAssertEqual(complete.assembly, 24)
            let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: complete.bytes) as? [String: Any])
            let fields = try XCTUnwrap(decoded["data"] as? [String: Any])
            let document = try XCTUnwrap(WatchLyrics(reply: fields, state: song))
            XCTAssertEqual(document.lines.count, 188)
            XCTAssertEqual(samples.count, 4)
            let sample = try XCTUnwrap(samples.last)
            XCTAssertNil(sample.ageMs(at: start + .seconds(now)))
            XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: sample.reading.last), "Last 00:21")
            XCTAssertEqual(sample.event(state: song, sampleID: "first", now: start + .seconds(now))?["stale"] as? Bool, true)
            var next = song
            next["title"] = "Second"
            next["lyricsClockKey"] = String(repeating: "e", count: 64)
            next["musicLyricsKey"] = String(repeating: "f", count: 64)
            XCTAssertNotNil(WatchLyricTrack(song)?.reader(for: next))
            XCTAssertFalse(document.matches(next))
            XCTAssertNil(sample.event(state: next, sampleID: "second", now: start + .seconds(now)))
            XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: next, reading: sample.reading.last), "–:––")
        }
    }

    func testReaderResumesOnlyAfterFreshStateOnTheSameSavedPlayer() throws {
        var link = WatchReaderLink()
        let page = WatchReaderPage(track: try XCTUnwrap(WatchLyricTrack(state)), player: "saved",
                                   opening: link, sample: "before")
        func status(player: String = "saved", authorized: Bool = true, verified: Bool = true,
                    sample: String = "after", retrying: Bool = false,
                    song: [String: Any]? = nil) -> WatchReaderPage.Status {
            page.status(link: link, player: player, authorized: authorized, verified: verified,
                        sample: sample, retrying: retrying, state: song ?? state)
        }
        XCTAssertEqual(status(sample: "before"), .ready)
        XCTAssertEqual(status(authorized: false, retrying: true), .closed)
        link.release(retrying: true)
        XCTAssertNotEqual(link.lease, page.opening.lease)
        XCTAssertEqual(status(player: "", authorized: false, verified: false, sample: "", retrying: true), .waiting)
        XCTAssertEqual(status(authorized: false), .closed)
        XCTAssertEqual(status(player: ""), .closed)
        XCTAssertEqual(status(player: "other"), .closed)
        XCTAssertEqual(status(verified: false), .waiting)
        XCTAssertEqual(status(sample: ""), .waiting)
        XCTAssertEqual(status(sample: "before"), .waiting)
        XCTAssertEqual(status(), .ready)
        var wrong = state
        wrong["sourceEpoch"] = "other"
        XCTAssertEqual(status(song: wrong), .closed)
        wrong = state
        wrong["source"] = "com.ibasso.music"
        XCTAssertEqual(status(song: wrong), .closed)
        let old = link
        link.release(retrying: true)
        XCTAssertNotEqual(old.lease, link.lease)
        XCTAssertEqual(status(sample: "third"), .ready)
        // A background transition, approval prompt, Disconnect or abandoned retry
        // closes the original sheet even after reconnecting to that player.
        link.release(retrying: false)
        XCTAssertEqual(status(), .closed)
        link.release(retrying: true)
        XCTAssertEqual(status(authorized: false, retrying: true), .closed)
    }

    func testWristReturnRequiresTheMatchingNewStateBeforeReadingTheNextSong() throws {
        var link = WatchReaderLink()
        var wrist = WatchLinkLifecycle()
        XCTAssertTrue(wrist.open())
        wrist.receivedGrant(withState: true)
        var current = state
        current["title"] = "First"
        let track = try XCTUnwrap(WatchLyricTrack(current))
        let page = WatchReaderPage(track: track, player: "saved", opening: link, sample: "opened")
        func status(player: String = "saved", authorized: Bool = true,
                    sample: String = "returned") -> WatchReaderPage.Status {
            page.status(link: link, player: player, authorized: authorized, verified: wrist.canControl,
                        sample: sample, retrying: false, state: current)
        }
        XCTAssertEqual(status(sample: "opened"), .ready)
        let confirmed = wrist.canControl
        XCTAssertTrue(wrist.dim())
        link.dim(confirmed: confirmed, sample: "last-before-dim")
        XCTAssertEqual(link.session, page.opening.session)
        XCTAssertNotEqual(link.lease, page.opening.lease)
        XCTAssertEqual(status(), .checking)
        XCTAssertEqual(status(player: "other"), .closed)
        XCTAssertEqual(status(authorized: false), .closed)
        current["title"] = "Second"
        current["musicLyricsKey"] = String(repeating: "3", count: 64)
        current["lyricsClockKey"] = String(repeating: "4", count: 64)
        XCTAssertTrue(wrist.open())
        wrist.requestedState("wake")
        XCTAssertFalse(wrist.receivedState("late"))
        XCTAssertEqual(status(sample: "push"), .checking)
        XCTAssertTrue(wrist.receivedState("wake"))
        link.refreshed(sample: "")
        link.refreshed(sample: "last-before-dim")
        XCTAssertEqual(status(), .checking)
        link.refreshed(sample: "returned")
        XCTAssertEqual(status(), .ready)
        XCTAssertEqual(track.reader(for: current)?.file, current["musicLyricsKey"] as? String)
        XCTAssertFalse(track.acceptsFileCompletion(current))
        XCTAssertEqual(status(sample: "opened"), .waiting)
    }

    func testDimCannotKeepAnUnverifiedReaderOrSpanAnotherGrant() throws {
        let original = WatchReaderLink()
        let page = WatchReaderPage(track: try XCTUnwrap(WatchLyricTrack(state)), player: "saved",
                                   opening: original, sample: "before")
        func returned(_ link: WatchReaderLink, _ new: [String: Any]? = nil) -> WatchReaderPage.Status {
            page.status(link: link, player: "saved", authorized: true, verified: true,
                        sample: "after", retrying: true, state: new ?? state)
        }
        for (verified, sample) in [(false, "before"), (true, "")] {
            var link = original
            link.dim(confirmed: verified, sample: sample)
            link.refreshed(sample: "after")
            XCTAssertEqual(returned(link), .closed)
        }
        for retrying in [true, false] {
            var link = original
            link.dim(confirmed: true, sample: "before")
            link.release(retrying: retrying)
            link.refreshed(sample: "after")
            XCTAssertEqual(returned(link), .closed)
        }
        var link = original
        link.dim(confirmed: true, sample: "before")
        var other = state
        other["sourceEpoch"] = "other"
        XCTAssertEqual(returned(link, other), .closed)
        link.dim(confirmed: false, sample: "before")
        XCTAssertEqual(returned(link), .closed)
    }

    func testMangoTimerNeverDisplaysTheClampedSessionOrAdvancesFromAge() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["position"] = 594_000
        song["duration"] = 594_000
        song["playbackSpeed"] = 1.0
        let live = MangoTimerReading(key: clock, position: 410_000, stale: false)
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: nil), "–:––")
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: live), "06:50")
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: live.last), "Last 06:50")
        XCTAssertTrue(try XCTUnwrap(WatchPlaybackTime(state: song, ageMs: 301)).needsCorrection(live))

        let now = ContinuousClock.now
        let anchor = WatchCueAnchor(reading: live, received: now - .milliseconds(250))
        let cues = try XCTUnwrap(WatchPlaybackTime(state: song, ageMs: 100_000, anchor: anchor, now: now))
        XCTAssertEqual(cues.position, 410_250, accuracy: 0.1)
        XCTAssertFalse(cues.needsCorrection(live))
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: live), "06:50")
        let doc = try XCTUnwrap(WatchLyrics(reply: reply("[06:49]A\n[06:55]B"), state: song))
        XCTAssertNil(doc.cue(state: song, ageMs: 400).index)
        XCTAssertEqual(doc.cue(state: song, ageMs: 400, anchor: anchor).index, 0)
        song["lyricsClockKey"] = String(repeating: "b", count: 64)
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: live), "–:––")
        XCTAssertEqual(WatchPlaybackTime(state: song, ageMs: 10, anchor: anchor, now: now)?.position, 594_000)
        song["playbackState"] = 2
        song["playing"] = false
        song["position"] = 423_321
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: live), "07:03")
    }

    func testElapsedTimeAndLyricsShareTheSameMovingClock() throws {
        var s = state
        s["duration"] = 594_000
        s["position"] = 409_750
        s["playbackSpeed"] = 1.0
        let doc = try XCTUnwrap(WatchLyrics(reply: reply("[06:50]A"), state: s))
        let time = try XCTUnwrap(WatchPlaybackTime(state: s, ageMs: 250))
        XCTAssertEqual(time.elapsed, "06:50")
        XCTAssertEqual(time.nextSecondMs, 1_000)
        XCTAssertNil(doc.cue(state: s, ageMs: 249).index)
        XCTAssertEqual(doc.cue(state: s, ageMs: 250).index, 0)
        XCTAssertEqual(doc.cue(state: s, ageMs: 0, earlierMs: 250).index, 0)
        XCTAssertEqual(WatchPlaybackTime(state: s, ageMs: 0)?.elapsed, "06:49")
        XCTAssertEqual(WatchPlaybackTime(state: s, ageMs: 300_000)?.elapsed, "09:54")
        XCTAssertNil(WatchPlaybackTime(state: s, ageMs: 300_000)?.nextSecondMs)
        s["playing"] = false
        s["playbackState"] = 2
        XCTAssertEqual(WatchPlaybackTime(state: s, ageMs: 7_000)?.elapsed, "06:49")
        XCTAssertNil(WatchPlaybackTime(state: s, ageMs: 7_000)?.nextSecondMs)
        XCTAssertNil(WatchPlaybackTime(state: s, ageMs: nil))
        s["position"] = -1
        XCTAssertNil(WatchPlaybackTime(state: s, ageMs: 0))
    }

    func testMangoTimeKeepsCorrectCueOnRefreshOnlyWhileSampleIsFresh() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["duration"] = 594_000
        song["position"] = 594_000
        song["playbackSpeed"] = 1.0
        let now = ContinuousClock.now
        let reading = MangoTimerReading(key: clock, position: 410_000, stale: false)
        let sample = MangoTimerSample(reading: reading, received: now)
        let refreshed = now + .milliseconds(2_100)
        let after = try XCTUnwrap(sample.cueAnchor(state: song, ageMs: 10, now: refreshed))
        XCTAssertEqual(after, sample)
        XCTAssertEqual(WatchPlaybackTime(state: song, ageMs: 10, anchor: after, now: refreshed)?.position, 412_100)
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: reading), "06:50")
        // An in-flight clock event must be compared at the same instant as
        // a fractional state sample, not rounded backwards by transport delay.
        song["position"] = 412_250
        XCTAssertNil(sample.cueAnchor(state: song, ageMs: 10, now: refreshed))
        song["position"] = 594_000
        XCTAssertNil(sample.cueAnchor(state: song, ageMs: 0, now: now + .seconds(3)))
        XCTAssertNil(sample.cueAnchor(state: song, ageMs: 0, now: now - .milliseconds(1)))
        let latest = MangoTimerSample(reading: .init(key: clock, position: 412_000, stale: false), received: refreshed)
        XCTAssertEqual(latest.cueAnchor(state: song, ageMs: 0, keeping: after, now: refreshed), after)
        let seek = MangoTimerSample(reading: .init(key: clock, position: 14_000, stale: false), received: refreshed)
        XCTAssertEqual(seek.cueAnchor(state: song, ageMs: 0, keeping: after, now: refreshed), seek)
        song["lyricsClockKey"] = String(repeating: "b", count: 64)
        XCTAssertNil(sample.cueAnchor(state: song, ageMs: 0, keeping: after, now: refreshed))
        song["lyricsClockKey"] = clock
        song["playing"] = false
        song["playbackState"] = 2
        XCTAssertNil(sample.cueAnchor(state: song, ageMs: 0, keeping: after, now: refreshed))
    }

    func testRepeatedClampedEndDoesNotEraseCorrectedCuesAfterClockExpires() throws {
        var song = state
        song["title"] = "Night Crossing"
        song["source"] = "com.ibasso.music"
        song["duration"] = 594_000
        song["position"] = 594_000
        song["playbackSpeed"] = 1.0
        let now = ContinuousClock.now
        let reading = MangoTimerReading(key: clock, position: 410_000, stale: false)
        let sample = MangoTimerSample(reading: reading, received: now)
        let anchor = try XCTUnwrap(sample.cueAnchor(state: song, ageMs: 0, now: now))
        let later = now + .milliseconds(4_500)
        func refresh(_ update: [String: Any]) -> WatchCueAnchor? {
            sample.refreshedCueAnchor(previous: song, state: song.merging(update) { _, new in new },
                                      ageMs: 0, existing: anchor, now: later)
        }
        let held = try XCTUnwrap(refresh([:]))
        XCTAssertEqual(held, anchor)
        XCTAssertNil(held.ageMs(at: later))
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: song, reading: reading.last), "Last 06:50")
        XCTAssertEqual(WatchPlaybackTime(state: song, ageMs: 0, anchor: held, now: later)?.position, 414_500)
        XCTAssertNil(sample.refreshedCueAnchor(previous: song, state: song, ageMs: 0, existing: nil, now: later))
        XCTAssertNil(refresh(["position": 21_000]))
        XCTAssertNil(refresh(["playbackSpeed": 0.5]))
        XCTAssertNil(refresh(["sourceEpoch": "different"]))
        XCTAssertNil(refresh(["title": "Another recording"]))
        XCTAssertNil(refresh(["playing": false, "playbackState": 2]))
        XCTAssertNil(refresh(["lyricsClockKey": String(repeating: "a", count: 63) + "1"]))
    }

    func testProjectedMangoStateAfterSleepDoesNotAdvanceTheLineEarly() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["title"] = "Night Crossing"
        song["duration"] = 594_000
        song["position"] = 222
        song["playbackSpeed"] = 1.0
        let now = ContinuousClock.now
        let first = MangoTimerSample(reading: .init(key: clock, position: 0, stale: false), received: now)
        let original = try XCTUnwrap(first.cueAnchor(state: song, ageMs: 1_510, now: now))
        let last = MangoTimerSample(reading: .init(key: clock, position: 414_000, stale: false),
                                    received: now + .milliseconds(413_531))
        let held = try XCTUnwrap(last.cueAnchor(state: song, ageMs: 415_260, keeping: original, now: last.received))
        XCTAssertEqual(held, original)
        let later = now + .milliseconds(451_594)
        var next = song
        next["position"] = 450_737
        let words = try XCTUnwrap(WatchLyrics(reply: reply("[07:28.58]First\n[07:32.01]Second"), state: song))
        let age: Int64 = 2_593
        XCTAssertEqual(words.current(state: next, ageMs: age), 1)
        var refresh = WatchStateRefresh()
        let stamp = String(repeating: "3", count: 32)
        refresh.grant(["watchUpdates": true])
        song["watchRevision"] = stamp
        XCTAssertFalse(refresh.observe(&song))
        next["watchRevision"] = stamp
        let same = refresh.observe(&next)
        XCTAssertTrue(same)
        XCTAssertNil(next["watchRevision"])
        let kept = last.refreshedCueAnchor(previous: song, state: next, ageMs: age,
                                           existing: held, sameRevision: same, now: later)
        XCTAssertEqual(kept, original)
        XCTAssertEqual(WatchPlaybackTime(state: next, ageMs: age, anchor: kept, now: later)?.position, 451_594)
        XCTAssertEqual(WatchPlaybackTime.mangoLabel(state: next, reading: last.reading.last), "Last 06:54")
        XCTAssertEqual(refresh.request("more"), stamp)
        var projected = try XCTUnwrap(refresh.refreshed(["watchRevision": stamp, "position": 460_153],
                                                        id: "more", current: next))
        let repeated = refresh.observe(&projected)
        XCTAssertTrue(repeated)
        XCTAssertEqual(last.refreshedCueAnchor(previous: next, state: projected, ageMs: 3_102,
                                               existing: kept, sameRevision: repeated, now: later + .milliseconds(9_925)), held)
        projected["watchRevision"] = String(repeating: "4", count: 32)
        let changed = refresh.observe(&projected)
        XCTAssertFalse(changed)
        XCTAssertNil(last.refreshedCueAnchor(previous: next, state: projected, ageMs: 3_102,
                                             existing: kept, sameRevision: changed, now: later + .milliseconds(9_925)))
    }

    func testSameRevisionCannotInventCorrectionsOrTransferThemToAnotherSong() throws {
        var song = state
        song["source"] = "com.ibasso.music"
        song["title"] = "Night Crossing"
        song["position"] = 24_000
        let now = ContinuousClock.now
        let sample = MangoTimerSample(reading: .init(key: clock, position: 20_000, stale: false), received: now)
        let anchor = try XCTUnwrap(sample.cueAnchor(state: song, ageMs: 0, now: now))
        func keep(_ change: [String: Any], age: Int64? = 0) -> WatchCueAnchor? {
            sample.refreshedCueAnchor(previous: song, state: song.merging(change) { _, new in new },
                                      ageMs: age, existing: anchor, sameRevision: true, now: now + .seconds(4))
        }
        XCTAssertEqual(keep(["position": 30_000]), anchor)
        XCTAssertNil(keep(["position": 23_999]))
        XCTAssertNil(keep(["position": 30_000], age: nil))
        XCTAssertNil(keep(["position": 30_000], age: -1))
        XCTAssertNil(keep(["playing": false, "playbackState": 2]))
        XCTAssertNil(keep(["playbackSpeed": 1.0]))
        XCTAssertNil(keep(["sourceEpoch": "changed"]))
        XCTAssertNil(keep(["title": "Other recording"]))
        XCTAssertNil(keep(["duration": 49_000]))
        XCTAssertNil(keep(["musicLyricsKey": String(repeating: "3", count: 64)]))
        XCTAssertNil(keep(["lyricsClockKey": String(repeating: "3", count: 64)]))
        XCTAssertNil(sample.refreshedCueAnchor(previous: song, state: song, ageMs: 0,
                                               existing: nil, sameRevision: true, now: now + .seconds(4)))
        var updates = WatchStateRefresh()
        let stamp = String(repeating: "7", count: 32)
        func observe(_ value: String?) -> Bool {
            var fresh = song
            fresh["watchRevision"] = value
            return updates.observe(&fresh)
        }
        XCTAssertFalse(observe(stamp))
        XCTAssertFalse(observe(stamp))
        updates.grant(["watchUpdates": true])
        XCTAssertFalse(observe(nil))
        XCTAssertFalse(observe(nil))
        XCTAssertFalse(observe("oops"))
        XCTAssertFalse(observe(stamp))
        XCTAssertTrue(observe(stamp))
        updates.grant(["watchUpdates": true])
        XCTAssertFalse(observe(stamp))
        XCTAssertFalse(observe(nil))
        XCTAssertFalse(observe(stamp))
    }

    func testOpenReaderFollowsRecordingsButNotSessionChanges() throws {
        for source in ["com.ibasso.music", "com.apple.android.music"] {
            var next = state
            next["source"] = source
            let reader = try XCTUnwrap(WatchLyricTrack(next))
            next["position"] = 21_000
            next["playbackState"] = 2
            XCTAssertEqual(reader.reader(for: next), reader)
            next["playbackState"] = 6
            XCTAssertNil(reader.reader(for: next))
            XCTAssertTrue(reader.sameSession(next))
            next["playbackState"] = 3
            next["musicLyricsKey"] = nil
            next["lyricsClockKey"] = nil
            XCTAssertNil(reader.reader(for: next))
            next["musicLyricsKey"] = String(repeating: "b", count: 64)
            next["lyricsClockKey"] = String(repeating: "e", count: 64)
            let replacement = try XCTUnwrap(reader.reader(for: next))
            XCTAssertNotEqual(reader.id, replacement.id)
            XCTAssertFalse(reader.matches(next))
            XCTAssertTrue(replacement.matches(next))
            XCTAssertNil(WatchLyrics(reply: reply("[00:01]Old"), state: next))
            var valid = reply("[00:01]New")
            valid["key"] = replacement.file
            XCTAssertNotNil(WatchLyrics(reply: valid, state: next))
            next["sourceEpoch"] = "other"
            XCTAssertNil(reader.reader(for: next))
            next["sourceEpoch"] = "1"
            next["source"] = source == "com.ibasso.music" ? "com.apple.android.music" : "com.ibasso.music"
            XCTAssertNil(reader.reader(for: next))
        }
    }

    func testOpenReaderRejectsSplitRecordingUpdatesOnConsecutiveChanges() throws {
        for source in ["com.ibasso.music", "com.apple.android.music"] {
            var song = state
            song["source"] = source
            song["title"] = "First"
            song["artist"] = "Performer"
            song["album"] = "Concert"
            var previous = try XCTUnwrap(WatchLyricTrack(song))
            for (title, nextClock, nextFile) in [("Second", "b", "e"), ("Third", "c", "f")] {
                var tagsFirst = song
                tagsFirst["title"] = title
                XCTAssertFalse(previous.matches(tagsFirst))
                XCTAssertNil(previous.reader(for: tagsFirst))
                // The next ordinal can change both handles before the title.
                song["lyricsClockKey"] = String(repeating: nextClock, count: 64)
                XCTAssertNil(previous.reader(for: song))
                tagsFirst["lyricsClockKey"] = song["lyricsClockKey"]
                XCTAssertNil(previous.reader(for: tagsFirst), "Old file under the new clock")
                song["musicLyricsKey"] = String(repeating: nextFile, count: 64)
                XCTAssertNil(previous.reader(for: song))
                song["title"] = title
                let confirmed = try XCTUnwrap(previous.reader(for: song))
                XCTAssertFalse(previous.matches(song))
                XCTAssertTrue(confirmed.matches(song))
                previous = confirmed
            }
        }
    }

    func testWatchReaderAcceptsALateHandleOnlyForTheCurrentSong() throws {
        var song = state
        song["title"] = "First"
        song["musicLyricsKey"] = nil
        let first = try XCTUnwrap(WatchLyricTrack(song))
        song["musicLyricsKey"] = file
        let local = try XCTUnwrap(first.reader(for: song))
        XCTAssertEqual(local.file, file)
        song["playbackState"] = 6
        XCTAssertNil(local.reader(for: song))
        song["playbackState"] = 3
        XCTAssertEqual(local.reader(for: song), local)
        song["musicLyricsKey"] = String(repeating: "e", count: 64)
        XCTAssertNil(local.reader(for: song))
        song["title"] = "Second"
        XCTAssertNil(local.reader(for: song), "New file under the previous clock")
        song["lyricsClockKey"] = String(repeating: "b", count: 64)
        song["musicLyricsKey"] = nil
        let phoneOnly = try XCTUnwrap(local.reader(for: song))
        XCTAssertNil(phoneOnly.file)
        XCTAssertNotEqual(phoneOnly.clock, first.clock)
    }

    func testClockCanCompleteAFileWithoutRestartingTheWatchReader() throws {
        for source in ["com.ibasso.music", "com.apple.android.music"] {
            var song = state
            song["source"] = source
            song["title"] = "First"
            song["artist"] = "Performer"
            let previous = try XCTUnwrap(WatchLyricTrack(song))
            song["title"] = "Next"
            song["lyricsClockKey"] = nil
            XCTAssertNil(previous.reader(for: song), "Outgoing file under the new title")
            song["musicLyricsKey"] = String(repeating: "c", count: 64)
            let early = try XCTUnwrap(previous.reader(for: song))
            XCTAssertNotEqual(previous.readerID, early.readerID)
            XCTAssertNil(early.clock)
            XCTAssertTrue(early.acceptsFileCompletion(song))
            let bytes = try JSONSerialization.data(withJSONObject:
                ["key": String(repeating: "b", count: 64), "lines": [["text": "Chosen", "ms": 1200]], "offset": 0] as [String: Any])
            XCTAssertNil(WatchLyricTrack.PhoneChoice(transfer: bytes, state: song))
            song["lyricsClockKey"] = String(repeating: "b", count: 64)
            let complete = try XCTUnwrap(early.reader(for: song))
            XCTAssertEqual(early.readerID, complete.readerID)
            XCTAssertTrue(early.acceptsFileCompletion(song))
            let choice = try XCTUnwrap(WatchLyricTrack.PhoneChoice(transfer: bytes, state: song))
            XCTAssertNil(choice.lyrics(for: early))
            XCTAssertNotNil(choice.lyrics(for: complete))
            for (field, wrong) in ["title": "Other", "artist": "Different", "sourceEpoch": "changed",
                                    "lyricsClockKey": clock, "musicLyricsKey": file] {
                var mismatch = song
                mismatch[field] = wrong
                XCTAssertFalse(complete.acceptsFileCompletion(mismatch), field)
            }
        }
    }

    func testPhoneChoiceSurvivesALateLocalFileForOnlyOneRecording() throws {
        var song = state
        song["title"] = "First"
        song["musicLyricsKey"] = nil
        let packet = try JSONSerialization.data(withJSONObject:
            ["key": clock, "lines": [["text": "Chosen", "ms": 1200]], "offset": 250] as [String: Any])
        let choice = try XCTUnwrap(WatchLyricTrack.PhoneChoice(transfer: packet, state: song))
        let original = try XCTUnwrap(choice.lyrics(for: WatchLyricTrack(song)))
        XCTAssertTrue(original.fromPhone)
        XCTAssertEqual(original.lines.first?.time, 950)
        song["musicLyricsKey"] = file
        song["position"] = 23_000
        XCTAssertEqual(choice.lyrics(for: WatchLyricTrack(song)), original)
        XCTAssertNil(choice.lyrics(for: nil))
        for (key, value) in ["title": "Another", "artist": "Another", "sourceEpoch": "2",
                             "source": "com.ibasso.music", "lyricsClockKey": file] {
            var changed = song
            changed[key] = value
            XCTAssertNil(choice.lyrics(for: WatchLyricTrack(changed)))
        }
        song["lyricsClockKey"] = file
        XCTAssertNil(WatchLyricTrack.PhoneChoice(transfer: packet, state: song))
    }

    func testOnlyCompletedMusicMissReportsMissingLyrics() {
        XCTAssertEqual(WatchLyricTrack.readNotice("LYRICS_UNAVAILABLE"), "No matching LRC in Music.")
        XCTAssertEqual(WatchLyricTrack.readNotice("SOURCE_TIMEOUT"), "Music check timed out.")
        XCTAssertEqual(WatchLyricTrack.readNotice("INVALID_LYRICS"), "File incomplete. Try again.")
        XCTAssertEqual(WatchLyricTrack.readNotice("EXPIRED_ITEM"), "Song changed.")
        for code in ["SOURCE_BUSY", "UI_BUSY"] {
            XCTAssertEqual(WatchLyricTrack.readNotice(code), "Player busy. Try again.")
        }
        for code in ["MUSIC_FOLDER_UNAVAILABLE", "STALE_LIBRARY"] {
            XCTAssertEqual(WatchLyricTrack.readNotice(code), "Check Music folder access.")
        }
        for code in [nil, "PERMISSION_REVOKED", "UNKNOWN"] {
            XCTAssertEqual(WatchLyricTrack.readNotice(code), "Couldn’t read lyrics.")
        }
    }

    func testMusicRetryCoversAnOutgoingReadButStopsOnAMissOrMalformedReply() {
        for code in ["UI_BUSY", "SOURCE_BUSY"] {
            let waits = (0..<20).compactMap { WatchLyricTrack.retryDelay(["code": code], after: $0) }
            XCTAssertLessThanOrEqual(waits.count, 14)
            XCTAssertGreaterThan(waits.reduce(0, +), 45_000)
            XCTAssertLessThanOrEqual(waits.reduce(0, +), 46_000)
            XCTAssertNil(WatchLyricTrack.retryDelay(["code": code], after: -1))
            XCTAssertNil(WatchLyricTrack.retryDelay(["code": code, "text": "ignored"], after: 0))
        }
        for code in ["LYRICS_UNAVAILABLE", "SOURCE_TIMEOUT", "EXPIRED_ITEM", "PERMISSION_REVOKED"] {
            XCTAssertNil(WatchLyricTrack.retryDelay(["code": code], after: 0))
        }
    }

    func testNextSongWithNoFileCanOnlyReceiveItsOwnPhoneTransfer() throws {
        let first = try XCTUnwrap(WatchLyricTrack(state))
        var next = state
        next["musicLyricsKey"] = nil
        next["lyricsClockKey"] = String(repeating: "f", count: 64)
        let destination = try XCTUnwrap(first.reader(for: next))
        XCTAssertNil(destination.file)
        func message(_ key: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["key": key, "offset": 0, "lines": [["ms": 0, "text": "Test"]]] as [String: Any])
        }
        XCTAssertNil(try WatchLyrics(transfer: message(clock), state: next))
        XCTAssertNotNil(try WatchLyrics(transfer: message(XCTUnwrap(destination.clock)), state: next))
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

    func testWakesAtCueBoundariesIncludingRestsAndEndWithoutPolling() throws {
        var player = state
        player["playbackSpeed"] = 1.0
        player["duration"] = 2400
        let doc = try XCTUnwrap(WatchLyrics(reply: reply("[0:00.503]A\n[0:00.603]B\n[0:01.1]\n[0:02]C"), state: player))
        func at(_ elapsed: Int64) -> WatchLyrics.Cue { doc.cue(state: player, ageMs: elapsed) }
        XCTAssertEqual(at(0), .init(index: nil, waitMs: 3))
        XCTAssertEqual(at(3), .init(index: 0, waitMs: 100))
        // A delayed update should go directly to the right line, then wait only
        // for the remaining time to the next boundary.
        XCTAssertEqual(at(120), .init(index: 1, waitMs: 480))
        XCTAssertEqual(at(600), .init(index: nil, waitMs: 900))
        XCTAssertEqual(at(1500), .init(index: 3, waitMs: 400))
        XCTAssertEqual(at(1900), .idle)
        player["position"] = 608
        player["playing"] = false
        player["playbackState"] = 2
        XCTAssertEqual(at(6000), .init(index: 1, waitMs: nil))
        player["musicLyricsKey"] = clock
        XCTAssertEqual(at(0), .idle)
    }

    func testEarlierLaterAtFractionalSpeedAndAfterASeek() throws {
        var player = state
        let doc = try XCTUnwrap(WatchLyrics(reply: reply("[0:01]A\n[0:02]B"), state: player))
        func at(_ age: Int64, _ adjustment: Int) -> WatchLyrics.Cue {
            doc.cue(state: player, ageMs: age, earlierMs: adjustment)
        }
        XCTAssertEqual(at(0, 0), .init(index: nil, waitMs: 334))
        XCTAssertEqual(at(0, 250).waitMs, 167)
        XCTAssertEqual(at(166, 250).index, nil)
        XCTAssertEqual(at(167, 250), .init(index: 0, waitMs: 667))
        XCTAssertEqual(at(499, -250).waitMs, 1)
        XCTAssertEqual(at(500, -250), .init(index: 0, waitMs: 667))
        XCTAssertEqual(at(500, 15_001), .idle)
        player["position"] = 1900
        XCTAssertEqual(at(0, 250).index, 1)
        player["position"] = 100
        XCTAssertEqual(at(0, 250).index, nil)
        player["playbackSpeed"] = 0
        XCTAssertEqual(at(0, 0), .idle)
        player["playbackSpeed"] = Double.leastNonzeroMagnitude
        XCTAssertEqual(at(0, 0).waitMs, 86_400_000)
    }

    #if !os(Windows)
    func testWatchCorrectionIsBoundToTheRecordingAndScheduleWithoutSavingWords() throws {
        let suite = "WatchTimingTests." + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        var player = state
        player["title"] = "Timing fixture"
        player["artist"] = "Test artist"
        player["album"] = "Test album"
        let scope = String(repeating: "4", count: 32)
        func load(_ source: String, _ identity: String) throws -> WatchLyricTiming {
            let doc = try XCTUnwrap(WatchLyrics(reply: reply(source), state: player))
            return WatchLyricTiming(document: doc, state: player, player: identity, defaults: prefs)
        }
        let file = "[0:01]Private cue"
        var timing = try load(file, scope)
        timing.set(250, defaults: prefs)
        timing.set(251, defaults: prefs)
        timing.set(15_250, defaults: prefs)
        XCTAssertEqual(try load(file, scope).earlierMs, 250)
        XCTAssertEqual(try load(file, String(repeating: "3", count: 32)).earlierMs, 0)
        XCTAssertEqual(try load("[0:00.75]Private cue", scope).earlierMs, 0)
        player["album"] = "Another recording"
        XCTAssertEqual(try load(file, scope).earlierMs, 0)
        player["album"] = ""
        var temporary = try load(file, scope)
        temporary.set(-250, defaults: prefs)
        XCTAssertEqual(temporary.earlierMs, -250)
        XCTAssertEqual(try load(file, scope).earlierMs, 0)
        player["album"] = "Test album"
        let persisted = String(describing: prefs.persistentDomain(forName: suite))
        for value in ["Private cue", "Timing fixture", "Test artist", "Test album", scope] {
            XCTAssertFalse(persisted.contains(value))
        }
        timing.set(0, defaults: prefs)
        XCTAssertEqual(try load(file, scope).earlierMs, 0)
    }

    #endif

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
