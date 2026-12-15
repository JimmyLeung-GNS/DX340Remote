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

    @Test fun lostAuthorizedLinkUsesOneBoundedWaitAndCanRetireAStalledWaiter() {
        val recovery = PlayerLinkRecovery()
        recovery.authorized()
        assertEquals(listOf(Step.DIRECT, Step.FIND_SAVED, Step.FINAL, Step.WAIT, Step.LAST_DIRECT, Step.STOP, Step.STOP),
            List(7) { recovery.afterLoss(true) })
        recovery.authorized()
        assertEquals(Step.DIRECT, recovery.afterLoss(true))
    }

    @Test fun aResumedBondCanWaitForCompanionButCanBeCancelledAtAnyStep() {
        val steps = listOf(Step.FIND_SAVED, Step.FINAL, Step.WAIT, Step.LAST_DIRECT, Step.STOP)
        for (count in 0..steps.size) {
            val recovery = PlayerLinkRecovery()
            recovery.begin(true, resume = true)
            assertEquals(steps.take(count), List(count) { recovery.afterLoss(true) })
            recovery.begin(false, resume = true)
            assertEquals(Step.STOP, recovery.afterLoss(true))
            assertEquals(Step.STOP, recovery.afterLoss(false))
        }
        assertEquals(60_000L, PlayerLinkRecovery.WAIT_MS)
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
