package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class HostTransportBackoffTest {
    private val recovery = HostTransportBackoff()
    private fun delay(now: Long, enabled: Boolean = true, permission: Boolean = true, on: Boolean = true) =
        recovery.delayMs(now, enabled, permission, on)

    private fun burst() {
        assertEquals(500L, delay(0))
        assertTrue(recovery.request(500, true, true, true))
        assertEquals(500L, delay(14000))
        assertTrue(recovery.request(14500, true, true, true))
    }

    @Test fun thirdAttemptWaitsUntilTheOldestActualRestartLeavesTheWindow() {
        burst()
        assertEquals(30500L, delay(30000))
        assertFalse(recovery.request(60499, true, true, true))
        assertTrue(recovery.request(60500, true, true, true))
        assertNull(delay(61000))
        // Even with room in the rolling minute, repeated failures cannot loop.
        assertNull(delay(77000))
        assertFalse(recovery.request(79000, true, true, true))
        assertEquals(500L, delay(120500))
        assertTrue(recovery.request(121000, true, true, true))
    }

    @Test fun interruptedWaitDoesNotSpendAnAttemptOrStartWithStaleAccess() {
        burst()
        for (state in listOf(Triple(false,true,true), Triple(true,false,true), Triple(true,true,false))) {
            assertNull(delay(30000, state.first, state.second, state.third))
            assertFalse(recovery.request(60500, state.first, state.second, state.third))
        }
        assertEquals(30500L, delay(30000))
        assertEquals(500L, delay(60400))
        assertTrue(recovery.request(60900, true, true, true))
    }

    @Test fun consecutiveFailuresCannotCauseALongRunningLoopEvenAcrossWindows() {
        for (t in listOf(0L, 33500L, 67000L)) {
            assertEquals(500L, delay(t))
            assertTrue(recovery.request(t + 500L, true, true, true))
        }
        assertNull(delay(102000))
        assertFalse(recovery.request(102500, true, true, true))
        recovery.explicitRestart()
        assertEquals(500L, delay(102500))
        assertTrue(recovery.request(103000, true, true, true))
    }

    @Test fun visibleReturnAfterExhaustionAdmitsOneMoreAttemptWithinTheSameLimit() {
        burst()
        assertEquals(30500L, delay(30000))
        assertTrue(recovery.request(60500, true, true, true))
        assertNull(delay(61000))
        assertNull(recovery.delayMs(61000, false, true, true, reopened = true))
        assertNull(recovery.delayMs(61000, true, false, true, reopened = true))
        assertNull(recovery.delayMs(61000, true, true, false, reopened = true))
        assertNull(delay(61000))
        assertEquals(13500L, recovery.delayMs(61000, true, true, true, reopened = true))
        assertFalse(recovery.request(74499, true, true, true))
        assertTrue(recovery.request(74500, true, true, true))
        assertNull(delay(80500))
    }

    @Test fun deviceSleepWhileWaitingDoesNotRenewTheBurst() {
        burst()
        assertEquals(30500L, delay(30000))
        assertTrue(recovery.request(130000, true, true, true))
        assertNull(delay(130100))
        assertFalse(recovery.request(190100, true, true, true))
        assertEquals(500L, delay(190100))
    }

    @Test fun regressedClockAndRollingCapAreRespected() {
        burst()
        assertNull(delay(-1))
        assertNull(delay(13000))
        assertEquals(46000L, delay(14500))
        assertFalse(recovery.request(14500, true, true, true))
        // A different failure after a healthy minute starts a new burst.
        assertEquals(500L, delay(85000))
        assertTrue(recovery.request(85500, true, true, true))
        assertEquals(500L, delay(85501))
        assertTrue(recovery.request(86001, true, true, true))
        assertEquals(59498L, delay(86002))
    }
}
