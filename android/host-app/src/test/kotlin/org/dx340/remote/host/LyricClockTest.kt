package org.dx340.remote.host

import org.dx340.remote.sources.LyricClockSample
import org.dx340.remote.sources.PlaybackPosition
import org.junit.Assert.*
import org.junit.Test

class LyricClockTest {
    private val token = "a".repeat(32)
    private val key = LyricClockSample.key("Mango", "1", "A", "B", "C", 150000, 3, 4)
    private var time = 0L
    private var allowed = true
    private var sample: LyricClockSample? = LyricClockSample(key, PlaybackPosition(1200, 1.0), 150000, true)
    private val ticks = mutableListOf<Long>()
    private val pending = mutableListOf<() -> Unit>()
    private val clock = LyricClock({ time }, { sample }) { delay, task ->
        assertEquals(3000L, delay)
        pending.add(task)
        val cancel: () -> Unit = { pending.remove(task) }
        cancel
    }
    private fun start(id: String = token, track: String = key) =
        clock.start(id, track, { allowed }) { ticks.add(it.progress.position) }
    private fun run() { time += 3000; pending.removeAt(0).invoke() }

    @Test fun subscriptionReturnsFreshPositionEvenWhilePausedWithoutExtraTick() {
        sample = sample!!.copy(progress = PlaybackPosition(61300, 1.0))
        assertEquals(sample, start())
        clock.stop(token)
        sample = sample!!.copy(progress = PlaybackPosition(4230, 0.0), playing = false)
        assertEquals(sample, start())
        assertTrue(pending.isEmpty())
        assertTrue(ticks.isEmpty())
    }

    @Test fun silentUntilOptInAndDuringPause() {
        clock.changed()
        assertTrue(pending.isEmpty())
        start()
        assertTrue(ticks.isEmpty())
        repeat(10) { clock.changed() }
        assertEquals(1, pending.size)
        sample = sample!!.copy(progress = PlaybackPosition(3999, 1.0))
        run()
        assertEquals(listOf(3999L), ticks)
        sample = sample!!.copy(playing = false)
        clock.changed(); assertTrue(pending.isEmpty())
        sample = sample!!.copy(playing = true)
        clock.changed(); run()
        clock.stop(token)
        assertEquals(2, ticks.size); assertTrue(pending.isEmpty())
    }
    @Test fun invalidationNeverRestartsOrWrites() {
        for (failure in listOf("lease", "clock", "end", "identity", "missing", "clear")) {
            sample = LyricClockSample(key, PlaybackPosition(100, 1.0), 4000, true)
            time = 0; allowed = true
            start()
            val delayed = pending.single()
            when (failure) {
                "lease" -> allowed = false
                "clock" -> time = 3_600_000
                "end" -> sample = sample!!.copy(progress = PlaybackPosition(4000, 1.0))
                "identity" -> sample = sample!!.copy(key = "f".repeat(64))
                "missing" -> sample = null
                "clear" -> clock.clear()
            }
            if (failure == "clear") delayed() else run()
            // A transient return to the same metadata must not re-enable an expired clock.
            sample = LyricClockSample(key, PlaybackPosition(100, 1.0), 4000, true)
            allowed = true
            clock.changed()
            assertTrue(ticks.isEmpty())
            assertTrue(pending.isEmpty())
            clock.clear()
        }
    }
    @Test fun pausedClockExpiresWithoutPollingOrResuming() {
        sample = sample!!.copy(playing = false)
        start()
        assertTrue(pending.isEmpty())
        time = 3_600_001
        sample = sample!!.copy(playing = true)
        clock.changed()
        assertTrue(pending.isEmpty())
        sample = sample!!.copy(progress = PlaybackPosition(150000, 1.0))
        assertTrue(runCatching { start() }.isFailure)
    }
    @Test fun malformedOrOldSubscriptionCannotControlNewClock() {
        for (bad in listOf("", "x".repeat(32), "1".repeat(33))) {
            assertTrue(runCatching { start(bad) }.isFailure)
        }
        assertTrue(runCatching { start(track = "b".repeat(64)) }.isFailure)
        allowed = false; assertTrue(runCatching { start() }.isFailure); allowed = true
        start(); val stale = pending.single()
        start("b".repeat(32)); stale(); clock.stop(token)
        assertEquals(1, pending.size); assertTrue(ticks.isEmpty())
        run(); assertEquals(1, ticks.size)
    }
    @Test fun repeatedTitleDoesNotAliasAnotherQueueItemOrApp() {
        fun id(app: String = "Mango", epoch: String = "1", artist: String = "B", track: Long = 4, item: Long = 3) =
            LyricClockSample.key(app, epoch, "A", artist, "C", 150000, item, track)
        assertEquals(key, id())
        assertEquals(6, setOf(id(), id(app = "Apple"), id(epoch = "2"), id(artist = "BB"),
            id(track = 5), id(item = 4)).size)
    }
}
