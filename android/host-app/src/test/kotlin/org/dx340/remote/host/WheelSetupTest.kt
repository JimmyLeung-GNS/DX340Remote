package org.dx340.remote.host

import org.dx340.remote.sources.OutputVolume
import org.dx340.remote.sources.VolumeSample
import org.junit.Assert.*
import org.junit.Test

class WheelSetupTest {
    private val start = VolumeSample("mango|headphones", 36, 0, 100, true)
    private var sample = start
    private val writes = mutableListOf<Int>()
    private val pending = ArrayDeque<() -> Unit>()
    private val volume = OutputVolume({ sample }, {
        writes += it
        sample = sample.copy(current = it)
    }, { _, callback -> pending += callback }, {})

    private fun screen() = wheelSetup(sample, volume.check, volume.proof(sample), volume.busy, "Play music")

    @Test fun noKeyboardOrAutomaticAdjustmentAndOnlyTwoConfirmations() {
        val high = screen()
        assertEquals("Use 36 as maximum", high.action)
        assertTrue(high.allowed)
        volume.chooseCeiling(volumeName("", "Wired headphones"), sample)
        val id = volume.check!!.id
        assertEquals("Maximum 36", screen().range)
        assertFalse(screen().allowed)
        assertNull(volume.proof(sample))
        sample = sample.copy(current = 30)
        val low = screen()
        assertEquals("Enable phone control", low.action)
        assertEquals("Range 30–36", low.range)
        assertTrue(low.allowed)
        assertNull(volume.proof(sample))
        volume.confirmWheelRange(id, sample.current)
        assertEquals("Phone volume enabled", screen().title)
        assertNull(screen().action)
        assertEquals("Wired headphones", volume.proof(sample)!!.label)
        assertTrue(writes.isEmpty())
        assertTrue(pending.isEmpty())
        val profile = volume.proof(sample)!!.id
        volume.adjust(-1, 30, profile, { true }) { assertEquals("VOLUME_AT_BOUNDARY", it) }
        assertTrue(writes.isEmpty())
        volume.adjust(1, 30, profile, { true }) { assertNull(it) }
        assertFalse(screen().allowed)
        pending.removeFirst().invoke()
        volume.adjust(-1, 31, profile, { true }) { assertNull(it) }
        pending.removeFirst().invoke()
        assertEquals(listOf(31, 30), writes)
        assertEquals(30, sample.current)
    }

    @Test fun enableRequiresSameOutputAndBoundsAndPlayingAtALowerLevel() {
        volume.chooseCeiling("Wired", start)
        val id = volume.check!!.id
        val low = start.copy(current = 34)
        for (bad in listOf(start, start.copy(current = 37), low.copy(ready = false), low.copy(key = "other"),
                low.copy(minimum = 1), low.copy(maximum = 99), low.copy(current = -1))) {
            sample = bad
            assertFalse(screen().allowed)
            assertTrue(runCatching { volume.confirmWheelRange(id, bad.current) }.isFailure)
        }
        sample = low
        assertTrue(screen().allowed)
        sample = sample.copy(current = 33)
        assertTrue(runCatching { volume.confirmWheelRange(id, 34) }.isFailure)
        assertNull(volume.proof(sample))
        assertTrue(writes.isEmpty())
    }

    @Test fun cancellationOnlyEndsThePendingWheelSetup() {
        volume.chooseCeiling("First", sample)
        sample = start.copy(current = 30)
        volume.confirmWheelRange(volume.check!!.id, sample.current)
        val confirmed = volume.proof(sample)
        sample = start.copy(key = "other")
        volume.chooseCeiling("Second", sample)
        val id = volume.check!!.id
        assertTrue(runCatching { volume.cancelWheelCheck("stale") }.isFailure)
        assertEquals(id, volume.check!!.id)
        volume.cancelWheelCheck(id)
        assertNull(volume.check)
        assertNull(volume.proof(sample))
        assertEquals(confirmed, volume.proof(start))
        assertTrue(runCatching { volume.confirmWheelRange(id, 31) }.isFailure)
        assertTrue(writes.isEmpty())
    }

    @Test fun optionalNameAndUnreadyStates() {
        assertEquals("Wired", volumeName("  Wired  ", "Other"))
        assertEquals("USB audio", volumeName("  ", "USB audio"))
        assertEquals("Player output", volumeName("", ""))
        assertFalse(wheelSetup(null, null, null, false, "Start Companion").allowed)
        sample = start.copy(ready = false)
        assertEquals("Play music", screen().instruction)
        assertFalse(screen().allowed)
        sample = start.copy(current = 0)
        assertFalse(screen().allowed)
        assertTrue(writes.isEmpty())
    }
}
