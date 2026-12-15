package org.dx340.remote.protocol

import org.dx340.remote.protocol.PlayerLinkRecovery.Step
import org.junit.Assert.*
import org.junit.Test

class PlayerLinkRecoveryTest {
    @Test fun freshSetupKeepsTimeToPairAndDoesNotRepeatSystemPrompts() {
        val recovery = PlayerLinkRecovery()
        recovery.begin(false)
        assertEquals(30_000L, recovery.setupTimeoutMs)
        assertEquals(Step.STOP, recovery.afterLoss(true))
        recovery.authorized()
        assertEquals(8_000L, recovery.setupTimeoutMs)
        assertEquals(Step.DIRECT, recovery.afterLoss(true))
    }

    @Test fun lostAuthorizedLinkTriesDirectThenOneScanAndOneFinalAttempt() {
        val recovery = PlayerLinkRecovery()
        recovery.authorized()
        assertEquals(listOf(Step.DIRECT, Step.FIND_SAVED, Step.FINAL, Step.WAIT, Step.STOP, Step.STOP),
            List(6) { recovery.afterLoss(true) })
        recovery.authorized()
        assertEquals(Step.DIRECT, recovery.afterLoss(true))
    }

    @Test fun unavailableSavedPlayerCannotLoopOrRetryAfterBondRemoval() {
        val recovery = PlayerLinkRecovery()
        recovery.begin(true)
        assertEquals(Step.FIND_SAVED, recovery.afterLoss(true))
        assertEquals(Step.FINAL, recovery.afterLoss(true))
        assertEquals(Step.STOP, recovery.afterLoss(true))
        recovery.authorized()
        assertEquals(Step.STOP, recovery.afterLoss(false))
        assertEquals(Step.STOP, recovery.afterLoss(true))
    }

    @Test fun foregroundResumeRequiresIntentAndExactIdleApprovedBond() {
        for (phase in listOf("idle", "failed", "waiting")) {
            assertTrue(PlayerLinkRecovery.canResume(true, phase, "A", "A"))
            assertFalse(PlayerLinkRecovery.canResume(false, phase, "A", "A"))
            assertFalse(PlayerLinkRecovery.canResume(true, phase, "A", "B"))
            assertFalse(PlayerLinkRecovery.canResume(true, phase, null, null))
            assertFalse(PlayerLinkRecovery.canResume(true, phase, "A", null))
        }
        for (phase in listOf("searching", "choosing", "approval", "busy", "connecting", "retrying", "connected"))
            assertFalse(PlayerLinkRecovery.canResume(true, phase, "A", "A"))
    }
}
