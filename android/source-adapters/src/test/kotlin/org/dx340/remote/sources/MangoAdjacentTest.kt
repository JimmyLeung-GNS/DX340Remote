package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MangoAdjacentTest {
    private val selector = MangoAdjacent()
    private val before = MangoResume.Track(21, "Calling", "AAA", "Way of Glory")
    private val pause = MangoAdjacent.Pause("session", "a".repeat(32), before, 234)
    private fun row(i: Long, title: String) =
        MangoResume.Row(i, "__NOW_PLAY_MUSIC__$i", title, "AAA", "Way of Glory")
    private val list = MangoAdjacent.Window("queue", 28, row(20, "One Night Animal"), row(21, "Calling"), row(22, "Yell"))
    private fun plan(window: MangoAdjacent.Window? = list, p: MangoAdjacent.Pause = pause) =
        selector.offer(p) { window }
    private fun request(dir: String = "next", revision: String = plan().getString("revision")) =
        JSONObject().put("direction", dir).put("revision", revision).put("outputRevision", pause.output)
    private fun target(args: JSONObject, window: MangoAdjacent.Window? = list, p: MangoAdjacent.Pause? = pause) =
        selector.check(args, p) { window }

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
