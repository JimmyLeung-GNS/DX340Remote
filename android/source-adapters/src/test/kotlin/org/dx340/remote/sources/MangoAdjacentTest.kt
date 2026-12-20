package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MangoAdjacentTest {
    private val selector = MangoAdjacent()
    private val before = MangoResume.Track(21, "Calling", "AAA", "Way of Glory")
    private val pause = MangoAdjacent.Origin("session", "a".repeat(32), before, 234, 2)
    private fun row(i: Long, title: String) =
        MangoResume.Row(i, "__NOW_PLAY_MUSIC__$i", title, "AAA", "Way of Glory")
    private val list = MangoAdjacent.Window("queue", 28, row(20, "One Night Animal"), row(21, "Calling"), row(22, "Yell"))
    private fun plan(window: MangoAdjacent.Window? = list, p: MangoAdjacent.Origin = pause) =
        selector.offer(p) { window }
    private fun request(dir: String = "next", revision: String = plan().getString("revision")) =
        JSONObject().put("direction", dir).put("revision", revision).put("outputRevision", pause.output)
    private fun target(args: JSONObject, window: MangoAdjacent.Window? = list, p: MangoAdjacent.Origin? = pause) =
        selector.check(args, p) { window }

    @Test fun onlyIdleOrRecognizedStalledStatesCanOfferPlayback() {
        for (state in listOf(0, 1, 2, 6)) assertTrue(MangoAdjacent.eligible(state))
        for (state in listOf(null, -1, 3, 4, 5, 7, 8, 9, 10, 11)) assertFalse(MangoAdjacent.eligible(state))
        val prior = request()
        assertEquals(0, selector.offer(pause.copy(state = 3)) { error("Playing cannot request a queue") }.length())
        assertNull(target(prior))
    }

    @Test fun evenIdenticalLabelsAndUpdateTimesCannotCrossAStopOrRebuffer() {
        val args = request()
        for (state in listOf(0, 1, 6)) {
            val stopped = pause.copy(state = state)
            assertNull(target(args, p = stopped))
            val revision = plan(p = stopped).getString("revision")
            assertNotEquals(args.getString("revision"), revision)
            val fresh = request(revision = revision)
            assertEquals(22L, target(fresh, p = stopped)?.ordinal)
            assertNull(target(fresh, p = pause))
            assertNull(target(fresh, p = stopped.copy(updated = 235)))
        }
    }

    @Test fun observedPausedNextAndPreviousUseExactMangoIndexAndMatchPublicOrdinal() {
        val state = plan()
        assertTrue(state.getBoolean("previous") && state.getBoolean("next"))
        assertTrue(state.getString("revision").matches(Regex("[a-f0-9]{32}")))
        assertEquals(3, state.length())
        assertEquals(MangoNativePlaybackId.Target("__NOW_PLAY_MUSIC__21", "Yell", "AAA", 22), target(request()))
        assertEquals(MangoNativePlaybackId.Target("__NOW_PLAY_MUSIC__19", "One Night Animal", "AAA", 20),
            target(request("previous")))
    }

    @Test fun statePushesDoNotReadFullQueueAgainButEveryTapRevalidates() {
        var reads = 0
        val args = request()
        repeat(50) { assertEquals(args.getString("revision"), selector.offer(pause) { reads++; list }.getString("revision")) }
        assertEquals(0, reads)
        assertNotNull(selector.check(args, pause) { reads++; list })
        assertNotNull(selector.check(args, pause) { reads++; list })
        assertEquals(2, reads)
        selector.clear()
        assertNull(target(args))
        assertNotEquals(args.getString("revision"), plan().getString("revision"))
        assertNull(target(args))
    }

    @Test fun rejectSessionSinkPauseMetadataAndQueueChangesEvenWithSameTitle() {
        val args = request()
        for (other in listOf(null, pause.copy(epoch = "new"), pause.copy(output = "b".repeat(32)),
            pause.copy(updated = 456), pause.copy(track = before.copy(ordinal = 22)),
            pause.copy(track = before.copy(album = "Concert")), pause.copy(track = before.copy(artist = "Guest")))) {
            assertNull(target(args, p = other))
        }
        for (window in listOf(null, list.copy(revision = "changed"), list.copy(size = 29),
            list.copy(current = row(21, "Another")), list.copy(previous = row(20, "Else")),
            list.copy(next = row(22, "Yell").copy(album = "Other")),
            list.copy(next = row(22, "Yell").copy(artist = "Other")))) {
            assertNull(target(args, window))
        }
        val newPause = pause.copy(updated = 456)
        assertNotEquals(args.getString("revision"), plan(p = newPause).optString("revision"))
        assertNull(target(args))
        assertNotEquals(args.getString("revision"), plan().optString("revision"))
    }

    @Test fun neverGuessWhenQueueOriginOrMangoVersionIsWrong() {
        assertTrue(MangoNativePlaybackId.supports("4.1.37", 240))
        assertFalse(MangoNativePlaybackId.supports("4.1.37", 241))
        assertFalse(MangoNativePlaybackId.supports("4.1.38", 240))
        assertFalse(MangoNativePlaybackId.supports(null, 240))
        for (window in listOf(null, list.copy(size = 20), list.copy(size = 10001),
            list.copy(current = row(20, "Calling")), list.copy(current = row(21, "Different")),
            list.copy(current = list.current.copy(mediaId = "__ALL_MUSIC__21")),
            list.copy(current = list.current.copy(album = "Other")))) {
            selector.clear()
            assertEquals(0, plan(window).length())
            assertNull(target(request(revision = "a".repeat(32)), window))
        }
    }

    @Test fun noWrapAndUnusableNeighborDisablesOnlyItsSide() {
        for (bad in listOf(null, row(2, "Yell"), row(22, " "), row(22, "Yell").copy(artist = ""),
            row(22, "Yell").copy(mediaId = "__NOW_PLAY_MUSIC__21"))) {
            selector.clear()
            val window = list.copy(next = bad)
            val state = plan(window)
            assertFalse(state.getBoolean("next"))
            assertTrue(state.getBoolean("previous"))
            assertNull(target(request(), window))
        }
        selector.clear()
        val start = pause.copy(track = before.copy(ordinal = 1))
        val first = list.copy(current = row(1, "Calling"), previous = row(28, "Wrapped"), next = row(2, "Calling"))
        val offer = plan(first, start)
        assertFalse(offer.getBoolean("previous"))
        assertTrue(offer.getBoolean("next"))
        assertEquals(2L, target(request(revision = offer.getString("revision")), first, start)?.ordinal)
        selector.clear()
        val end = plan(list.copy(size = 21))
        assertFalse(end.getBoolean("next"))
    }

    @Test fun explicitRefreshRecoversLateRowsAndRetiresChangedChoicesOnly() {
        assertEquals(0, plan(null).length())
        // An ordinary state push reuses even a negative sample.
        assertEquals(0, plan().length())
        selector.refreshed { list }
        val original = request()
        selector.refreshed { list }
        assertEquals(22L, target(original)?.ordinal)
        val replacement = list.copy(next = row(22, "Live"))
        selector.refreshed { replacement }
        assertNull(target(original))
        val updated = plan(replacement)
        assertNotEquals(original.getString("revision"), updated.getString("revision"))
        assertEquals("Live", target(request(), replacement)?.title)
        selector.refreshed { null }
        assertNull(target(original))
    }

    @Test fun aRefreshWithoutAnOfferDoesNotScanTheQueue() {
        selector.refreshed { error("No observation") }
        plan()
        selector.clear()
        selector.refreshed { error("Retired observation") }
    }

    @Test fun malformedOrUnboundInputNeverSelectsARow() {
        val args = request()
        for (field in listOf("direction", "revision", "outputRevision")) {
            for (value in listOf(null, false, true, 21, JSONObject.NULL, "NEXT", "", "previous ", "f".repeat(33))) {
                val changed = JSONObject(args.toString()).put(field, value)
                assertNull(target(changed))
            }
        }
        assertNull(target(request().put("item", "22")))
        assertNull(target(request().put("outputRevision", "c".repeat(32))))
        assertNull(target(request(revision = "c".repeat(32))))
    }
}
