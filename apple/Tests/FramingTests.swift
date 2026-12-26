import XCTest
@testable import DXProtocol

final class FramingTests: XCTestCase {
    func testLargeReplyFinishesOnlyWhileTheRequestedMusicFileMakesProgress() throws {
        var now = 0.0
        let link = Reassembler(now: { now })
        let id = "dx1-" + String(repeating: "1", count: 32) + "-12"
        let host = "ABEiM0RVZneImaq7zN3u_w"
        let key = String(repeating: "b", count: 64)
        let body = String(repeating: "a", count: 10_000)
        let json = #"{"v":1,"id":"\#(id)","hostEpoch":"\#(host)","type":"RESULT","data":{"key":"\#(key)","format":"music-lrc-zlib","zlib":"\#(body)","excerpt":false}}"#
        let bytes = Data(json.utf8)
        let parts = try Wire.frames(bytes, capacity: 512, id: 1)
        XCTAssertEqual(parts.count, 21)
        func wait(_ elapsed: Int64 = 30_000) -> Int64 {
            link.musicFileWaitMs(id: id, host: host, key: key, elapsedMs: elapsed)
        }
        // Preserve the 17 observed fragments' spacing with a synthetic request start.
        let arrivals = [7.719, 8.579, 9.704, 11.032, 11.985, 13.782, 14.985, 15.704, 16.672,
                        17.391, 18.704, 19.672, 20.500, 22.782, 23.500, 24.469, 26.516]
        for (i, t) in arrivals.enumerated() {
            now = t
            XCTAssertNil(try link.accept(parts[i]))
        }
        now = 30
        XCTAssertEqual(Double(wait()), 6_516, accuracy: 1)
        XCTAssertEqual(wait(29_999), 0)
        XCTAssertEqual(link.musicFileWaitMs(id: "old", host: host, key: key, elapsedMs: 30_000), 0)
        XCTAssertEqual(link.musicFileWaitMs(id: id, host: "other", key: key, elapsedMs: 30_000), 0)
        XCTAssertEqual(link.musicFileWaitMs(id: id, host: host, key: String(repeating: "a", count: 64), elapsedMs: 30_000), 0)
        for (i, t) in [31.0, 38.0, 42.1].enumerated() {
            now = t
            XCTAssertNil(try link.accept(parts[17 + i]))
        }
        now = 44.999
        XCTAssertEqual(wait(44_999), 1)
        XCTAssertEqual(wait(45_000), 0)
        XCTAssertEqual(try link.accept(parts.last!), bytes)
        XCTAssertEqual(wait(44_999), 0)

        let small = try Wire.frames(bytes, capacity: 182, id: 2)
        now = 50
        XCTAssertNil(try link.accept(small[0]))
        XCTAssertEqual(wait(), 0)
        now = 52
        XCTAssertNil(try link.accept(small[1]))
        now = 60
        XCTAssertEqual(wait(), 2_000)
        let unrelated = Data(json.replacingOccurrences(of: "RESULT", with: "ACCEPTED").utf8)
        for frame in try Wire.frames(unrelated, capacity: 182, id: 3).prefix(2) {
            XCTAssertNil(try link.accept(frame))
        }
        now = 62
        XCTAssertEqual(wait(), 0)
        link.clear()
        let tiny = try Wire.frames(bytes, capacity: 20, id: 4)
        for frame in tiny.prefix(3) { XCTAssertNil(try link.accept(frame)) }
        XCTAssertEqual(wait(), 0)
        for frame in tiny.dropFirst(3).prefix(17) { XCTAssertNil(try link.accept(frame)) }
        XCTAssertEqual(wait(), 10_000)
        now = 61
        XCTAssertEqual(wait(), 0)
        now = 62
        link.clear()
        XCTAssertEqual(wait(), 0)
    }

    func testMangoTimeForegroundWaitsForOlderReadThenSubscribesOnce() {
        var link = MangoTimeSubscription()
        var check = PlayerStateCheck()
        func next() -> MangoTimeSubscription.Change? {
            link.change(visible: true, waiting: check.waiting, hasSpace: true)
        }
        link.enqueued("GET_STATE", enabled: true)
        check.begin("before-sleep")
        link.suspended = true
        XCTAssertFalse(link.enabled(visible: true)) // UIKit is still resigning.
        XCTAssertEqual(next(), .pause)
        link.enqueued("SUBSCRIBE_STATE", enabled: false)
        link.suspended = false
        XCTAssertNil(next())
        check.acknowledge("before-sleep")
        check.clear("different-read")
        XCTAssertNil(next())
        check.clear("before-sleep")
        XCTAssertEqual(next(), .refresh)
        link.enqueued("GET_STATE", enabled: true)
        XCTAssertNil(next())
        // An unrelated subscription (e.g. Live Lyrics) has no timer field.
        link.enqueued("SUBSCRIBE_STATE", enabled: nil)
        XCTAssertNil(next())
    }

    func testMangoTimeRestoresAfterSuspendedGrantOrTimeoutAndHonorsDisconnect() {
        var link = MangoTimeSubscription()
        link.suspended = true
        link.enqueued("AUTHORIZE", enabled: link.enabled(visible: false))
        XCTAssertNil(link.change(visible: true, waiting: false, hasSpace: true))
        link.suspended = false
        XCTAssertNil(link.change(visible: false, waiting: false, hasSpace: true))
        XCTAssertNil(link.change(visible: true, waiting: false, hasSpace: false))
        XCTAssertEqual(link.change(visible: true, waiting: false, hasSpace: true), .refresh)
        var check = PlayerStateCheck()
        check.begin("background")
        XCTAssertNil(link.change(visible: true, waiting: check.waiting, hasSpace: true))
        _ = check.expired("background", approvedLink: true, otherPending: true)
        XCTAssertEqual(link.change(visible: true, waiting: check.waiting, hasSpace: true), .refresh)
        link.enqueued("REQUEST_CONTROL", enabled: true)
        XCTAssertNil(link.change(visible: true, waiting: false, hasSpace: true))
        link.suspended = true
        XCTAssertNil(link.change(visible: false, waiting: false, hasSpace: false))
        XCTAssertEqual(link.change(visible: false, waiting: false, hasSpace: true), .pause)
        link.resetLink()
        XCTAssertNil(link.change(visible: true, waiting: false, hasSpace: true))
        XCTAssertFalse(link.enabled(visible: true))
        link.suspended = false
        XCTAssertNil(link.change(visible: true, waiting: false, hasSpace: true))
    }

    func testMusicLyricCompressionOnlyAcceptsOneValidStreamForTheCurrentFile() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("protocol/fixtures/music-lyrics-zlib.json"))
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        let encoded = try XCTUnwrap(fixture["encoded"])
        let key = String(repeating: "a", count: 64)
        let version = String(repeating: "b", count: 32)
        let file: [String: Any] = ["format": "music-lrc-zlib", "key": key, "zlib": encoded, "excerpt": false]
        func read(_ changes: [String: Any] = [:], version: String? = nil) -> [String: Any] {
            lyricReply("RESULT", data: file.merging(changes) { _, new in new }, key: key,
                       musicFile: true, version: version)
        }
        let local = read()
        XCTAssertEqual(local.count, 4)
        XCTAssertEqual(local["format"] as? String, "music-lrc")
        XCTAssertEqual(local["text"] as? String, fixture["text"])
        XCTAssertEqual(read(["version": version], version: version)["version"] as? String, version)
        XCTAssertEqual(read(["key": "stale"])["code"] as? String, "EXPIRED_ITEM")
        XCTAssertEqual(try XCTUnwrap(read(["zlib": fixture["maximum"]!])["text"] as? String).utf8.count, 40_960)
        let stream = try XCTUnwrap(Data(base64Encoded: encoded))
        var corrupt = stream
        corrupt[6] ^= 1
        let bad = ["!!!!", String(encoded.dropLast(4)), fixture["overLimit"]!, fixture["invalidUtf8"]!,
                   (stream + stream).base64EncodedString(), (stream + Data([0])).base64EncodedString(),
                   corrupt.base64EncodedString(), encoded + "\n", String(repeating: "A", count: 40_964)]
        for rejected in bad.map({ read(["zlib": $0]) }) + [
            lyricReply("RESULT", data: file, key: key), read(["excerpt": true]), read(["excerpt": 0]),
            read(["text": "extra"]), read(["format": "music-lrc"]), read(["version": version]),
            read(version: version), read(["version": "other"], version: version), read(version: "list")
        ] {
            XCTAssertEqual(rejected as? [String: String], ["code": "INVALID_LYRICS"])
        }
    }

    func testMangoTimeBridgePreservesOriginalDeadlineAfterARefresh() throws {
        let key = String(repeating: "a", count: 64)
        let now = ContinuousClock.now
        var song: [String: Any] = ["source": "com.ibasso.music", "sourceEpoch": "session",
            "lyricsClockKey": key, "playing": true, "playbackState": 3, "duration": 594_000]
        let sample = MangoTimerSample(reading: MangoTimerReading(key: key, position: 410_000, stale: false), received: now)
        let fresh = try XCTUnwrap(sample.event(state: song, sampleID: "one", now: now + .milliseconds(950)))
        XCTAssertEqual(fresh["ageMs"] as? Int64, 950)
        XCTAssertEqual(fresh["position"] as? Int, 410_000)
        XCTAssertEqual(fresh["stale"] as? Bool, false)
        let replay = try XCTUnwrap(sample.event(state: song, sampleID: "two", now: now + .milliseconds(2_999)))
        XCTAssertEqual(replay["stateSampleId"] as? String, "two")
        XCTAssertEqual(replay["ageMs"] as? Int64, 2_999)
        let expired = try XCTUnwrap(sample.event(state: song, sampleID: "two", now: now + .seconds(3)))
        XCTAssertEqual(expired["stale"] as? Bool, true)
        XCTAssertEqual(expired["position"] as? Int, 410_000)
        XCTAssertNil(sample.event(state: song, sampleID: "two", now: now - .seconds(1)))
        XCTAssertNil(sample.event(state: song, sampleID: "", now: now))
        song["lyricsClockKey"] = String(repeating: "b", count: 64)
        XCTAssertNil(sample.event(state: song, sampleID: "three", now: now))
        song["lyricsClockKey"] = key
        song["playing"] = false
        XCTAssertNil(sample.event(state: song, sampleID: "four", now: now))
    }

    func testMangoTimeSharedFixtures() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let json = try Data(contentsOf: root.appendingPathComponent("protocol/fixtures/mango-time.json"))
        let fixture = try JSONSerialization.jsonObject(with: json) as! [String: Any]
        for item in fixture["cases"] as! [[String: Any]] {
            func merged(_ field: String, in base: [String: Any]) -> [String: Any] {
                let original = base[field] as! [String: Any]
                return original.merging(item[field] as? [String: Any] ?? [:]) { _, new in new }
            }
            var packet = merged("reply", in: fixture)
            packet["data"] = merged("data", in: packet)
            let result = MangoTimerReading.accept(packet, state: merged("state", in: fixture), host: "host",
                enabled: item["enabled"] as? Bool ?? true, age: .milliseconds(item["ageMs"] as? Int ?? 0))
            XCTAssertEqual(result?.position, item["expected"] as? Int, item["name"] as! String)
        }
    }

    func testMangoTimeOnlyForLiveMatchingRecordingAndEpoch() throws {
        let key = String(repeating: "a", count: 64)
        let track: [String: Any] = ["source": "com.ibasso.music", "sourceEpoch": "1",
                                    "playing": true, "playbackState": 3,
                                    "duration": 594_000, "position": 594_000, "lyricsClockKey": key]
        let packet: [String: Any] = ["v": 1, "type": "MANGO_TIME", "id": "", "hostEpoch": "host",
                                     "data": ["key": key, "position": 410_000]]
        func read(_ change: [String: Any] = [:], state: [String: Any] = [:], enabled: Bool = true,
                  age: Duration = .zero) -> MangoTimerReading? {
            MangoTimerReading.accept(packet.merging(change) { _, new in new },
                state: track.merging(state) { _, new in new }, host: "host", enabled: enabled, age: age)
        }
        XCTAssertEqual(read()?.position, 410_000)
        XCTAssertEqual(read(age: .milliseconds(2900))?.stale, false)
        XCTAssertNil(read(enabled: false))
        XCTAssertNil(read(age: .seconds(3)))
        XCTAssertNil(read(["hostEpoch": "retired"]))
        XCTAssertNil(read(["id": "pending"]))
        XCTAssertNil(read(["type": "STATE_CHANGED"]))
        XCTAssertNil(read(["v": true]))
        XCTAssertNil(read(state: ["source": "com.apple.android.music"]))
        XCTAssertNil(read(state: ["playing": 1]))
        XCTAssertNil(read(state: ["playbackState": 2]))
        XCTAssertNil(read(state: ["sourceEpoch": ""]))
        XCTAssertNil(read(state: ["lyricsClockKey": String(repeating: "b", count: 64)]))
        XCTAssertNil(read(["data": ["key": "other", "position": 1000]]))
        XCTAssertNil(read(["data": ["key": key, "position": 1000, "text": "other"]]))
        for bad in [true, false, -1, 1500, 595_000, 2000.4, "1000"] as [Any] {
            XCTAssertNil(read(["data": ["key": key, "position": bad]]))
        }
        XCTAssertEqual(read(["data": ["key": key, "position": 0]])?.position, 0)
    }

    func testPlaybackAgeUsesTheFirstFrameOfThisMessageOnly() throws {
        var now = 2.0
        let assembler = Reassembler(now: { now })
        let state = Data(repeating: 1, count: 22)
        let a = try Wire.frames(state, capacity: 20, id: 1)
        let b = try Wire.frames(state, capacity: 20, id: 2)
        XCTAssertNil(try assembler.acceptTimed(a[0]))
        now += 0.25
        XCTAssertNil(try assembler.acceptTimed(b[0]))
        now += 0.125
        let complete = try XCTUnwrap(assembler.acceptTimed(a[1]))
        XCTAssertEqual(complete.bytes, state)
        XCTAssertEqual(complete.assembly, 0.375)
        XCTAssertEqual(try assembler.acceptTimed(b[1])?.assembly, 0.125)
        now += 2
        let single = try Wire.frames(Data([1]), capacity: 20, id: 1)
        XCTAssertEqual(try assembler.acceptTimed(single[0])?.assembly, 0)
        XCTAssertNil(try assembler.acceptTimed(b[0]))
        assembler.clear()
        XCTAssertThrowsError(try assembler.acceptTimed(b[1]))
    }

    func testOnlyACleanErrorMayTriggerLocalLyricFallback() {
        let key = String(repeating: "7", count: 64)
        let miss = ["code": "LYRICS_UNAVAILABLE"]
        let file = ["key": key, "format": "music-lrc"]
        XCTAssertEqual(lyricReply("RESULT", data: file, key: key) as? [String: String], file)
        XCTAssertEqual(lyricReply("ERROR", data: miss, key: key) as? [String: String], miss)
        let invalid: [(String, [String: Any])] = [
            ("RESULT", miss), ("RESULT", ["code": "LYRICS_UNAVAILABLE", "key": key]),
            ("ERROR", ["code": "LYRICS_UNAVAILABLE", "key": key]),
            ("ERROR", ["code": "LYRICS_UNAVAILABLE", "text": "stale"]),
            ("ERROR", file), ("STATE_CHANGED", file), ("RESULT", [:]),
            ("RESULT", ["key": String(repeating: "3", count: 64)]), ("ERROR", ["code": true])
        ]
        for (type, data) in invalid {
            XCTAssertEqual(lyricReply(type, data: data, key: key) as? [String: String], ["code": "EXPIRED_ITEM"])
        }
    }

    func testArtworkWaitsForLyricsOrBrowseAndCoalescesStateUpdates() throws {
        var read = DeferredArtwork()
        read.select("a")
        let first = try XCTUnwrap(read.schedule(idle: true))
        read.select("a")
        XCTAssertNil(read.schedule(idle: true))
        XCTAssertNil(read.take(first, idle: false))
        XCTAssertNil(read.schedule(idle: false))
        let next = try XCTUnwrap(read.schedule(idle: true))
        XCTAssertEqual(read.take(next, idle: true), "a")
        read.select("a")
        read.complete()
        XCTAssertNil(read.schedule(idle: true))
    }

    func testLatestArtworkWinsAndStaleTimersCannotCrossReconnectOrCacheHit() throws {
        var read = DeferredArtwork()
        read.select("a")
        let first = try XCTUnwrap(read.schedule(idle: true))
        XCTAssertEqual(read.take(first, idle: true), "a")
        read.select("b")
        XCTAssertNil(read.schedule(idle: true))
        read.complete()
        let old = try XCTUnwrap(read.schedule(idle: true))
        read.select("c")
        let later = try XCTUnwrap(read.schedule(idle: true))
        XCTAssertNil(read.take(old, idle: true))
        read.clear()
        read.select("c")
        let fresh = try XCTUnwrap(read.schedule(idle: true))
        XCTAssertNil(read.take(later, idle: true))
        read.select(nil)
        XCTAssertNil(read.take(fresh, idle: true))
        read.select("d")
        let last = try XCTUnwrap(read.schedule(idle: true))
        XCTAssertEqual(read.take(last, idle: true), "d")
    }

    func testNegotiatedRequestSequenceAndFallback() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("protocol/fixtures/request-sequence.json"))
        let rows = try JSONSerialization.jsonObject(with: data) as! [[String: Any]]
        for row in rows {
            var sequence = RequestSequence()
            sequence.install(row["series"] as? String, position: row["cursor"] as? String)
            XCTAssertNotNil(UUID(uuidString: sequence.next(bootstrap: true)))
            let id = sequence.next(bootstrap: false)
            if row["legacy"] as? Bool == true {
                XCTAssertNotNil(UUID(uuidString: id), row["name"] as! String)
            } else {
                XCTAssertEqual(id, (row["series"] as! String) + "-" + String(row["next"] as! Int))
            }
            sequence.clear()
            XCTAssertNotNil(UUID(uuidString: sequence.next(bootstrap: false)))
        }
    }

    func testReauthorizationCannotRewindARequestSeries() {
        let series = "dx1-" + String(repeating: "a", count: 32)
        var phone = RequestSequence()
        phone.install(series, position: "0")
        for i in 1...10000 {
            if i == 3000 { phone.install(series, position: "0") }
            XCTAssertEqual(phone.next(bootstrap: false), "\(series)-\(i)")
        }
        phone.install(series, position: "12000")
        XCTAssertEqual(phone.next(bootstrap: false), "\(series)-12001")
        let fresh = "dx1-" + String(repeating: "b", count: 32)
        phone.install(fresh, position: "0")
        XCTAssertEqual(phone.next(bootstrap: false), "\(fresh)-1")
    }

    func testSharedDeliveryAndTimeoutDecisions() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("protocol/fixtures/player-action-check.json"))
        for row in try JSONSerialization.jsonObject(with: data) as! [[String: Any]] {
            var check = PlayerActionCheck()
            check.begin("action", operation: row["op"] as! String)
            switch row["event"] as? String {
            case "ack", "accepted": check.delivered("action")
            case "wrong-id": check.delivered("previous")
            case "finished": check.finish("action")
            case "cleared": check.clear()
            default: break
            }
            let result = check.expired("action", approvedLink: row["cancel"] as? Bool != true,
                                       readPending: row["readPending"] as? Bool == true)
            XCTAssertEqual(result.rawValue, row["next"] as! String, row["name"] as! String)
            check.delivered("action")
            XCTAssertEqual(check.expired("action", approvedLink: true, readPending: false), .none)
        }
    }

    func testDelayedReplyOrEarlierStateCannotRearmVolume() {
        var check = PlayerActionCheck()
        check.requireLevel()
        XCTAssertTrue(check.waitingForLevel)
        check.observedState()
        XCTAssertFalse(check.waitingForLevel)
        check.begin("first", operation: "ADJUST_VOLUME")
        check.delivered("first")
        check.observedState()
        XCTAssertTrue(check.waitingForLevel)
        XCTAssertEqual(check.expired("first", approvedLink: true, readPending: false), .read)
        XCTAssertTrue(check.waitingForLevel)
        check.observedState()
        XCTAssertFalse(check.waitingForLevel)
        check.begin("next", operation: "ADJUST_VOLUME")
        check.finish("first")
        check.observedState()
        XCTAssertTrue(check.waitingForLevel)
        check.finish("next")
        XCTAssertTrue(check.waitingForLevel)
        check.observedState()
        XCTAssertFalse(check.waitingForLevel)
        check.begin("lost", operation: "ADJUST_VOLUME")
        check.clear()
        XCTAssertFalse(check.waitingForLevel)
        XCTAssertEqual(check.expired("lost", approvedLink: true, readPending: false), .none)
    }

    func testStateRefreshOnlyRecoversSilentApprovedIdleLinks() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/player-state-check.json"))) as! [[String: Any]]
        var check = PlayerStateCheck()
        for row in cases {
            check.begin("read")
            if row["ack"] as! Bool { check.acknowledge("read") }
            for update in row["updates"] as! [Bool] { check.heardFromPlayer(stateUpdated: update) }
            let result = check.expired("read", approvedLink: row["approved"] as! Bool, otherPending: row["pending"] as! Bool)
            XCTAssertEqual(result.rawValue, row["outcome"] as! String, row["name"] as! String)
            XCTAssertFalse(check.waiting)
            XCTAssertEqual(check.expired("read", approvedLink: true, otherPending: false), .noChange)
        }
    }

    func testOldAckOrTimeoutCannotRetireANewerRefresh() {
        var check = PlayerStateCheck()
        check.begin("old")
        check.acknowledge("old")
        check.clear()
        check.begin("new")
        check.clear("old")
        check.acknowledge("old")
        XCTAssertEqual(check.expired("old", approvedLink: true, otherPending: false), .noChange)
        XCTAssertTrue(check.waiting)
        XCTAssertEqual(check.expired("new", approvedLink: true, otherPending: false), .inconclusive)
    }

    func testRefreshCleanupPreservesAnActiveCheckOnlyUntilItsOwnResult() {
        var check = PlayerStateCheck()
        check.begin("read")
        check.acknowledge("read")
        check.begin("duplicate")
        XCTAssertEqual(check.expired("read", approvedLink: true, otherPending: false), .recover)
        check.begin("matched")
        check.acknowledge("matched")
        check.clear("matched")
        XCTAssertFalse(check.waiting)
        XCTAssertEqual(check.expired("matched", approvedLink: true, otherPending: false), .noChange)
    }

    func testOnlyRequestedSavedPlayerCanRestore() {
        let saved = UUID(), other = UUID()
        for phase in ["idle", "failed"] {
            XCTAssertEqual(PlayerLinkRecovery.resumeTarget(wanted: true, phase: phase, saved: saved.uuidString, candidates: [other, saved]), saved)
            XCTAssertNil(PlayerLinkRecovery.resumeTarget(wanted: false, phase: phase, saved: saved.uuidString, candidates: [saved]))
            XCTAssertNil(PlayerLinkRecovery.resumeTarget(wanted: true, phase: phase, saved: saved.uuidString, candidates: [other]))
            XCTAssertNil(PlayerLinkRecovery.resumeTarget(wanted: true, phase: phase, saved: "DX340", candidates: [saved]))
        }
        for phase in ["busy", "connected", "approval", "choosing", "connecting", "retrying", "searching", "waiting"] {
            XCTAssertNil(PlayerLinkRecovery.resumeTarget(wanted: true, phase: phase, saved: saved.uuidString, candidates: [saved]))
        }
    }

    func testForegroundDoesNotCancelPendingCoreBluetoothConnection() {
        var recovery = PlayerLinkRecovery()
        recovery.begin(saved: true, resume: true)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .findSaved)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .finalAttempt)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .wait)
        for _ in 0..<3 {
            if PlayerLinkRecovery.canResumeOnOpen(wanted: true, phase: "waiting") {
                recovery.begin(saved: true, resume: true)
            }
        }
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .lastDirect)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true, visible: true, unavailable: true), .visibleWait)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true, visible: true, unavailable: true), .stop)
    }

    func testForegroundStartsOnlyAnIdleOrFinishedSavedAttempt() {
        for phase in ["idle", "failed"] {
            XCTAssertTrue(PlayerLinkRecovery.canResumeOnOpen(wanted: true, phase: phase))
            XCTAssertFalse(PlayerLinkRecovery.canResumeOnOpen(wanted: false, phase: phase))
        }
        for phase in ["waiting", "connecting", "searching", "choosing", "busy", "switching", "approval",
                      "connected", "moved", "retrying", "permission", "bluetoothOff", "preparing", ""] {
            XCTAssertFalse(PlayerLinkRecovery.canResumeOnOpen(wanted: true, phase: phase), phase)
        }
    }

    func testSubscriptionLossRespectsSavedAutomaticIntentAndKnownTransportLoss() {
        for saved in [true, false] {
            for automatic in [true, false] {
                var recovery = PlayerLinkRecovery()
                recovery.begin(saved: saved, resume: automatic)
                for phase in ["connecting", "approval", "busy", "switching", "idle", "moved", "failed"] {
                    for current in [true, false] {
                        for dropped in [true, false] {
                            let retry = recovery.canRecoverSubscription(phase: phase, currentTarget: current,
                                                                        transportLost: dropped)
                            XCTAssertEqual(retry, saved && automatic && phase == "connecting" && current && dropped)
                        }
                    }
                }
            }
        }
    }

    func testInterruptedSubscriptionNeverRenewsTheRecoveryBudget() {
        var recovery = PlayerLinkRecovery()
        recovery.authorized()
        for step in [PlayerLinkRecovery.Step.direct, .findSaved, .finalAttempt, .wait, .lastDirect, .stop, .stop] {
            XCTAssertTrue(recovery.canRecoverSubscription(phase: "connecting", currentTarget: true, transportLost: true))
            // Losing a subscription is not an absent peripheral. No additional foreground wait.
            XCTAssertEqual(recovery.afterLoss(samePlayer: true, visible: true), step)
        }
    }

    func testRestoredLinkDiscoversAndSubscribesOnlyOnce() {
        var setup = PlayerLinkSetup()
        let events: [PlayerLinkSetup.Event] = [.connected, .services, .characteristics, .subscribed]
        for event in events { XCTAssertFalse(setup.accept(event)) }
        setup.begin()
        for event in events {
            for other in events where other != event { XCTAssertFalse(setup.accept(other)) }
            XCTAssertTrue(setup.accept(event))
            XCTAssertFalse(setup.accept(event))
        }
        // Even while HELLO is pending no late callback may restart setup.
        for event in events { XCTAssertFalse(setup.accept(event)) }
    }

    func testCancelledSetupDropsEveryLateStageUntilNextLink() {
        let events: [PlayerLinkSetup.Event] = [.connected, .services, .characteristics, .subscribed]
        for count in 0...events.count {
            var setup = PlayerLinkSetup()
            setup.begin()
            for event in events.prefix(count) { XCTAssertTrue(setup.accept(event)) }
            setup.clear()
            for event in events { XCTAssertFalse(setup.accept(event)) }
            setup.begin()
            for event in events { XCTAssertTrue(setup.accept(event)) }
        }
    }

    func testOnlyAnAlreadySubscribedRestorationCanGoStraightToHello() {
        for restored in [true, false] {
            var setup = PlayerLinkSetup()
            setup.begin(restoredConnected: restored)
            for event in [PlayerLinkSetup.Event.connected, .services, .characteristics] {
                XCTAssertFalse(setup.hasRestoredSubscription(notifying: true))
                XCTAssertTrue(setup.accept(event))
            }
            XCTAssertFalse(setup.hasRestoredSubscription(notifying: false))
            XCTAssertEqual(setup.hasRestoredSubscription(notifying: true), restored)
            XCTAssertTrue(setup.accept(.subscribed))
            XCTAssertFalse(setup.hasRestoredSubscription(notifying: true))
            setup.clear()
            setup.begin()
            for event in [PlayerLinkSetup.Event.connected, .services, .characteristics] {
                XCTAssertTrue(setup.accept(event))
            }
            XCTAssertFalse(setup.hasRestoredSubscription(notifying: true))
        }
    }

    func testOnlyAuthorizationRenewsBoundedRecovery() {
        var recovery = PlayerLinkRecovery()
        recovery.begin(saved: false)
        XCTAssertEqual(recovery.timeoutSeconds, 30)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        recovery.begin(saved: true)
        XCTAssertEqual(recovery.timeoutSeconds, 8)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .findSaved)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .finalAttempt)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        recovery.authorized()
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .direct)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .findSaved)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .finalAttempt)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .wait)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .lastDirect)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        recovery.authorized()
        XCTAssertEqual(recovery.afterLoss(samePlayer: false), .stop)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
    }

    func testSavedSearchWithoutCachedPeripheralSpendsTheSingleDiscovery() {
        for visible in [false, true] {
            var cached = PlayerLinkRecovery()
            cached.begin(saved: true, resume: true)
            XCTAssertEqual(cached.afterLoss(samePlayer: true), .findSaved)
            var missing = PlayerLinkRecovery()
            missing.beginSavedSearch()
            XCTAssertTrue(missing.saved)
            XCTAssertEqual(missing.timeoutSeconds, cached.timeoutSeconds)
            for _ in 0..<6 {
                let expected = cached.afterLoss(samePlayer: true, visible: visible, unavailable: true)
                let actual = missing.afterLoss(samePlayer: true, visible: visible, unavailable: true)
                XCTAssertEqual(actual, expected)
                XCTAssertNotEqual(actual, .findSaved)
            }
        }
    }

    func testSavedSearchCannotSurviveLostIdentityOrCancel() {
        var recovery = PlayerLinkRecovery()
        recovery.beginSavedSearch()
        XCTAssertEqual(recovery.afterLoss(samePlayer: false), .stop)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        recovery.beginSavedSearch()
        recovery.begin(saved: false)
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        recovery.beginSavedSearch()
        recovery.authorized()
        XCTAssertEqual(recovery.afterLoss(samePlayer: true), .direct)
    }

    func testResumedPlayerWaitsOnlyOnceAndCancellationWins() {
        let steps: [PlayerLinkRecovery.Step] = [.findSaved, .finalAttempt, .wait, .lastDirect, .stop]
        var recovery = PlayerLinkRecovery()
        for count in 0...steps.count {
            recovery.begin(saved: true, resume: true)
            for step in steps.prefix(count) { XCTAssertEqual(recovery.afterLoss(samePlayer: true), step) }
            recovery.begin(saved: false, resume: true)
            XCTAssertEqual(recovery.afterLoss(samePlayer: true), .stop)
        }
        XCTAssertEqual(PlayerLinkRecovery.waitSeconds, 60)
    }

    func testSavedReturnMatchesForegroundAndBackgroundCases() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("protocol/fixtures/saved-player-return.json"))
        let fixture = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(fixture["waitMs"] as? Int, PlayerLinkRecovery.waitSeconds * 1000)
        XCTAssertEqual(fixture["visibleWaitMs"] as? Int, PlayerLinkRecovery.visibleWaitSeconds * 1000)
        let steps: [String: PlayerLinkRecovery.Step] = [
            "direct": .direct, "find_saved": .findSaved, "final": .finalAttempt, "wait": .wait,
            "last_direct": .lastDirect, "visible_wait": .visibleWait, "stop": .stop
        ]
        for row in fixture["cases"] as! [[String: Any]] {
            var recovery = PlayerLinkRecovery()
            switch row["begin"] as! String {
            case "authorized": recovery.authorized()
            case "resume": recovery.begin(saved: true, resume: true)
            case "manual": recovery.begin(saved: true)
            case "new": recovery.begin(saved: false)
            default: return XCTFail("Unknown fixture setup")
            }
            for (index, name) in (row["expected"] as! [String]).enumerated() {
                let change = (row["changeAt"] as? Int) == index ? row["change"] as? String : nil
                if change == "cancel" { recovery.begin(saved: false) }
                if change == "authorized" { recovery.authorized() }
                let step = recovery.afterLoss(samePlayer: change != "missing",
                    visible: (row["visible"] as! Bool) && change != "hide", unavailable: row["unavailable"] as! Bool)
                XCTAssertEqual(step, try XCTUnwrap(steps[name]), row["name"] as! String)
            }
            XCTAssertEqual(recovery.afterLoss(samePlayer: true, visible: true, unavailable: true), .stop)
        }
    }

    func testSharedAcknowledgedWriteQueueFixtures() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/acknowledged-writes.json"))) as! [[String: Any]]
        for item in cases {
            let q = AcknowledgedWriteQueue<String>(capacity: item["capacity"] as! Int)
            for (index, step) in (item["steps"] as! [[String: Any]]).enumerated() {
                let label = (item["name"] as! String) + " step \(index)"
                switch step["action"] as! String {
                case "enqueue":
                    let frames = (step["frames"] as! [[NSNumber]]).map { Data($0.map { $0.uint8Value }) }
                    var rejected = false
                    do { try q.enqueue(frames, completion: step["tag"] as? String, submission: step["submission"] as? String) }
                    catch WireError.limit { rejected = true }
                    catch { XCTFail("Unexpected queue error: \(error)") }
                    XCTAssertEqual(rejected, step["rejected"] as? Bool ?? false, label)
                case "next":
                    let expected = (step["bytes"] as? [NSNumber]).map { Data($0.map { $0.uint8Value }) }
                    XCTAssertEqual(q.next(), expected, label)
                case "ack": XCTAssertEqual(q.acknowledge(), step["tag"] as? String, label)
                case "submitted": XCTAssertEqual(q.submitted(), step["tag"] as? String, label)
                case "clear": q.clear()
                default: XCTFail("Unknown queue fixture action")
                }
            }
            XCTAssertFalse(q.busy); XCTAssertEqual(q.pendingCount, 0)
        }
    }
    func testFirstSubmissionAndLastAcknowledgementKeepDifferentQueueWaits() throws {
        var clock: Int64 = 0; let journal = RequestJournal(now: { clock }); let q = AcknowledgedWriteQueue<String>()
        journal.begin(id: "a", operation: "GET_STATE", source: "mango"); try q.enqueue([Data([1]), Data([2])], completion: "a", submission: "a")
        _ = q.next(); clock = 1; journal.writeSubmitted(id: q.submitted()!)
        clock = 10; journal.begin(id: "b", operation: "GET_STATE", source: "mango"); try q.enqueue([Data([3])], completion: "b", submission: "b")
        clock = 20; XCTAssertNil(q.acknowledge()); _ = q.next(); XCTAssertNil(q.submitted())
        clock = 40; journal.writeAcknowledged(id: q.acknowledge()!)
        _ = q.next(); clock = 41; journal.writeSubmitted(id: q.submitted()!)
        clock = 70; journal.writeAcknowledged(id: q.acknowledge()!)
        let rows = journal.report()["requests"] as! [[String: Any]]
        XCTAssertEqual(rows[0]["firstWriteSubmittedAfterMs"] as? Int64, 1); XCTAssertEqual(rows[0]["writeAcknowledgedAfterMs"] as? Int64, 40)
        XCTAssertEqual(rows[1]["firstWriteSubmittedAfterMs"] as? Int64, 31); XCTAssertEqual(rows[1]["writeAcknowledgedAfterMs"] as? Int64, 60)
        XCTAssertTrue(rows.allSatisfy { $0["result"] as? String == "pending" && $0["terminalApplied"] as? Bool == false })
    }
    func testQueuedWriteReceiptsIncludeWaitingWithoutImplyingPlayback() throws {
        var clock: Int64 = 0; let journal = RequestJournal(now: { clock }); let q = AcknowledgedWriteQueue<String>()
        journal.begin(id: "a", operation: "NEXT", source: "mango"); try q.enqueue([Data([1]), Data([2])], completion: "a")
        clock = 10; journal.begin(id: "b", operation: "GET_STATE", source: "mango"); try q.enqueue([Data([3])], completion: "b")
        let before = journal.report()
        _ = q.next(); clock = 20; XCTAssertNil(q.acknowledge())
        _ = q.next(); clock = 40; journal.writeAcknowledged(id: q.acknowledge()!)
        _ = q.next(); clock = 70; journal.writeAcknowledged(id: q.acknowledge()!)
        let rows = journal.report()["requests"] as! [[String: Any]]
        XCTAssertEqual(rows[0]["writeAcknowledgedAfterMs"] as? Int64, 40); XCTAssertEqual(rows[1]["writeAcknowledgedAfterMs"] as? Int64, 60)
        XCTAssertTrue(rows.allSatisfy { $0["result"] as? String == "pending" && $0["accepted"] as? Bool == false && $0["terminalApplied"] as? Bool == false })
        XCTAssertTrue((before["requests"] as! [[String: Any]]).allSatisfy { $0["writeAcknowledgedAfterMs"] is NSNull })
    }
    func testSharedRequestJournalFixtures() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/request-journal.json"))) as! [[String: Any]]
        for item in cases {
            var clock: Int64 = 0
            let journal = RequestJournal(capacity: item["capacity"] as! Int, now: { clock })
            for step in item["steps"] as! [[String: Any]] {
                clock = (step["at"] as! NSNumber).int64Value
                switch step["action"] as! String {
                case "begin": journal.begin(id: step["id"] as! String, operation: step["operation"] as! String, source: step["source"] as! String)
                case "reply": journal.reply(id: step["id"] as! String, type: step["type"] as! String, outcome: step["outcome"] as? String ?? "", error: step["error"] as? String ?? "")
                case "apply": journal.markTerminalApplied(id: step["id"] as! String)
                case "writeAck": journal.writeAcknowledged(id: step["id"] as! String)
                case "writeSubmitted": journal.writeSubmitted(id: step["id"] as! String)
                case "finish": journal.finish(id: step["id"] as! String, reason: step["reason"] as! String)
                case "abandon": journal.abandon(reason: step["reason"] as! String)
                case "phase": journal.phase(step["phase"] as! String)
                case "playback": journal.playback(source: step["source"] as! String, state: step["state"] as? Int,
                                                  restart: step["restart"] as! Bool, output: step["output"] as? String)
                default: XCTFail("Unknown fixture action")
                }
            }
            XCTAssertTrue(NSDictionary(dictionary: journal.report()).isEqual(to: item["expected"] as! [AnyHashable: Any]), item["name"] as! String)
        }
    }
    func testPlaybackReportRequiresTypedValuesFromLivePlayerState() throws {
        let journal = RequestJournal(now: { 100 })
        let valid = String(repeating: "c", count: 32)
        let sample: [String: Any] = ["source": "com.ibasso.music", "playbackState": 1,
            "outputRevision": valid, "capabilities": ["restartCurrent": true]]
        func observe(_ raw: [String: Any]) throws {
            let bytes = try JSONSerialization.data(withJSONObject: raw)
            let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            journal.playback(liveState: decoded)
        }
        try observe(sample)
        try observe(sample.merging(["title": "No metadata in a report"]) { _, new in new })
        for invalid in [true, "1", 1.75] as [Any] {
            var row = sample
            row["playbackState"] = invalid
            row["capabilities"] = ["restartCurrent": 1]
            try observe(row)
        }
        journal.abandon()
        var rebound = sample
        rebound["outputRevision"] = String(repeating: "d", count: 32)
        try observe(rebound)
        let events = try XCTUnwrap(journal.report()["playback"] as? [[String: Any]])
        XCTAssertEqual(events.compactMap { $0["state"] as? String }, ["stopped", "unknown", "stopped"])
        XCTAssertEqual(events.compactMap { $0["restart"] as? Bool }, [true, false, true])
        XCTAssertEqual(events.compactMap { $0["output"] as? String }, ["baseline", "same", "baseline"])
    }

    func testPlaybackHistoryOmitsIdentifiersAndBoundsTransitions() throws {
        let journal = RequestJournal(now: { 100 })
        let token = String(repeating: "a", count: 32)
        journal.playback(source: "private-app-name", state: nil, restart: false, output: token)
        let first = journal.report()
        for i in 0..<1000 {
            journal.playback(source: "com.ibasso.music", state: i % 2 == 0 ? 1 : 3, restart: false, output: token)
        }
        let result = journal.report()
        XCTAssertEqual((result["playback"] as? [[String: Any]])?.count, 256)
        XCTAssertEqual(result["evictedPlayback"] as? Int64, 745)
        XCTAssertEqual((first["playback"] as? [[String: Any]])?.count, 1)
        let text = String(decoding: try JSONSerialization.data(withJSONObject: first), as: UTF8.self)
        XCTAssertFalse(text.contains("private-app-name"))
        XCTAssertFalse(text.contains(token))
    }
    func testRequestJournalStaysBoundedAndSnapshotsDoNotMutate() throws {
        var clock: Int64 = 100; let journal = RequestJournal(capacity: 128, now: { clock })
        journal.begin(id: "first", operation: "NEXT", source: "mango")
        let before = journal.report()
        for i in 0..<10000 { clock += 1; journal.begin(id: "read-\(i)", operation: "GET_STATE", source: "mango"); journal.reply(id: "read-\(i)", type: "RESULT") }
        let report = journal.report()
        XCTAssertEqual((report["requests"] as! [[String: Any]]).count, 128)
        XCTAssertEqual(report["evictedRequests"] as! Int64, 9873)
        XCTAssertNil(journal.reply(id: "first", type: "RESULT"))
        XCTAssertEqual((before["requests"] as! [[String: Any]])[0]["result"] as? String, "pending")
    }
    func testChangedHostsCannotHideBehindReplyStatusAndLateUnknownRepliesAreIgnored() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/host-reply-gate.json"))) as! [[String: Any]]
        for item in cases {
            let result = HostReplyGate.classify(type: item["type"] as! String, operation: item["operation"] as? String,
                expectedHost: item["expected"] as! String, replyHost: item["reply"] as! String, authorized: item["authorized"] as! Bool)
            XCTAssertEqual(result.rawValue, item["result"] as! String, item["name"] as! String)
        }
    }
    func testDiscoveryNeverSubstitutesAnotherPlayerForTheRememberedIdentity() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/player-discovery.json"))) as! [[String: Any]]
        for item in cases {
            let result = PlayerDiscovery.finish(found: item["found"] as! [String], remembered: item["remembered"] as? String)
            XCTAssertEqual(result.target, item["target"] as? String, item["name"] as! String)
            XCTAssertEqual(result.choose, item["choose"] as! Bool, item["name"] as! String)
        }
    }
    func testApprovalObservationStopsAtAuthorizationDeadlineCancelAndNewAttempt() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let steps = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/approval-retry.json"))) as! [[String: Any]]
        var retry = ApprovalRetry(), tickets: [String: UInt64] = [:]
        for (index, step) in steps.enumerated() {
            switch step["action"] as! String {
            case "begin": tickets[step["ticket"] as! String] = retry.begin()
            case "clear": retry.clear()
            case "check": XCTAssertEqual(retry.mayCheck(ticket: tickets[step["ticket"] as! String]!, setupActive: step["setup"] as! Bool, authorized: step["authorized"] as! Bool, requestPending: step["pending"] as! Bool), step["allowed"] as! Bool, "step\(index)")
            default: XCTFail("Unknown fixture action")
            }
        }
        let current = retry.begin(); XCTAssertEqual(current, retry.begin())
        retry.clear(); XCTAssertFalse(retry.current(current))
    }
    func testOnlyMatchingSourceAssistedSelectionsConsumeThePage() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/assisted-selection-eligibility.json"))) as! [[String: Any]]
        for item in cases {
            XCTAssertEqual(AssistedPageUse.tracks(source: item["source"] as! String, item: item["item"] as! String, assisted: item["assisted"] as! Bool,
                requestedRevision: item["requestedRevision"] as! String, pageRevision: item["pageRevision"] as! String), item["tracks"] as! Bool, item["name"] as! String)
        }
    }
    func testRenewalsUseOnlyFreshControlsForTheMatchingFolder() throws {
        func frame(_ o: [String: Any]) -> MangoRenewal.Frame {
            MangoRenewal.Frame(revision: o["revision"] as! String, parent: o["parent"] as! String,
                               back: o["back"] as! String, ids: o["ids"] as! [String], previousId: o["previousId"] as? String)
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let file = root.appendingPathComponent("protocol/fixtures/mango-renewal.json")
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [[String: Any]]
        for item in cases {
            let source = item["source"] as! String, previous = item["previous"] as! String
            let old = frame(item["old"] as! [String: Any]), fresh = frame(item["fresh"] as! [String: Any])
            let valid = item["valid"] as! Bool
            XCTAssertEqual(MangoRenewal.valid(source: source, previous: previous, old: old, fresh: fresh), valid, item["name"] as! String)
            var library: [String: Any] = ["revision": old.revision, "parent": old.parent, "backId": old.back,
                "items": old.ids.map { ["title": "Song", "id": $0] }, "scopeSource": source, "scopeEpoch": "e", "uiAssisted": true]
            var renewal: [String: Any] = ["previousRevision": previous, "revision": fresh.revision, "parent": fresh.parent,
                "backId": fresh.back, "itemIds": fresh.ids]
            library["previousId"] = old.previousId
            renewal["previousId"] = fresh.previousId
            let updated = MangoRenewal.updated(library: library, renewal: renewal, source: source, epoch: "e")
            XCTAssertEqual(updated != nil, valid)
            XCTAssertNil(MangoRenewal.updated(library: library, renewal: renewal, source: source, epoch: "replaced"))
            if let updated {
                XCTAssertEqual(updated["viewRevision"] as? String, old.revision)
                XCTAssertEqual(updated["previousId"] as? String, fresh.previousId)
                XCTAssertEqual(updated["viewParent"] as? String, old.parent)
                XCTAssertEqual(updated["revision"] as? String, fresh.revision)
                XCTAssertEqual((updated["items"] as? [[String: String]])?.compactMap { $0["id"] }, fresh.ids)
                XCTAssertNil(MangoRenewal.updated(library: updated, renewal: renewal, source: source, epoch: "e"))
            }
        }
    }

    func testEmptyPlaylistCanOnlyRouteToANewRead() {
        let source = "com.apple.android.music", token = "ffba24ec-5abe-49be-a345-e5bde57f9982"
        let base: [String: Any] = ["scopeSource": source, "scopeEpoch": "e", "uiAssisted": true,
            "applePlaylistReturn": true, "appleLayout": "tracks", "page": 0, "revision": "old",
            "playlistPlayId": "ui:apple:play", "playlistShuffleId": "ui:apple:shuffle",
            "items": [["id": "ui:apple:1"], ["id": "ui:apple:2"]]]
        let reply: [String: Any] = ["previousRevision": "old", "playlistCheckRevision": token]
        func accept(_ frame: [String: Any], _ data: [String: Any]) -> [String: Any]? {
            MangoRenewal.updated(library: frame, renewal: data, source: source, epoch: "e")
        }
        guard let hint = accept(base, reply) else { return XCTFail("Missing read-only hint") }
        XCTAssertEqual(hint["revision"] as? String, "old")
        XCTAssertEqual(hint["playlistCheckRevision"] as? String, token)
        XCTAssertNil(accept(hint, reply))
        for (key, value) in ["scopeSource": "com.ibasso.music", "scopeEpoch": "other",
            "applePlaylistReturn": 1, "page": true, "invalidated": true, "playlistShuffleId": NSNull(),
            "appleSection": "Albums", "albumTracks": true] as [String: Any] {
            var invalid = base
            invalid[key] = value
            XCTAssertNil(accept(invalid, reply))
        }
        for (key, value) in ["revision": "new", "itemIds": [], "previousRevision": "unrelated",
            "playlistCheckRevision": "ui:current"] as [String: Any] {
            var invalid = reply
            invalid[key] = value
            XCTAssertNil(accept(base, invalid))
        }
    }

    func testApplePlaylistRenewalRequiresTwoNewDistinctHeaderActions() {
        let source = "com.apple.android.music"
        let library: [String: Any] = ["revision": "v1", "parent": "ui:current", "backId": "ui:apple:1:back",
            "items": [["id": "ui:apple:1:0"], ["id": "ui:apple:1:1"]], "appleLayout": "tracks",
            "scopeSource": source, "scopeEpoch": "e", "uiAssisted": true,
            "playlistPlayId": "ui:apple:1:play", "playlistShuffleId": "ui:apple:1:shuffle"]
        let fresh: [String: Any] = ["previousRevision": "v1", "revision": "v2", "parent": "ui:current",
            "backId": "ui:apple:2:back", "itemIds": ["ui:apple:2:0", "ui:apple:2:1"],
            "playlistPlayId": "ui:apple:2:play", "playlistShuffleId": "ui:apple:2:shuffle"]
        func update(_ data: [String: Any]) -> [String: Any]? {
            MangoRenewal.updated(library: library, renewal: data, source: source, epoch: "e")
        }
        let result = update(fresh)
        XCTAssertEqual(result?["playlistPlayId"] as? String, "ui:apple:2:play")
        XCTAssertEqual(result?["playlistShuffleId"] as? String, "ui:apple:2:shuffle")
        XCTAssertNil(update(fresh.filter { $0.key != "playlistPlayId" }))
        let invalid: [Any] = [NSNull(), 4, "ui:apple:1:shuffle", "ui:apple:2:0", "ui:apple:2:shuffle",
                              "ui:apple:1:back", "mango-ui:2:play"]
        for value in invalid {
            var changed = fresh
            changed["playlistPlayId"] = value
            XCTAssertNil(update(changed))
        }
    }

    func testSharedSelectionCompletionRetiresOnlyItsCurrentAssistedPage() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/assisted-page-use.json"))) as! [[String: Any]]
        for item in cases {
            var use = AssistedPageUse()
            for (index, step) in (item["steps"] as! [[String: Any]]).enumerated() {
                switch step["action"] as! String {
                case "begin": use.begin(id: step["id"] as! String, source: step["source"] as! String, epoch: step["epoch"] as! String, revision: step["revision"] as! String, assisted: step["assisted"] as! Bool)
                case "clear": use.clear()
                case "abandon": XCTAssertEqual(use.abandon(source: step["source"] as! String, epoch: step["epoch"] as! String, revision: step["revision"] as! String), step["retire"] as! Bool, item["name"] as! String)
                case "finish": XCTAssertEqual(use.finish(id: step["id"] as! String, source: step["source"] as! String, epoch: step["epoch"] as! String, revision: step["revision"] as! String), step["retire"] as! Bool, "\(item["name"]!):\(index)")
                default: XCTFail("Unknown fixture action")
                }
            }
        }
    }
    func testSharedConnectionSetupDeadlineRetiresOnlyCurrentUnfinishedAttempt() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/connection-setup-deadline.json"))) as! [String: Any]
        XCTAssertEqual(ConnectionSetupDeadline.timeoutMs, (fixture["timeoutMs"] as! NSNumber).int64Value)
        XCTAssertEqual(ConnectionSetupDeadline.message, fixture["message"] as! String)
        for item in fixture["cases"] as! [[String: Any]] {
            var deadline = ConnectionSetupDeadline(), tickets: [String: UInt64] = [:]
            for (index, step) in (item["steps"] as! [[String: Any]]).enumerated() {
                switch step["action"] as! String {
                case "begin": tickets[step["ticket"] as! String] = deadline.begin(at: (step["at"] as! NSNumber).int64Value)
                case "clear": deadline.clear()
                case "check":
                    let ticket = (step["ticket"] as? String).map { tickets[$0]! }
                    XCTAssertEqual(deadline.expired(at: (step["at"] as! NSNumber).int64Value, ticket: ticket), step["expired"] as! Bool, "\(item["name"]!):\(index)")
                default: XCTFail("Unknown fixture action")
                }
            }
        }
    }
    func testApprovalAndControlOfferEndWithDifferentActions() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/connection-setup-deadline.json"))) as! [String: Any]
        let messages = try XCTUnwrap(fixture["interrupted"] as? [String: String])
        for phase in ["approval", "busy", "switching"] {
            XCTAssertEqual(ConnectionSetupDeadline.interrupted(phase: phase), try XCTUnwrap(messages[phase]))
        }
        for phase in ["connected", "preparing", "connecting", "idle", "failed"] {
            XCTAssertNil(ConnectionSetupDeadline.interrupted(phase: phase))
        }
    }

    func testConnectionSetupDeadlineAvoidsOverflowAndClearsAfterApproval() {
        var deadline = ConnectionSetupDeadline()
        let ticket = deadline.begin(at: Int64.max - ConnectionSetupDeadline.timeoutMs)
        XCTAssertFalse(deadline.expired(at: Int64.max - 1, ticket: ticket))
        XCTAssertTrue(deadline.expired(at: Int64.max, ticket: ticket))
        deadline.clear(); XCTAssertFalse(deadline.expired(at: Int64.max, ticket: ticket)); XCTAssertFalse(deadline.active)
    }
    func testOnlyTheExactAssistedApplePageExpiresWhenCovered() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("protocol/fixtures/apple-covered-page.json")
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [[String: Any]]
        for (index, item) in cases.enumerated() {
            let expire = BrowseContextTransition.covered(source: item["source"] as? String, epoch: item["epoch"] as? String,
                pageSource: item["pageSource"] as? String, pageEpoch: item["pageEpoch"] as? String,
                revision: item["revision"] as? String, covered: item["covered"] as? String, assisted: item["assisted"] as! Bool)
            XCTAssertEqual(expire, item["expire"] as! Bool, "case \(index)")
        }
    }

    func testSharedBrowseContextTransitionsKeepNativePagesAndAuthorizationStatus() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/browse-invalidation.json"))) as! [[String: Any]]
        func context(_ value: Any) -> BrowseContext {
            let fields = value as! [String: Any]
            return BrowseContext(source: fields["source"] as! String, epoch: fields["epoch"] as! String,
                                 mode: fields["mode"] as! String, assistedReady: fields["assistedReady"] as! Bool)
        }
        for item in cases {
            let result = BrowseContextTransition.evaluate(context(item["old"]!), context(item["new"]!),
                hasLibrary: item["hasLibrary"] as! Bool, hasQueue: item["hasQueue"] as! Bool,
                assistedLibrary: item["assistedLibrary"] as! Bool, notify: item["notify"] as! Bool)
            XCTAssertEqual(result.reset.rawValue, item["reset"] as! String, item["name"] as! String)
            XCTAssertEqual(result.message, item["message"] as? String, item["name"] as! String)
        }
    }
    func testReplyBudgetsMatchSharedContractAndRetainObservedAssistedSelection() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/reply-budgets.json"))) as! [[String: Any]]
        for item in cases {
            let gridReturn = item["gridReturn"] as? Bool == true && ReplyBudget.supportsGridReturn(
                section: item["section"] as? String, page: item["page"] as? Int ?? 0, root: item["parent"] == nil)
            let budget = ReplyBudget.milliseconds(item["operation"] as! String, item: item["item"] as? String,
                                                  gridReturn: gridReturn, musicFile: item["musicFile"] as? Bool == true)
            XCTAssertEqual(budget, (item["milliseconds"] as! NSNumber).int64Value)
            if let observed = item["observedPreparationMs"] as? NSNumber {
                XCTAssertGreaterThan(observed.int64Value, 12000)
                XCTAssertGreaterThan(budget, observed.int64Value)
                XCTAssertGreaterThan(budget, 20000 + 3500)
            }
        }
    }
    func testHandoffRejectsStaleOrIncompleteGrant() {
        var proposal = ControlProposal()
        func check(_ op: String, _ type: String, granted: Bool = false, error: String = "", rev: String = "") -> ControlProposal.Reply {
            proposal.reply(operation: op, type: type, granted: granted, code: error,
                           replyHost: "host", expectedHost: "host", value: rev)
        }
        XCTAssertEqual(check("AUTHORIZE", "ERROR", error: "CONTROLLER_BUSY", rev: "rev"), .offer)
        XCTAssertEqual(proposal.consume(), "rev")
        XCTAssertEqual(check("REQUEST_CONTROL", "ACCEPTED", granted: true), .pending)
        for code in ["STALE_CONTROL", "CONTROL_REQUEST_USED", "LOCAL_APPROVAL_REQUIRED", "CONTROLLER_BUSY"] {
            XCTAssertEqual(check("REQUEST_CONTROL", "ERROR", granted: true, error: code, rev: "rev"), .failed)
            XCTAssertNil(proposal.consume())
        }
        XCTAssertEqual(check("AUTHORIZE", "ERROR", error: "LOCAL_APPROVAL_REQUIRED"), .approval)
        XCTAssertEqual(check("AUTHORIZE", "ERROR", error: "CONTROLLER_BUSY"), .failed)
        for op in ["REQUEST_CONTROL", "AUTHORIZE"] {
            XCTAssertEqual(check(op, "RESULT"), .failed)
            XCTAssertEqual(proposal.reply(operation: op, type: "RESULT", granted: true, code: "",
                                          replyHost: "old", expectedHost: "host", value: ""), .failed)
            XCTAssertEqual(check(op, "RESULT", granted: true), .granted)
        }
        XCTAssertNil(proposal.consume())
    }
    func testControlProposalNeedsCurrentHostAndExplicitSingleConsumption() {
        var proposal = ControlProposal()
        proposal.observeBusy(replyHost: "other-host", expectedHost: "host-A", value: "revision-1")
        XCTAssertFalse(proposal.available)
        proposal.observeBusy(replyHost: "host-A", expectedHost: "host-A", value: "revision-1")
        XCTAssertEqual(proposal.consume(), "revision-1"); XCTAssertNil(proposal.consume())
        proposal.observeBusy(replyHost: "host-A", expectedHost: "host-A", value: "revision-2")
        proposal.clear(); XCTAssertNil(proposal.consume())
    }
    func testControlProposalRejectsMissingHostAndMalformedRevision() {
        var proposal = ControlProposal()
        for revision in ["", "unsafe:value", String(repeating: "a", count: 65), "字"] {
            proposal.observeBusy(replyHost: "host-A", expectedHost: "host-A", value: revision)
            XCTAssertFalse(proposal.available)
        }
        proposal.observeBusy(replyHost: "", expectedHost: "", value: "revision-1")
        XCTAssertFalse(proposal.available)
    }
    func testFullLimitAndAttBoundaries() throws {
        for capacity in [20, 61, 244, 512] {
            for size in [1, 12, 13, 500, 65536] {
                let bytes = Data((0..<size).map { UInt8($0 % 251) })
                let frames = try Wire.frames(bytes, capacity: capacity, id: 65535), assembler = Reassembler()
                for frame in frames.dropLast() { XCTAssertNil(try assembler.accept(frame)) }
                XCTAssertEqual(try assembler.accept(frames.last!), bytes)
            }
        }
    }
    func testExpiredFragmentsAndDisconnect() throws {
        var time: TimeInterval = 0
        let a = Reassembler(now: { time }), frames = try Wire.frames(Data(repeating: 3, count: 30), capacity: 20, id: 7)
        _ = try a.accept(frames[0]); time = 11
        XCTAssertThrowsError(try a.accept(frames[1]))
        _ = try a.accept(frames[0]); a.clear(); XCTAssertThrowsError(try a.accept(frames[1]))
    }
    func testLargeReplyMayProgressForMoreThanTenSeconds() throws {
        var time: TimeInterval = 0
        let a = Reassembler(now: { time }), bytes = Data((0..<(44 * 1024)).map { UInt8($0 % 251) })
        let frames = try Wire.frames(bytes, capacity: 512, id: 9)
        for (index, frame) in frames.enumerated() {
            time = Double(index) * 0.5
            if index == frames.count - 1 { XCTAssertEqual(try a.accept(frame), bytes) }
            else { XCTAssertNil(try a.accept(frame)) }
        }
        XCTAssertGreaterThan(time, 10); XCTAssertLessThan(time, 60)
    }
    func testPageAndControlCompleteBeforeAnInterleavedCover() throws {
        // Same 20-byte values and slow confirmations as the Android sender test.
        var time: TimeInterval = 0
        let assembler = Reassembler(now: { time })
        let cover = Data((12..<156).map { UInt8($0) })
        let page = Data((0..<240).map { UInt8($0) })
        let control = Data("pause confirmation".utf8)
        let images = try Wire.frames(cover, capacity: 20, id: 1)
        let pages = try Wire.frames(page, capacity: 20, id: 2)
        let controls = try Wire.frames(control, capacity: 20, id: 3)
        var stream = [images[0], pages[0]] + controls
        for i in 1..<pages.count {
            stream.append(pages[i])
            if (i + 1).isMultiple(of: 4) { stream.append(images[(i + 1) / 4]) }
        }
        stream.append(contentsOf: images.dropFirst(1 + pages.count / 4))
        var replies = [Data]()
        for frame in stream {
            if let value = try assembler.accept(frame) { replies.append(value) }
            time += 0.7
        }
        XCTAssertEqual(replies, [control, page, cover])
    }
    func testOtherMessagesCannotExtendIdlePartial() throws {
        var time: TimeInterval = 0
        let a = Reassembler(now: { time }), frames = try Wire.frames(Data(repeating: 1, count: 40), capacity: 20, id: 8)
        _ = try a.accept(frames[0]); time = 9.999
        XCTAssertEqual(try a.accept(try Wire.frames(Data([1]), capacity: 20, id: 9)[0]), Data([1]))
        time = 10; XCTAssertThrowsError(try a.accept(frames[1]))
    }
    func testTotalLifetimeAndClockRollbackFailDespiteProgress() throws {
        var time: TimeInterval = 0
        let a = Reassembler(now: { time }), frames = try Wire.frames(Data(repeating: 1, count: 120), capacity: 20, id: 7)
        for index in 0...6 { time = Double(index) * 9; XCTAssertNil(try a.accept(frames[index])) }
        time = 60; XCTAssertThrowsError(try a.accept(frames[7]))
        _ = try a.accept(frames[0]); time = 59.999; XCTAssertThrowsError(try a.accept(frames[1]))
    }
    func testSharedFixtures() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixtures = try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("protocol/fixtures/framing.json"))) as! [[String: Any]]
        for fixture in fixtures {
            let bytes = Data((fixture["text"] as! String).utf8)
            let expected = fixture["hex"] as! [String]
            let frames = try Wire.frames(bytes, capacity: fixture["capacity"] as! Int, id: UInt16(fixture["id"] as! Int))
            XCTAssertEqual(frames.map { $0.map { String(format: "%02x", $0) }.joined() }, expected)
        }
    }
}
