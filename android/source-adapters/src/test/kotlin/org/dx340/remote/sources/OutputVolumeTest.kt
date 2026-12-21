package org.dx340.remote.sources

import org.dx340.remote.protocol.CommandLedger
import org.dx340.remote.protocol.AuthorizationSession
import org.junit.Assert.*
import org.junit.Test

class OutputVolumeTest {
    private class Rig {
        var sample = VolumeSample("mango-session-output", 35, 0, 100, true)
        var acceptWrite = true
        val writes = mutableListOf<Int>()
        val callbacks = ArrayDeque<() -> Unit>()
        val volume = OutputVolume({ sample }, { writes += it; if (acceptWrite) sample = sample.copy(current = it) }, { _, task -> callbacks += task }, {})
        fun settle() { callbacks.removeFirst().invoke() }
        fun verified(): VolumeProof {
            volume.begin("AMP15 phone out", sample) { assertNull(it) }; settle()
            val id = volume.check!!.id
            volume.confirmDown(id); volume.returnStep(id) { assertNull(it) }; settle(); volume.confirmReturn(id)
            return volume.proof(sample)!!
        }
    }
    @Test fun onlyTwoHumanConfirmationsEnableExactBand() {
        val r = Rig(); r.volume.begin("AMP15 phone out", r.sample) { assertNull(it) }; r.settle()
        assertNull(r.volume.proof(r.sample)); val id = r.volume.check!!.id
        r.volume.confirmDown(id); assertNull(r.volume.proof(r.sample))
        r.volume.returnStep(id) { assertNull(it) }; r.settle(); assertNull(r.volume.proof(r.sample))
        r.volume.confirmReturn(id); assertEquals(34, r.volume.proof(r.sample)!!.low); assertEquals(35, r.volume.proof(r.sample)!!.high)
        assertEquals(listOf(34, 35), r.writes)
    }
    @Test fun wheelChangeAndMalformedInputsNeverWrite() {
        val r = Rig(); val p = r.verified(); r.writes.clear(); r.sample = r.sample.copy(current = 34)
        var error: String? = null
        r.volume.adjust(-1, 35, p.id, { true }) { error = it }; assertEquals("STALE_VOLUME", error)
        for (delta in listOf(0, 2, "1", 1.0, true)) r.volume.adjust(delta, 34, p.id, { true }) { assertEquals("INVALID_VOLUME_STEP", it) }
        r.volume.adjust(1, "34", p.id, { true }) { assertEquals("INVALID_VOLUME_STEP", it) }
        assertTrue(r.writes.isEmpty())
    }
    @Test fun authorizationSourceOutputAndBoundsAreRechecked() {
        val r = Rig(); val p = r.verified(); r.writes.clear()
        r.volume.adjust(-1, 35, p.id, { false }) { assertEquals("AUTHORIZATION_DENIED", it) }
        r.volume.adjust(1, 35, p.id, { true }) { assertEquals("VOLUME_AT_BOUNDARY", it) }
        r.volume.adjust(-1, 35, "old-profile", { true }) { assertEquals("VOLUME_PROFILE_CHANGED", it) }
        r.sample = r.sample.copy(key = "apple-session-output")
        r.volume.adjust(-1, 35, p.id, { true }) { assertEquals("VOLUME_VERIFICATION_REQUIRED", it) }
        assertTrue(r.writes.isEmpty())
    }
    @Test fun changedContextBetweenStepAndConfirmationCannotVerify() {
        val r = Rig(); r.volume.begin("AMP15", r.sample) {}; r.settle()
        val id = r.volume.check!!.id; r.sample = r.sample.copy(key = "new-output")
        try { r.volume.confirmDown(id); fail() } catch (e: IllegalArgumentException) { assertEquals("VOLUME_PROFILE_CHANGED", e.message) }
        assertNull(r.volume.proof(r.sample)); assertEquals(listOf(34), r.writes)
    }
    @Test fun delayedObservationFailureRevokesAndDoesNotCompensate() {
        val r = Rig(); val p = r.verified(); r.writes.clear(); r.acceptWrite = false
        r.volume.adjust(-1, 35, p.id, { true }) { assertEquals("STALE_VOLUME", it) }; r.settle()
        assertNull(r.volume.proof(r.sample)); assertEquals(listOf(34), r.writes)
    }
    @Test fun concurrentLocalAndRemoteRequestsStaySerialized() {
        val r = Rig(); val p = r.verified(); r.writes.clear()
        r.volume.adjust(-1, 35, p.id, { true }) { assertNull(it) }
        r.volume.adjust(1, 34, p.id, { true }) { assertEquals("SOURCE_BUSY", it) }
        assertTrue(r.volume.busy); r.settle(); assertFalse(r.volume.busy); assertEquals(listOf(34), r.writes)
    }
    @Test fun duplicateAndNewRequestWithOldValueNeverStepTwice() {
        val r = Rig(); val p = r.verified(); r.writes.clear(); val ledger = CommandLedger()
        assertNull(ledger.begin("command", "payload"))
        r.volume.adjust(-1, 35, p.id, { true }) { ledger.finish("command", "observed34") }
        assertEquals("PENDING", ledger.begin("command", "payload")); r.settle()
        assertEquals("observed34", ledger.begin("command", "payload"))
        r.volume.adjust(-1, 35, p.id, { true }) { assertEquals("STALE_VOLUME", it) }
        assertEquals(listOf(34), r.writes)
    }
    @Test fun resetStopOrPlaybackChangeCannotReuseProof() {
        val r = Rig(); val p = r.verified(); r.writes.clear(); r.volume.reset()
        r.volume.adjust(-1, 35, p.id, { true }) { assertEquals("VOLUME_VERIFICATION_REQUIRED", it) }
        val s = Rig(); s.verified(); s.sample = s.sample.copy(ready = false); assertNull(s.volume.proof(s.sample))
        s.volume.close(); assertNull(s.volume.proof(s.sample)); assertTrue(r.writes.isEmpty())
    }
    @Test fun revokedAuthorizationAfterWriteNeverTriggersRestorationOrRetry() {
        val r = Rig(); val p = r.verified(); r.writes.clear(); var authorized = true
        r.volume.adjust(-1, 35, p.id, { authorized }) { assertEquals("AUTHORIZATION_DENIED", it) }
        authorized = false; r.settle()
        assertEquals(34, r.sample.current); assertEquals(listOf(34), r.writes); assertNull(r.volume.proof(r.sample))
    }
    @Test fun outputChangeDuringReadbackInvalidatesTheListeningCheck() {
        val r = Rig(); r.volume.begin("AMP15 phone out", r.sample) { assertEquals("VOLUME_PROFILE_CHANGED", it) }
        r.sample = r.sample.copy(key = "different-output"); r.settle()
        assertNull(r.volume.check); assertNull(r.volume.proof(r.sample)); assertEquals(listOf(34), r.writes)
    }
    @Test fun sameControllerReauthorizationCannotReviveOldVolumeWork() {
        val r = Rig(); val p = r.verified(); r.writes.clear()
        val authorization = AuthorizationSession(); val old = authorization.authorize("pc")
        r.volume.adjust(-1, 35, p.id, { authorization.isCurrent(old) }) { assertEquals("AUTHORIZATION_DENIED", it) }
        authorization.revoke("pc"); val replacement = authorization.authorize("pc")
        assertTrue(authorization.isCurrent(replacement)); assertFalse(authorization.isCurrent(old))
        r.settle(); assertNull(r.volume.proof(r.sample)); assertEquals(listOf(34), r.writes)
        r.volume.adjust(1, 34, p.id, { authorization.isCurrent(old) }) { assertEquals("VOLUME_VERIFICATION_REQUIRED", it) }
        assertEquals(listOf(34), r.writes)
    }
    @Test fun hardwareWheelOutsideConfirmedBandCannotBeUsedAsNewRemoteBaseline() {
        val r = Rig(); val p = r.verified(); r.writes.clear()
        for (level in listOf(33, 36)) {
            r.sample = r.sample.copy(current = level)
            assertNull(r.volume.proof(r.sample))
            r.volume.adjust(if (level == 33) 1 else -1, level, p.id, { true }) { assertEquals("VOLUME_VERIFICATION_REQUIRED", it) }
        }
        assertTrue(r.writes.isEmpty())
    }
    @Test fun newListeningCheckCannotTemporarilyExposeAnOlderBand() {
        val r = Rig(); r.verified(); r.sample = r.sample.copy(current = 36)
        r.volume.begin("AMP15 phone out", r.sample) { assertNull(it) }; r.settle()
        assertEquals(35, r.sample.current) // Back inside the old34–35 band, but not confirmed yet.
        assertNull(r.volume.proof(r.sample))
        val id = r.volume.check!!.id; r.volume.confirmDown(id)
        r.volume.returnStep(id) { assertNull(it) }; r.settle(); assertNull(r.volume.proof(r.sample))
        r.volume.confirmReturn(id); assertEquals(36, r.volume.proof(r.sample)!!.high)
    }
    @Test fun wheelRangeRequiresTwoDistinctObservedEndpointsAndEveryTapIsOneStep() {
        val r = Rig()
        r.volume.chooseCeiling("  Headset  ", r.sample)
        val id = r.volume.check!!.id
        assertNull(r.volume.proof(r.sample))
        for (low in listOf(-1, 36, 35, 29)) {
            assertTrue(runCatching { r.volume.confirmWheelRange(id, low) }.isFailure)
        }
        assertTrue(runCatching { r.volume.confirmDown(id) }.isFailure)
        r.sample = r.sample.copy(current = 30)
        r.volume.confirmWheelRange(id, 30)
        val p = r.volume.proof(r.sample)!!
        assertEquals("Headset", p.label)
        assertEquals(30..35, p.low..p.high)
        assertTrue(r.writes.isEmpty())
        r.volume.adjust(-1, 30, p.id, { true }) { assertEquals("VOLUME_AT_BOUNDARY", it) }
        for (value in 30..34) {
            r.volume.adjust(1, value, p.id, { true }) { assertNull(it) }
            r.settle()
        }
        r.volume.adjust(1, 35, p.id, { true }) { assertEquals("VOLUME_AT_BOUNDARY", it) }
        for (value in 35 downTo 31) {
            r.volume.adjust(-1, value, p.id, { true }) { assertNull(it) }
            r.settle()
        }
        assertEquals(listOf(31, 32, 33, 34, 35, 34, 33, 32, 31, 30), r.writes)
    }
    @Test fun staleOrInterruptedWheelCheckCannotUnlockVolume() {
        for (action in listOf("level", "ready", "key", "bounds", "cancel", "close", "stale")) {
            val r = Rig()
            val before = r.sample
            assertTrue(runCatching { r.volume.chooseCeiling("", before) }.isFailure)
            assertTrue(runCatching { r.volume.chooseCeiling("out", before.copy(current = 36)) }.isFailure)
            r.volume.chooseCeiling("wired", before)
            val id = r.volume.check!!.id
            r.sample = before.copy(current = 30)
            when (action) {
                "level" -> r.sample = r.sample.copy(current = 31)
                "ready" -> r.sample = r.sample.copy(ready = false)
                "key" -> r.sample = r.sample.copy(key = "other")
                "bounds" -> r.sample = r.sample.copy(maximum = 99)
                "cancel" -> r.volume.reset()
                "close" -> r.volume.close()
            }
            assertTrue(runCatching { r.volume.confirmWheelRange(if (action == "stale") "old" else id, 30) }.isFailure)
            assertNull(r.volume.proof(r.sample)); assertTrue(r.writes.isEmpty())
        }
    }
    @Test fun wheelCheckDoesNotRevivePriorProfileAndPeerCannotChooseAProfile() {
        val r = Rig(); val previous = r.verified(); r.writes.clear()
        r.volume.chooseCeiling("Current amp", r.sample)
        val id = r.volume.check!!.id
        r.volume.adjust(-1, 35, previous.id, { true }) { assertEquals("SOURCE_BUSY", it) }
        r.sample = r.sample.copy(current = 34)
        r.volume.confirmWheelRange(id, 34)
        r.volume.adjust(1, 34, previous.id, { true }) { assertEquals("VOLUME_PROFILE_CHANGED", it) }
        val proof = r.volume.proof(r.sample)!!
        r.sample = r.sample.copy(minimum = 1)
        r.volume.adjust(1, 34, proof.id, { true }) { assertEquals("VOLUME_VERIFICATION_REQUIRED", it) }
        assertTrue(r.writes.isEmpty())
    }
    @Test fun onlyOneKnownLocalPlayingSessionWithInactivePeersQualifies() {
        val target = true to 3
        assertFalse(volumeSessionReady(emptyList()))
        assertFalse(volumeSessionReady(listOf(false to 3)))
        assertFalse(volumeSessionReady(listOf(target, target)))
        assertFalse(volumeSessionReady(listOf(true to 2)))
        for (state in listOf(null, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 999)) {
            assertEquals(state in setOf(0, 1, 2, 7), volumeSessionReady(listOf(target, false to state)))
        }
    }
}
