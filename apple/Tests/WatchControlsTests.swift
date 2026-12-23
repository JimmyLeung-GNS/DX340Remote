import XCTest
@testable import DXProtocol

final class WatchControlsTests: XCTestCase {
    typealias JSON = [String: Any]
    let output = String(repeating: "a", count: 32)
    let revision = String(repeating: "b", count: 32)
    var device: JSON {
        ["current": 35, "minimum": 0, "maximum": 100, "verified": false,
         "levelToken": "observed-output", "outputLabel": "Wired headphones"]
    }
    var caps: JSON {
        ["canPlay": true, "canPause": true, "canNext": true, "canPrevious": true,
         "canReadQueue": true, "canPlayNativeItem": true, "canAdjustVolume": true]
    }
    var paused: JSON {
        ["source": "com.apple.android.music", "sourceEpoch": "epoch-1", "title": "Example",
         "artist": "Artist", "playing": false, "playbackState": 2, "outputRevision": output,
         "volume": device, "capabilities": caps]
    }
    func fresh(_ data: JSON, sample: String = "receipt-1") -> WatchControls {
        WatchControls(state: data, sample: sample, authorized: true, active: true)
    }
    func request(_ view: WatchControls, _ action: WatchControls.Action) -> WatchControls.Command? {
        view.command(action, issuedFor: view.sample)
    }
    func testLiveReceiptRequiredForEveryGesture() {
        let blocked = [
            WatchControls(state: paused, sample: "cached", authorized: false, active: true),
            WatchControls(state: paused, sample: "hidden", authorized: true, active: false),
            WatchControls(state: paused, sample: "pending", authorized: true, active: true, pending: true),
            WatchControls(state: paused, sample: "reading", authorized: true, active: true, reading: true),
            fresh(paused, sample: "")
        ]
        for action in [WatchControls.Action.play, .pause, .next, .previous, .quieter, .louder, .level(80, confirmed: true)] {
            for screen in blocked { XCTAssertNil(request(screen, action)) }
            XCTAssertNil(fresh(paused, sample: "new-link").command(action, issuedFor: "old-link"))
        }
    }

    func testNewObservationRetiresAConfirmationEvenOnSameSong() {
        let original = fresh(paused)
        var new = paused
        new["outputRevision"] = revision
        let after = fresh(new, sample: "changed")
        XCTAssertNil(after.command(.level(60, confirmed: true), issuedFor: original.sample))
        XCTAssertNil(after.command(.next, issuedFor: original.sample))
        XCTAssertEqual(request(after, .next)?.args["outputRevision"] as? String, revision)
    }

    func testExplicitPlaybackStateAndOutput() throws {
        let view = fresh(paused)
        XCTAssertEqual(view.source, "Apple Music")
        let req = try XCTUnwrap(request(view, .play))
        XCTAssertEqual(req.type, "SET_PLAYING")
        XCTAssertEqual(req.args["playing"] as? Bool, true)
        XCTAssertEqual(req.args["outputRevision"] as? String, output)
        XCTAssertFalse(view.allows(.pause))
        XCTAssertEqual(request(view, .previous)?.type, "PREVIOUS")
        XCTAssertEqual(request(view, .next)?.type, "NEXT")
        var playing = paused
        playing["playing"] = true
        playing["playbackState"] = 3
        playing.removeValue(forKey: "outputRevision")
        let updated = fresh(playing)
        XCTAssertFalse(updated.allows(.play))
        XCTAssertFalse(updated.allows(.next))
        XCTAssertFalse(updated.allows(.louder))
        let pause = try XCTUnwrap(request(updated, .pause))
        XCTAssertEqual(pause.args["playing"] as? Bool, false)
        XCTAssertNil(pause.args["outputRevision"])
    }

    func testOnlyAdvertisedActionsOnKnownSources() {
        var state = paused
        state["capabilities"] = ["canNext": true, "canPlay": 1, "canPrevious": false]
        XCTAssertFalse(fresh(state).allows(.play))
        XCTAssertFalse(fresh(state).allows(.previous))
        XCTAssertTrue(fresh(state).allows(.next))
        state["source"] = "unknown"
        XCTAssertFalse(fresh(state).allows(.next))
        state = paused
        state["sourceEpoch"] = ""
        XCTAssertFalse(fresh(state).allows(.louder))
        state = paused
        state["playing"] = 0
        XCTAssertFalse(fresh(state).allows(.play))
    }

    func testPausedMangoUsesOnlyAnExactAdjacentOffer() throws {
        var state = paused
        state["source"] = "com.ibasso.music"
        state["mangoAdjacent"] = ["revision": revision, "next": true, "previous": false] as JSON
        let player = fresh(state)
        let cmd = try XCTUnwrap(request(player, .next))
        XCTAssertEqual(player.source, "Mango Player")
        XCTAssertEqual(cmd.type, "PLAY_ADJACENT")
        XCTAssertEqual(cmd.args as? [String: String], ["direction": "next", "revision": revision, "outputRevision": output])
        XCTAssertFalse(player.allows(.previous))
        state["mangoAdjacent"] = NSNull()
        XCTAssertFalse(fresh(state).allows(.next))
        state["mangoAdjacent"] = ["revision": "stale", "next": true, "previous": true] as JSON
        XCTAssertFalse(fresh(state).allows(.next))
        state["mangoAdjacent"] = ["revision": revision, "next": true] as JSON
        XCTAssertFalse(fresh(state).allows(.next))
        state.removeValue(forKey: "mangoAdjacent")
        XCTAssertEqual(request(fresh(state), .next)?.type, "NEXT")
    }

    func testObservedPlayerScaleStepsAndConfirmation() throws {
        let view = fresh(paused)
        XCTAssertEqual(view.volume?.range, 0...100)
        XCTAssertEqual(view.volume?.current, 35)
        XCTAssertEqual(view.volume?.output, "Wired headphones")
        let up = try XCTUnwrap(request(view, .louder))
        XCTAssertEqual(up.type, "ADJUST_VOLUME")
        XCTAssertEqual(up.args["targetVolume"] as? Int, 36)
        XCTAssertEqual(up.args["expectedVolume"] as? Int, 35)
        XCTAssertEqual(up.args["levelToken"] as? String, "observed-output")
        XCTAssertEqual(up.args["outputRevision"] as? String, output)
        XCTAssertNil(up.args["delta"])
        XCTAssertEqual(request(view, .quieter)?.args["targetVolume"] as? Int, 34)
        XCTAssertTrue(view.allows(.level(40, confirmed: false)))
        XCTAssertFalse(view.allows(.level(41, confirmed: false)))
        XCTAssertEqual(request(view, .level(41, confirmed: true))?.args["confirmIncrease"] as? Bool, true)
        XCTAssertNil(request(view, .level(10, confirmed: true))?.args["confirmIncrease"])
        for value in [-1, 35, 101, Int.max, Int.min] { XCTAssertFalse(view.allows(.level(value, confirmed: true))) }
    }

    func testOldLimitsNeverTurnIntoUnrestrictedVolume() throws {
        var playing = paused
        var volume = device
        volume["verified"] = true
        volume["verifiedMinimum"] = 34
        volume["verifiedMaximum"] = 38
        volume["profileId"] = "approved"
        playing["volume"] = volume
        XCTAssertFalse(fresh(playing).allows(.quieter))
        playing["playing"] = true
        playing["playbackState"] = 3
        let screen = fresh(playing)
        XCTAssertEqual(screen.volume?.canChooseLevel, false)
        XCTAssertFalse(screen.allows(.level(36, confirmed: true)))
        let down = try XCTUnwrap(request(screen, .quieter))
        XCTAssertEqual(down.args["delta"] as? Int, -1)
        XCTAssertEqual(down.args["profileId"] as? String, "approved")
        XCTAssertNil(down.args["targetVolume"])
        volume["profileId"] = ""
        playing["volume"] = volume
        XCTAssertNil(fresh(playing).volume)
    }

    func testLevelGuardsIncludeMalformedAndBoundaryValues() {
        let blocked = WatchControls(state: paused, sample: "fresh", authorized: true, active: true, checkingLevel: true)
        XCTAssertFalse(blocked.allows(.louder))
        XCTAssertTrue(blocked.allows(.play))
        for pair: (String, Any) in [("current", true), ("current", -1), ("current", 1.5),
                                   ("maximum", 30), ("minimum", -1), ("levelToken", " "),
                                   ("verified", 0), ("levelToken", String(repeating: "x", count: 65))] {
            var state = paused
            var volume = device
            volume[pair.0] = pair.1
            state["volume"] = volume
            XCTAssertNil(fresh(state).volume)
        }
        for edge in [0, 100] {
            var state = paused
            var volume = device
            volume["current"] = edge
            state["volume"] = volume
            XCTAssertEqual(fresh(state).allows(.louder), edge == 0)
            XCTAssertEqual(fresh(state).allows(.quieter), edge == 100)
        }
    }

    func testDecodedStateAndLowCapacityVolumeRequestRoundTrip() throws {
        // Same types as a Companion state after JSON decoding, including
        // explicit nulls for optional local limits. No real device IDs.
        var state = paused
        var volume = device
        volume["verifiedMinimum"] = NSNull()
        volume["verifiedMaximum"] = NSNull()
        volume["profileId"] = NSNull()
        state["volume"] = volume
        let bytes = try JSONSerialization.data(withJSONObject: state)
        let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? JSON)
        let down = try XCTUnwrap(request(fresh(decoded), .quieter))
        let data = try JSONSerialization.data(withJSONObject: ["type": down.type, "args": down.args])
        let parts = try Wire.frames(data, capacity: 20, id: 1)
        XCTAssertGreaterThan(parts.count, 1)
        let assembler = Reassembler()
        for frame in parts.dropLast() {
            XCTAssertNil(try assembler.accept(frame))
        }
        let payload = try XCTUnwrap(assembler.accept(XCTUnwrap(parts.last)))
        let result = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? JSON)
        XCTAssertEqual(result["type"] as? String, "ADJUST_VOLUME")
        let args = try XCTUnwrap(result["args"] as? JSON)
        XCTAssertEqual(Set(args.keys), ["targetVolume", "expectedVolume", "levelToken", "outputRevision"])
        XCTAssertEqual(args["targetVolume"] as? Int, 34)
        XCTAssertEqual(args["expectedVolume"] as? Int, 35)
    }

    func testChangingOutputsAndReadbacksRetireOldGestures() throws {
        let player = fresh(paused)
        let editor = try XCTUnwrap(player.volume)
        var state = paused
        var updated = device
        updated["current"] = 27
        updated["levelToken"] = "replacement"
        state["volume"] = updated
        let new = fresh(state, sample: "receipt-2")
        XCTAssertNil(new.command(.level(36, confirmed: true), issuedFor: editor.id))
        let cmd = try XCTUnwrap(request(new, .quieter))
        XCTAssertEqual(cmd.args["expectedVolume"] as? Int, 27)
        XCTAssertEqual(cmd.args["targetVolume"] as? Int, 26)
        XCTAssertEqual(cmd.args["levelToken"] as? String, "replacement")
        for malformed in [String(repeating: "A", count: 32), "bad", String(repeating: "0", count: 33)] {
            state["outputRevision"] = malformed
            let invalid = fresh(state)
            XCTAssertNil(invalid.volume)
            XCTAssertFalse(invalid.allows(.play))
            XCTAssertFalse(invalid.allows(.previous))
        }
    }
}
