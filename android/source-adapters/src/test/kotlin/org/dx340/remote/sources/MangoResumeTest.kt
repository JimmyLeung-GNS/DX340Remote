package org.dx340.remote.sources

import android.media.session.PlaybackState.*
import org.junit.Assert.*
import org.junit.Test

class MangoResumeTest {
    private val track = MangoResume.Track(11, "Track", "Band", "Album")
    private val row = MangoResume.Row(11, "__NOW_PLAY_MUSIC__11", "Track", "Band", "Album")

    @Test fun resolvesOnlyTheCurrentPublicRowOfTheVerifiedBuild() {
        fun target(value: MangoResume.Row) = MangoResume.resolve("4.1.37", 240, track, value)
        assertEquals("__NOW_PLAY_MUSIC__10", target(row)?.mediaId)
        assertNull(MangoResume.resolve("4.1.37", 241, track, row))
        assertNull(MangoResume.resolve("4.1.38", 240, track, row))
        assertNull(MangoResume.resolve("4.1.37", 240, track.copy(ordinal = 0), row))
        assertNull(MangoResume.resolve("4.1.37", 240, track.copy(artist = ""), row.copy(artist = "")))
        listOf(row.copy(id = 10), row.copy(id = 12), row.copy(mediaId = "__ALL_MUSIC__11"), row.copy(mediaId = null),
            row.copy(title = "Track 2"), row.copy(artist = "Duet"), row.copy(album = "Live"),
            row.copy(mediaId = "__NOW_PLAY_MUSIC__10")).forEach { assertNull(target(it)) }
    }

    @Test fun realCurrentQueueUsesOneBasedKeysAndZeroBasedDispatch() {
        val target = MangoResume.resolve("4.1.37", 240, track.copy(ordinal = 26),
            row.copy(id = 26, mediaId = "__NOW_PLAY_MUSIC__26"))
        assertEquals("__NOW_PLAY_MUSIC__25", target?.mediaId)
        assertEquals(26L, target?.ordinal)
        assertEquals("__NOW_PLAY_MUSIC__0", MangoResume.resolve("4.1.37", 240, track.copy(ordinal = 1),
            row.copy(id = 1, mediaId = "__NOW_PLAY_MUSIC__1"))?.mediaId)
    }
    private fun runCheck(state: Int?, update: (Long, PlayReadiness.Sample) -> PlayReadiness.Sample = { _, s -> s },
                         guard: (Long) -> String? = { null }, delay: Long = 0): Pair<MangoResume.Track?, String?> {
        var time = 0L
        val tasks = ArrayDeque<() -> Unit>()
        val results = mutableListOf<Pair<MangoResume.Track?, String?>>()
        PlayReadiness({ time }, { ms, job -> tasks.add { time += ms + delay; job() } })
            .await({ guard(time) }, { update(time, PlayReadiness.Sample(state, track, 10)) }) { target, error ->
                results.add(target to error)
            }
        while (tasks.isNotEmpty()) tasks.removeFirst()()
        return results.single()
    }
    @Test fun onlyStableRecoverableStatesAfterSettlingGiveACurrentTarget() {
        listOf(STATE_NONE, STATE_STOPPED, STATE_BUFFERING).forEach { assertEquals(track to null, runCheck(it)) }
        listOf(null, STATE_ERROR, STATE_SKIPPING_TO_NEXT, STATE_CONNECTING).forEach {
            assertEquals(null to "SOURCE_NOT_READY", runCheck(it))
        }
        for (state in listOf(STATE_PAUSED, STATE_PLAYING)) {
            assertEquals(null to null, runCheck(STATE_BUFFERING, { t, s -> if (t < 300) s else s.copy(state = state) }))
        }
        assertEquals(null to "SOURCE_NOT_READY", runCheck(STATE_NONE, { _, s -> s.copy(track = null) }))
        assertEquals(null to "SOURCE_NOT_READY", runCheck(STATE_BUFFERING, { t, s -> s.copy(updated = t) }))
        assertEquals(null to "SOURCE_TIMEOUT", runCheck(STATE_BUFFERING, delay = 3000))
    }
    @Test fun transientMovementIsNotAStallEvenIfTheLastSampleMatchesTheFirst() {
        assertEquals(null to "SOURCE_NOT_READY", runCheck(STATE_BUFFERING, { t, s ->
            if (t == 450L) s.copy(state = STATE_STOPPED) else s
        }))
        assertEquals(null to "SOURCE_NOT_READY", runCheck(STATE_NONE, { t, s ->
            if (t == 750L) s.copy(updated = 11) else s
        }))
        assertEquals(null to null, runCheck(STATE_NONE, { t, s ->
            if (t < 300) s else if (t < 600) s.copy(updated = 11) else s.copy(state = STATE_PAUSED)
        }))
    }
    @Test fun neverCarriesATapIntoAnotherOutputSongControllerOrAuthorization() {
        assertEquals(null to "STALE_SOURCE", runCheck(STATE_STOPPED, { t, s ->
            if (t < 100) s else s.copy(state = STATE_PAUSED, track = track.copy(ordinal = 12))
        }))
        for (reason in listOf("STALE_SOURCE", "AUTHORIZATION_DENIED", "OUTPUT_CHANGED", "PERMISSION_REVOKED")) {
            assertEquals(null to reason, runCheck(STATE_NONE, guard = { if (it >= 400) reason else null }))
        }
    }
    @Test fun retiredCallbackCannotRestoreQueueOrNotifyANewOwner() {
        val gate = SourceCallbackGuard()
        val old = gate.replace("Mango", true)
        val apple = gate.replace("Apple", true)
        gate.invalidate("Mango")
        gate.queueChanged(old, true) { fail() }
        assertFalse(gate.canReadQueue("Mango"))
        assertTrue(gate.canReadQueue("Apple"))
        gate.replace("Mango", false)
        assertFalse(gate.retire(old))
        assertTrue(gate.retire(apple))
    }
}
