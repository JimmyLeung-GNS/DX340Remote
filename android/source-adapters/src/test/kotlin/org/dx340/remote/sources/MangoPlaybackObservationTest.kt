package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class MangoPlaybackObservationTest {
    private var clock = 10_000L
    private var allowed: String? = null
    private var read = { playing().copy(updatedAt = 9_000) }
    private val sends = mutableListOf<String>()
    private val outcomes = mutableListOf<String?>()
    private val queue = ArrayDeque<Pair<Long, () -> Unit>>()
    private val target = MangoNativePlaybackId.target("4.1.37", 240, "__ARTIST_GENRE_ALBUM__0_0_3",
        "__MUSIC__0_0_3_1", "Starting 1", "AAA")
    private fun playing(title: String = "Starting", artist: String? = "AAA") =
        MangoPlaybackObservation.Sample(title, artist, 10_101, true, false, 1)
    private fun start(deadline: Long = clock + 10_000, after: () -> MangoPlaybackObservation.Sample) {
        MangoPlaybackObservation(target, { clock }, { delay, job -> queue.add(clock + delay to job) }, { read() })
            .dispatch(deadline, { allowed }, { sends.add(it); read = after }, { outcomes.add(it) })
    }
    private fun step() {
        val (time, run) = queue.removeFirst()
        clock = maxOf(clock, time)
        run()
    }
    private fun drain() {
        repeat(24) { if (queue.isNotEmpty()) step() }
        assertTrue(queue.isEmpty())
        assertEquals(listOf("__MUSIC__0_0_3_0"), sends)
        assertEquals(1, outcomes.size)
    }

    @Test fun staleAlbumFlashThenLastTrackStopped() {
        start {
            when {
                clock < 10_800 -> playing()
                else -> playing("Ending").copy(playing = false, stoppedOrError = true, updatedAt = 10_770)
            }
        }
        repeat(6) { step() }
        assertTrue(outcomes.isEmpty())
        drain()
        assertEquals(MangoPlaybackObservation.STOPPED, outcomes.single())
    }

    @Test fun oneNewSourceClockCanRemainFixedWhilePlaying() {
        start { playing() }
        repeat(5) { step() }
        assertTrue(outcomes.isEmpty())
        val stale = queue.first().second
        drain()
        stale()
        assertNull(outcomes.single())
        assertEquals(11_200, clock)
    }

    @Test fun oldMatchingSessionDoesNotProveANewPlay() {
        start { playing().copy(updatedAt = 9_000) }
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
        assertEquals(13_500, clock)
    }

    @Test fun sameTitleAndArtistInAnAutomaticallySkippedRowCannotConfirm() {
        start { if (clock < 10_500) playing() else playing().copy(activeItem = 2) }
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
    }

    @Test fun missingActiveItemIdentityCannotBorrowTheRequestedRow() {
        start { playing().copy(activeItem = -1) }
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
    }

    @Test fun wrongTrackWrongArtistAndFutureSamplesCannotConfirm() {
        start {
            when {
                clock < 11_400 -> playing("Ending")
                clock < 12_800 -> playing(artist = "Other")
                else -> playing().copy(updatedAt = Long.MAX_VALUE)
            }
        }
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
    }

    @Test fun transientPlayingFollowedByBufferingRestartsStabilityCheck() {
        start { if (clock in 10_700..11_400) playing().copy(playing = false) else playing() }
        drain()
        assertNull(outcomes.single())
        assertEquals(12_600, clock)
    }

    @Test fun shortTerminalSignalMayRecover() {
        start { if (clock < 10_800) playing().copy(playing = false, stoppedOrError = true) else playing() }
        drain()
        assertNull(outcomes.single())
        assertEquals(11_800, clock)
    }

    @Test fun expiredGuardDoesNotReadOrResend() {
        start { playing() }
        step()
        allowed = "STALE_SOURCE"
        read = { error("unexpected read") }
        drain()
        assertEquals("STALE_SOURCE", outcomes.single())
    }

    @Test fun expiredLeaseAtDispatchOrTooLittleTimePreventsWrite() {
        allowed = "AUTHORIZATION_DENIED"
        start { playing() }
        allowed = null
        start(clock + 1_199) { playing() }
        assertEquals(listOf("AUTHORIZATION_DENIED", "SOURCE_TIMEOUT"), outcomes)
        assertTrue(sends.isEmpty())
        assertTrue(queue.isEmpty())
    }

    @Test fun oversleepPreventsLateSuccess() {
        start { playing() }
        repeat(4) { step() }
        clock += 7_000
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
    }

    @Test fun prematureReadFailureIsTerminal() {
        start { error("dead session") }
        drain()
        assertEquals(MangoPlaybackObservation.UNCONFIRMED, outcomes.single())
    }

    @Test fun onlyTheValidatedOrdinalIsRemoved() {
        val row = MangoNativePlaybackId.target("4.1.37", 240, "__NOW_PLAY_MUSIC__", "__NOW_PLAY_MUSIC__6", "Bridge 1 6", " Artist  ")
        assertEquals(MangoNativePlaybackId.Target("__NOW_PLAY_MUSIC__5", "Bridge 1", "Artist", 6), row)
        assertThrows(IllegalArgumentException::class.java) {
            MangoNativePlaybackId.target("4.1.37", 240, "__NOW_PLAY_MUSIC__", "__NOW_PLAY_MUSIC__6", " 6", null)
        }
    }
}
