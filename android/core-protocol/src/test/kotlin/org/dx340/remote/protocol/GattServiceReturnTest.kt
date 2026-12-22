package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class GattServiceReturnTest {
    private var tick = 500L
    private val tasks = ArrayDeque<Pair<Long, () -> Unit>>()
    private val policy = GattServiceReturn({ tick }) { delay, task -> tasks.addLast(delay to task) }
    private var valid = true
    private var discoveries = 0
    private var failed = 0
    private fun missing() = policy.missing({ valid }, { discoveries++ }, { failed++ })
    private fun fire() {
        val (delay, task) = tasks.removeFirst()
        tick += delay
        task()
    }

    @Test fun ordinaryDiscoveryApprovalAndUnverifiedLinksCannotWait() {
        assertFalse(missing())
        policy.changed(false)
        assertFalse(missing())
        assertTrue(tasks.isEmpty())
    }

    @Test fun onlyAnUnresolvedChangeOnAnApprovedLinkNeedsASavedSearch() {
        assertFalse(policy.awaitingReplacement)
        policy.changed(false)
        assertFalse(policy.awaitingReplacement)
        policy.changed(true)
        policy.changed(false) // successive events before the discovery callback
        assertTrue(policy.awaitingReplacement)
        assertTrue(missing())
        policy.clear()
        fire()
        assertFalse(policy.awaitingReplacement)
        assertEquals(0, discoveries)
        assertEquals(0, failed)
    }

    @Test fun missingDiscoveryCallbackOnReplacementConsumesOneEarlyDeadline() {
        policy.watchReplacement { failed++ }
        assertEquals(3_000L, tasks.first().first)
        val expire = tasks.first().second
        fire()
        expire()
        assertEquals(1, failed)
        assertFalse(policy.awaitingReplacement)
    }

    @Test fun progressOrCancellationRetiresTheEarlyDeadline() {
        policy.watchReplacement { fail("already discovered or cancelled") }
        policy.clear()
        policy.watchReplacement { fail("new service event owns the discovery") }
        policy.changed(false)
        fire()
        fire()
        assertFalse(policy.awaitingReplacement)
    }

    @Test fun previousReplacementTimerCannotCloseANewConnection() {
        policy.watchReplacement { fail("retired client") }
        policy.clear()
        policy.watchReplacement { failed++ }
        fire()
        assertEquals(0, failed)
        fire()
        assertEquals(1, failed)
    }

    @Test fun twoProbesThenOrdinaryRecoveryWithoutResettingBudget() {
        policy.changed(true)
        assertTrue(missing())
        fire()
        assertEquals(1150L, tick)
        policy.changed(false)
        assertTrue(missing())
        fire()
        assertEquals(2450L, tick)
        policy.changed(true)
        assertFalse(missing())
        assertEquals(2, discoveries)
        assertEquals(0, failed)
    }

    @Test fun serviceAddedWhileWaitingSupersedesTimerAndPreservesRemainingBudget() {
        policy.changed(true)
        assertTrue(missing())
        policy.changed(false)
        assertTrue(missing())
        fire()
        assertEquals(0, discoveries)
        fire()
        assertEquals(1, discoveries)
        assertFalse(missing())
    }

    @Test fun disconnectThenAnotherPlayerDoesNotInheritAnOldWait() {
        policy.changed(true)
        assertTrue(missing())
        policy.clear()
        assertFalse(missing())
        policy.changed(true)
        assertTrue(missing())
        fire()
        assertEquals(0, discoveries)
        assertEquals(0, failed)
        fire()
        assertEquals(1, discoveries)
    }

    @Test fun bondLossOrAnotherPendingOperationPreventsProbing() {
        policy.changed(true)
        valid = false
        assertFalse(missing())
        valid = true
        assertTrue(missing())
        valid = false
        fire()
        assertEquals(1, failed)
        assertEquals(0, discoveries)
    }

    @Test fun slowCallbackCannotStartFreshWorkOrProlongTheDeadline() {
        policy.changed(true)
        assertTrue(missing())
        tick += 2500
        fire()
        assertEquals(1, failed)
        assertEquals(0, discoveries)
        policy.changed(true)
        assertFalse(missing())
    }

    @Test fun successfulDiscoveryOrCancellationRetiresLateCallbacks() {
        policy.changed(true)
        assertTrue(missing())
        policy.clear()
        valid = false
        fire()
        assertEquals(0, discoveries)
        assertEquals(0, failed)
    }

    @Test fun noSecondDiscoveryCanOverlapAServiceAddedNotification() {
        val gate = GattProcedureGate()
        val discover = {
            assertTrue(gate.begin(GattProcedureGate.Operation.DISCOVER))
            discoveries++
        }
        policy.changed(true)
        assertTrue(policy.missing({ !gate.busy }, { discover() }, { failed++ }))
        policy.changed(false)
        if (gate.changed()) discover()
        fire()
        assertTrue(gate.busy)
        assertEquals(1, discoveries)
        assertEquals(0, failed)
        assertEquals(GattProcedureGate.Completion.CONTINUE, gate.complete(GattProcedureGate.Operation.DISCOVER))
    }
}
