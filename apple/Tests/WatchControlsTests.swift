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
    func testWristDownKeepsOnlyTheSavedAuthorizedTransport() {
        for authorized in [false, true] {
            for saved in [false, true] {
                for ready in [false, true] {
                    var wrist = WatchLinkLifecycle()
                    XCTAssertTrue(wrist.open())
                    wrist.receivedGrant(withState: authorized)
                    XCTAssertEqual(wrist.background(authorized: authorized, saved: saved, ready: ready),
                                   authorized && saved && ready)
                    XCTAssertFalse(wrist.foreground)
                    XCTAssertFalse(wrist.canControl)
                    XCTAssertTrue(wrist.open())
                    XCTAssertFalse(wrist.canControl)
                }
            }
        }
    }

    func testWristRaiseRequiresTheNewReadEvenAfterAnotherSleep() {
        var wrist = WatchLinkLifecycle()
        XCTAssertTrue(wrist.open())
        wrist.receivedGrant(withState: true)
        XCTAssertTrue(wrist.canControl)
        wrist.dim()
        XCTAssertTrue(wrist.foreground)
        XCTAssertFalse(wrist.canControl)
        XCTAssertTrue(wrist.open())
        XCTAssertFalse(wrist.open(), "A duplicate active event must not start another refresh")
        wrist.requestedState("first")
        wrist.dim()
        XCTAssertTrue(wrist.background(authorized: true, saved: true, ready: true))
        wrist.receivedState("first")
        XCTAssertFalse(wrist.canControl)
        XCTAssertTrue(wrist.open())
        wrist.requestedState("second")
        wrist.receivedState("first")
        XCTAssertFalse(wrist.canControl)
        wrist.receivedState("second")
        XCTAssertTrue(wrist.canControl)
        wrist.lostLink()
        wrist.receivedState("second")
        XCTAssertFalse(wrist.canControl)
    }

    func testWakeKeepsAVisibleLevelButNoActionFromAnOldSnapshot() {
        var wrist = WatchLinkLifecycle()
        XCTAssertTrue(wrist.open())
        wrist.receivedGrant(withState: false)
        XCTAssertFalse(wrist.canControl)
        wrist.requestedState("probe")
        let checking = WatchControls(state: paused, sample: "before", authorized: true,
                                     active: true, reading: !wrist.canControl)
        XCTAssertTrue(checking.live)
        XCTAssertEqual(checking.volume?.current, 35)
        for action in [WatchControls.Action.play, .next, .quieter, .louder, .level(60, confirmed: true)] {
            XCTAssertNil(request(checking, action))
        }
        wrist.receivedState("probe")
        let awake = WatchControls(state: paused, sample: "after", authorized: true,
                                  active: true, reading: !wrist.canControl)
        XCTAssertNil(awake.command(.play, issuedFor: "before"))
        XCTAssertTrue(awake.allows(.play))
        XCTAssertTrue(awake.allows(.quieter))
    }

    func testHiddenGrantOrReadCannotArmControls() {
        var wrist = WatchLinkLifecycle()
        wrist.receivedGrant(withState: true)
        wrist.requestedState("background")
        XCTAssertTrue(wrist.open())
        wrist.receivedState("background")
        XCTAssertFalse(wrist.canControl)
        wrist.requestedState("old-link")
        wrist.lostLink()
        wrist.receivedState("old-link")
        XCTAssertFalse(wrist.canControl)
        wrist.receivedGrant(withState: true)
        XCTAssertTrue(wrist.canControl)
    }

    func testNegotiatedReadReusesOnlyLiveFieldsAndRefreshesPosition() throws {
        var updates = WatchStateRefresh()
        var state = paused
        updates.grant(["watchUpdates": true])
        state["watchRevision"] = revision
        updates.observe(&state)
        XCTAssertNil(state["watchRevision"], "The disk snapshot must not carry the live revision")
        XCTAssertEqual(updates.request("wake"), revision)
        let reply: JSON = ["watchRevision": revision, "position": 4200, "volume": ["current": 80]]
        var next = try XCTUnwrap(updates.refreshed(reply, id: "wake", current: state))
        updates.observe(&next)
        XCTAssertEqual(next["position"] as? Int64, 4200)
        XCTAssertEqual(fresh(next).volume?.current, 35)
        XCTAssertEqual(fresh(next).title, "Example")
        XCTAssertEqual(updates.request("again"), revision)
        XCTAssertNil(updates.refreshed(reply, id: "wake", current: next))
    }

    func testShortWakeReplyFitsTheSeries8PayloadAndReassemblesOnSmallLinks() throws {
        let id = "dx1-" + revision + "-2147483647"
        let host = UUID().uuidString
        let reply: JSON = ["v": 1, "type": "RESULT", "hostEpoch": host, "id": id,
                           "data": ["watchRevision": revision, "position": 21577]]
        let bytes = try JSONSerialization.data(withJSONObject: reply)
        for capacity in [512, 20] {
            let frames = try Wire.frames(bytes, capacity: capacity, id: 91)
            XCTAssertEqual(frames.count == 1, capacity == 512)
            let assembler = Reassembler()
            for frame in frames.dropLast() { XCTAssertNil(try assembler.accept(frame)) }
            let raw = try XCTUnwrap(assembler.accept(XCTUnwrap(frames.last)))
            let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? JSON)
            let data = try XCTUnwrap(decoded["data"] as? JSON)
            let receivedID = try XCTUnwrap(decoded["id"] as? String)
            let receivedHost = try XCTUnwrap(decoded["hostEpoch"] as? String)
            let operation = try XCTUnwrap(decoded["type"] as? String)
            XCTAssertEqual(HostReplyGate.classify(type: operation, operation: "GET_STATE",
                expectedHost: host, replyHost: receivedHost, authorized: true), .current)
            XCTAssertEqual(HostReplyGate.classify(type: operation, operation: "GET_STATE",
                expectedHost: "replaced", replyHost: receivedHost, authorized: true), .reconnect)
            var updates = WatchStateRefresh()
            updates.grant(["watchUpdates": true])
            var state = paused
            state["watchRevision"] = revision
            updates.observe(&state)
            XCTAssertEqual(updates.request(id), revision)
            let next = try XCTUnwrap(updates.refreshed(data, id: receivedID, current: state))
            XCTAssertEqual(next["position"] as? Int64, 21577)
            XCTAssertEqual(fresh(next).volume?.current, 35)
        }
    }

    func testOldHostsAndInvalidRevisionsStayOnOrdinaryReads() {
        for offer in [JSON(), ["watchUpdates": 1], ["watchUpdates": "true"], ["watchUpdates": false]] {
            var updates = WatchStateRefresh()
            var state = paused
            state["watchRevision"] = revision
            updates.grant(offer)
            updates.observe(&state)
            XCTAssertFalse(updates.enabled)
            XCTAssertNil(updates.request("wake"))
        }
        var updates = WatchStateRefresh()
        updates.grant(["watchUpdates": true])
        for value in ["", "incomplete", String(repeating: "g", count: 32), revision + "0"] {
            var state = paused
            state["watchRevision"] = value
            updates.observe(&state)
            XCTAssertNil(updates.request("wake"))
        }
    }

    func testNewerPushOrNewLinkCannotBeReplacedByAnEarlierShortReply() {
        var updates = WatchStateRefresh()
        var state = paused
        updates.grant(["watchUpdates": true])
        state["watchRevision"] = revision
        updates.observe(&state)
        XCTAssertEqual(updates.request("a"), revision)
        let response: JSON = ["watchRevision": revision, "position": 1]
        state["watchRevision"] = output
        updates.observe(&state)
        XCTAssertNil(updates.refreshed(response, id: "a", current: state))
        XCTAssertTrue(updates.needsFullRead("a"))
        XCTAssertFalse(updates.needsFullRead("a"))
        XCTAssertNil(updates.request("b"))
        XCTAssertFalse(updates.needsFullRead("b"))
        state["watchRevision"] = revision
        updates.observe(&state)
        XCTAssertEqual(updates.request("c"), revision)
        updates.grant(["watchUpdates": true])
        XCTAssertNil(updates.refreshed(response, id: "c", current: state))
        XCTAssertNil(updates.request("d"))
    }

    func testMalformedProgressOrRevisionCannotConfirmALiveState() {
        var updates = WatchStateRefresh()
        var state = paused
        updates.grant(["watchUpdates": true])
        state["watchRevision"] = revision
        updates.observe(&state)
        XCTAssertEqual(updates.request("live"), revision)
        for value in [true, -1, 3.2, "0", NSNull()] as [Any] {
            XCTAssertNil(updates.refreshed(["watchRevision": revision, "position": value],
                                           id: "live", current: state))
        }
        XCTAssertNil(updates.refreshed(["watchRevision": output, "position": 0], id: "live", current: state))
        XCTAssertNil(updates.refreshed(["position": 0], id: "live", current: state))
    }

    func testOneIdleHintPerSleepUsesTheAcknowledgedQueueBeforeTheNextWake() throws {
        var wrist = WatchLinkLifecycle()
        XCTAssertFalse(wrist.dim())
        XCTAssertTrue(wrist.open())
        wrist.receivedGrant(withState: true)
        XCTAssertTrue(wrist.dim())
        XCTAssertFalse(wrist.dim())
        XCTAssertTrue(wrist.background(authorized: true, saved: true, ready: true))
        var series = RequestSequence()
        series.install("dx1-" + revision, position: "6")
        let hint: JSON = ["v": 1, "type": "WATCH_IDLE", "hostEpoch": UUID().uuidString,
                          "id": series.next(bootstrap: false)]
        let frames = try Wire.frames(JSONSerialization.data(withJSONObject: hint), capacity: 182, id: 8)
        XCTAssertEqual(frames.count, 1)
        let queue = AcknowledgedWriteQueue<String>()
        try queue.enqueue(frames, submission: WatchStateRefresh.idleTag)
        XCTAssertEqual(queue.next(), frames.first)
        XCTAssertEqual(queue.submitted(), "WATCH_IDLE")
        XCTAssertNil(queue.submitted())
        XCTAssertTrue(wrist.open())
        XCTAssertFalse(wrist.canControl)
        let wake = series.next(bootstrap: false)
        XCTAssertTrue(wake.hasSuffix("-8"))
        try queue.enqueue([Data([5])], completion: wake, submission: wake)
        XCTAssertNil(queue.next())
        XCTAssertNil(queue.acknowledge())
        XCTAssertEqual(queue.next(), Data([5]))
        XCTAssertEqual(queue.acknowledge(), wake)
        XCTAssertFalse(wrist.canControl, "ATT alone cannot validate the state")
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
