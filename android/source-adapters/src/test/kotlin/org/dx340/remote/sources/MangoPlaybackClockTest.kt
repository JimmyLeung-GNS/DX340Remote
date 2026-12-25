package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test
import org.dx340.remote.sources.MangoPlaybackClock.Tick

class MangoPlaybackClockTest {
    private val clock = MangoPlaybackClock()
    private val a = MusicLyrics.Song("session", "A", "Artist", "Album", 326_000, 5, 1)
    private val b = a.copy(title = "B", duration = 193_000, item = 6, number = 2)
    private val c = a.copy(title = "C", duration = 263_999, item = 7, number = 3)
    private val start = 2_569_925_230L
    private val tail = Tick(6, 325_039, start)
    private fun seed(song: MusicLyrics.Song = a, ago: Long = 256_000) =
        clock.playback(Tick(song.item, 70_000, start - ago), song, start - ago)
    private fun change() {
        seed()
        clock.playback(tail, b, start + 160)
    }

    @Test fun shortTrackClampedByAndroidStartsAtActualEventTime() {
        change()
        val sample = Tick(6, b.duration, start + 38_750)
        assertEquals(PlaybackPosition(38_800, 1.0), clock.estimate(b, sample, start + 38_800))
        assertEquals(PlaybackPosition(111, 1.0), clock.estimate(b, tail, start + 111))
    }

    @Test fun nextLongerSongAndAnotherTransitionUseEachNewAnchor() {
        change()
        val next = start + 192_953
        clock.playback(Tick(7, 192_040, next), c, next + 100)
        assertEquals(PlaybackPosition(700, 1.0), clock.estimate(c, Tick(7, 192_677, next + 637), next + 700))
        val last = c.copy(item = 8, title = "D", duration = 594_000)
        val time = next + 263_981
        val raw = Tick(8, 262_988, time)
        clock.playback(raw, c.copy(item = 8), time + 40)
        clock.metadata(last, time + 200)
        assertEquals(PlaybackPosition(500, 1.0), clock.estimate(last, raw, time + 500))
    }

    @Test fun queueFirstSuppressesMixedKeysWhileAwaitingMetadata() {
        seed()
        val mixed = a.copy(item = b.item)
        clock.playback(tail, mixed, start + 80)
        assertTrue(clock.changing(mixed, start + 280))
        assertNull(clock.estimate(mixed, tail, start + 280))
        assertFalse(clock.changing(mixed, start + 2_000))
        clock.metadata(b, start + 560)
        assertFalse(clock.changing(b, start + 560))
        assertEquals(PlaybackPosition(840, 1.0), clock.estimate(b, tail, start + 840))
    }

    @Test fun metadataFirstAndDuplicatePlaybackAreSafe() {
        seed()
        clock.metadata(b.copy(item = a.item), start)
        clock.playback(tail, b, start + 156)
        clock.playback(tail, b, start + 320)
        assertEquals(PlaybackPosition(321, 1.0), clock.estimate(b, tail, start + 321))
    }

    @Test fun rejectsSeeksLateCallbacksOrdinaryStartsAndWrongSessions() {
        for ((track, tick, delay) in listOf(
            Triple(b, tail.copy(position = 0), 1L), Triple(b, tail.copy(position = 62_500), 50L),
            Triple(b.copy(epoch = "new"), tail, 10L), Triple(c, tail.copy(item = 7), 5L),
            Triple(b.copy(artist = ""), tail, 50L), Triple(b.copy(album = ""), tail, 50L),
            Triple(b, tail, 2_001L), Triple(b, tail.copy(updatedAt = start + 60), 10L))) {
            clock.clear()
            seed()
            clock.playback(tick, track, start + delay)
            assertNull(clock.estimate(track, tick, start + 3_000))
        }
        seed(ago = 12_000)
        clock.playback(tail, b, start + 40)
        assertNull(clock.estimate(b, tail, start + 41))
    }

    @Test fun pauseSeekReplacementOrNonUnitRateImmediatelyStopsCorrection() {
        change()
        assertNull(clock.estimate(c, tail, start + 700))
        assertNull(clock.estimate(b, Tick(6, 3_000, start + 200), start + 250))
        clock.playback(Tick(6, 3_000, start + 200), b, start + 250)
        assertNull(clock.estimate(b, tail, start + 400))
        change()
        clock.playback(null, null, start + 20)
        assertNull(clock.estimate(b, tail, start + 50))
        change()
        clock.clear()
        assertNull(clock.estimate(b, tail, start + 50))
    }
}
