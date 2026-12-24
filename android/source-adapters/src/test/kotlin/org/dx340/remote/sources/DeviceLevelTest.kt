package org.dx340.remote.sources

import android.media.session.PlaybackState
import org.json.JSONObject
import org.dx340.remote.protocol.AuthorizationSession
import org.junit.Assert.*
import org.junit.Test

class DeviceLevelTest {
    private var sample = VolumeSample("mango|wired", 30, 0, 100, ready = false, adjustable = true)
    private var authorized = true
    private val writes = mutableListOf<Int>()
    private val pending = ArrayDeque<() -> Unit>()
    private val results = mutableListOf<String?>()
    private val volume = OutputVolume({ sample }, { writes += it; sample = sample.copy(current = it) },
        { delay, action -> assertEquals(500L, delay); pending += action }, {})
    private fun token() = requireNotNull(volume.levelToken(sample))
    private fun send(target: Any?, expected: Any? = sample.current, id: Any? = token(), confirm: Any? = null) {
        volume.setLevel(target, expected, id, confirm, { authorized }) { results += it }
    }
    private fun finish() = pending.removeFirst().invoke()

    @Test fun secondControllerNeedsAnUpdatedLevelAndJoiningNeverWritesToThePlayer() {
        val session = AuthorizationSession()
        val watch = session.authorize("watch")
        val id = token()
        val phone = session.authorize("phone")
        fun set(owner: AuthorizationSession.Lease, value: Int, expected: Int) {
            volume.setLevel(value, expected, id, false, { session.isCurrent(owner) }) { results += it }
        }
        assertTrue(writes.isEmpty())
        set(watch, 29, 30)
        set(phone, 31, 30)
        assertEquals("SOURCE_BUSY", results.last())
        finish()
        assertNull(results.last())
        set(phone, 31, 30)
        assertEquals("STALE_VOLUME", results.last())
        assertEquals(listOf(29), writes)
        set(phone, 30, 29)
        session.revoke("watch")
        finish()
        assertNull(results.last())
        set(watch, 29, 30)
        assertEquals("AUTHORIZATION_DENIED", results.last())
        assertEquals(listOf(29, 30), writes)
    }

    @Test fun noSetupNoInitialWriteAndNoNeedToPlay() {
        val id = token()
        assertNull(volume.proof(sample))
        assertEquals(id, token())
        assertTrue(writes.isEmpty())
        send(29)
        assertTrue(volume.busy)
        assertTrue(results.isEmpty())
        send(28)
        assertEquals("SOURCE_BUSY", results.last())
        finish()
        assertNull(results.last())
        send(30)
        finish()
        assertEquals(listOf(29, 30), writes)
        assertEquals(id, token())
        assertTrue(pending.isEmpty())
    }

    @Test fun sliderWritesOnlyTheRequestedLevelAndLargeIncreasesNeedConfirmation() {
        send(23)
        finish()
        send(29)
        assertEquals("VOLUME_CONFIRMATION_REQUIRED", results.last())
        send(29, confirm = false)
        assertEquals("VOLUME_CONFIRMATION_REQUIRED", results.last())
        send(29, confirm = true)
        finish()
        send(34)
        finish()
        send(0)
        finish()
        send(100, confirm = true)
        finish()
        assertEquals(listOf(23, 29, 34, 0, 100), writes)
        assertNull(results.last())
    }

    @Test fun noWriteOutsideActualBoundsForInvalidInputsOrWithoutAuthorization() {
        val id = token()
        for (v in listOf(null, 0.5, 26L, "26", false, -1, 30, 101, Int.MAX_VALUE)) send(v, confirm = true)
        send(29, expected = "30")
        send(29, id = "")
        send(29, confirm = "true")
        sample = sample.copy(current = 29)
        send(31, expected = 30)
        assertEquals("STALE_VOLUME", results.last())
        authorized = false
        send(28)
        assertEquals("AUTHORIZATION_DENIED", results.last())
        authorized = true
        sample = sample.copy(minimum = 2)
        send(28, id = id)
        assertEquals("VOLUME_PROFILE_CHANGED", results.last())
        send(1)
        assertTrue(writes.isEmpty())
        assertTrue(pending.isEmpty())
    }

    @Test fun outputChangeReconnectOrAnOptionalLimitCannotReuseANormalGesture() {
        val first = token()
        sample = sample.copy(key = "mango|usb")
        send(29, id = first)
        val second = token()
        sample = sample.copy(key = "mango|wired")
        send(29, id = second)
        assertNotEquals(first, token())
        val third = token()
        volume.reset()
        send(29, id = third)
        val fresh = token()
        sample = sample.copy(ready = true)
        volume.chooseCeiling("wired", sample)
        assertNull(volume.levelToken(sample))
        send(29, id = fresh)
        sample = sample.copy(current = 27)
        volume.confirmWheelRange(volume.check!!.id, 27)
        assertNull(volume.levelToken(sample))
        send(26, id = fresh)
        sample = sample.copy(current = 24)
        assertNull(volume.levelToken(sample))
        volume.reset()
        assertNotEquals(fresh, token())
        volume.close()
        assertNull(volume.levelToken(sample))
        assertTrue(writes.isEmpty())
    }

    @Test fun lostRouteInformationDoesNotBypassAnOptionalBand() {
        sample = sample.copy(ready = true)
        volume.chooseCeiling("wired", sample)
        sample = sample.copy(current = 26)
        volume.confirmWheelRange(volume.check!!.id, 26)
        val proof = volume.proof(sample)!!
        sample = sample.copy(ready = false, adjustable = false)
        assertNull(volume.proof(sample))
        assertNull(volume.levelToken(sample))
        volume.adjust(1, 26, proof.id, { true }, results::add)
        assertEquals("VOLUME_VERIFICATION_REQUIRED", results.last())
        sample = sample.copy(ready = true, adjustable = true)
        assertEquals(proof, volume.proof(sample))
        assertNull(volume.levelToken(sample))
        assertTrue(writes.isEmpty())
    }

    @Test fun unexpectedReadbackNeverCompensatesOrRepeatsTheRequest() {
        val first = token()
        send(28)
        sample = sample.copy(current = 27)
        finish()
        assertEquals("STALE_VOLUME", results.last())
        assertNotEquals(first, token())
        send(26)
        authorized = false
        finish()
        assertEquals("AUTHORIZATION_DENIED", results.last())
        authorized = true
        send(25)
        volume.reset()
        finish()
        assertEquals("VOLUME_PROFILE_CHANGED", results.last())
        assertEquals(listOf(28, 26, 25), writes)
        assertTrue(pending.isEmpty())
    }

    @Test fun pausedSelectedSessionIsAllowedOnlyWithoutAnActivePeer() {
        val pause = PlaybackState.STATE_PAUSED
        val play = PlaybackState.STATE_PLAYING
        val idle = listOf(true to pause, false to pause)
        assertFalse(volumeSessionReady(idle))
        assertTrue(volumeSessionReady(idle, allowPaused = true))
        for (peer in listOf(null, play, PlaybackState.STATE_BUFFERING, PlaybackState.STATE_CONNECTING)) {
            assertFalse(volumeSessionReady(listOf(true to pause, false to peer), allowPaused = true))
        }
        assertFalse(volumeSessionReady(listOf(false to pause), allowPaused = true))
        assertFalse(volumeSessionReady(listOf(true to pause, true to pause), allowPaused = true))
        assertFalse(volumeSessionReady(listOf(true to PlaybackState.STATE_STOPPED), allowPaused = true))
        assertNull(volume.levelToken(sample.copy(adjustable = false)))
        assertNull(volume.levelToken(sample.copy(minimum = 100)))
        assertNull(volume.levelToken(sample.copy(maximum = 20)))
    }

    @Test fun onlyDeviceTargetsRequireTheOutputEcho() {
        val output = PlaybackOutput()
        val args = JSONObject().put("targetVolume", 29)
        assertFalse(output.matches("ADJUST_VOLUME", args))
        args.put("outputRevision", output.revision)
        assertTrue(output.matches("ADJUST_VOLUME", args))
        output.changed()
        assertFalse(output.matches("ADJUST_VOLUME", args))
        assertTrue(output.matches("ADJUST_VOLUME", JSONObject().put("delta", 1)))
    }
}
