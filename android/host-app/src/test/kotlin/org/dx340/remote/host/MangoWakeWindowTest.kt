package org.dx340.remote.host

import org.dx340.remote.host.MangoWakeWindow.Sample
import org.dx340.remote.host.MangoWakeWindow.State
import org.junit.Assert.*
import org.junit.Test

class MangoWakeWindowTest {
    private var time = 2300L
    private var issue: String? = null
    private var current = Sample(State.LEAVING_WAKE)
    private val queue = ArrayDeque<() -> Unit>()
    private val results = mutableListOf<String?>()
    private var reads = 0
    private var onRead = {}
    private val op = MangoWakeWindow({ time }, { ms, task -> queue.add { time += ms; task() } },
        { issue }, { reads++; onRead(); current }, { results.add(it) })
    private fun tick(sample: Sample) {
        current = sample
        queue.removeFirst().invoke()
    }

    @Test fun onlyTwoConsecutiveUnobscuredViewsOfTheSameWindowAreReady() {
        op.start()
        tick(Sample(State.BLOCKED, 3))
        tick(Sample(State.MANGO, 3))
        tick(Sample(State.BLOCKED, 3))
        tick(Sample(State.MANGO, 3))
        assertTrue(results.isEmpty())
        tick(Sample(State.MANGO, 3))
        assertNull(results.single())
        assertEquals(6, reads)
        assertTrue(queue.isEmpty())
    }

    @Test fun leaveLaunchToTheExistingNavigatorIfMangoWasNotVisible() {
        op.start()
        tick(Sample(State.OTHER, 2))
        assertNull(results.single())
        assertTrue(queue.isEmpty())
    }

    @Test fun evenAnUnobscuredReplacementWindowCannotContinue() {
        current = Sample(State.MANGO, 8)
        op.start()
        tick(Sample(State.MANGO, 9))
        assertEquals("UI_ACTION_INTERRUPTED", results.single())
        assertTrue(queue.isEmpty())
    }

    @Test fun focusLossCannotBringMangoOnTopOfAnotherApp() {
        current = Sample(State.BLOCKED, 4)
        op.start()
        tick(Sample(State.OTHER, 2))
        assertEquals("UI_ACTION_INTERRUPTED", results.single())
    }

    @Test fun noWaitBeyondOneShortWindowEvenWhenTheSameDialogRemains() {
        current = Sample(State.BLOCKED, 5)
        op.start()
        repeat(9) { tick(current) }
        assertEquals("UI_UNEXPECTED_SCREEN", results.single())
        assertEquals(9, reads)
        assertTrue(queue.isEmpty())
    }

    @Test fun cancellationAndAlreadyScheduledWorkFinishOnlyOnce() {
        op.start()
        op.cancel("STALE_LIBRARY")
        tick(Sample(State.MANGO, 3))
        assertEquals("STALE_LIBRARY", results.single())
        assertEquals(1, reads)
    }

    @Test fun leaseLossDuringTheFinalReadWins() {
        current = Sample(State.MANGO, 3)
        op.start()
        onRead = { issue = "AUTHORIZATION_DENIED" }
        tick(current)
        assertEquals(issue, results.single())
    }

    @Test fun expiredWindowCannotBeUsedAfterSlowRead() {
        current = Sample(State.MANGO, 3)
        op.start()
        onRead = { time += 1200 }
        tick(current)
        assertEquals("UI_UNEXPECTED_SCREEN", results.single())
    }

    @Test fun readinessFailureStopsBeforeReading() {
        issue = "UI_SCREEN_UNLOCK_REQUIRED"
        op.start()
        assertEquals(issue, results.single())
        assertEquals(0, reads)
    }

    @Test fun frameworkExceptionNeverAllowsAnAction() {
        onRead = { error("Window gone") }
        op.start()
        assertEquals("UI_UNEXPECTED_SCREEN", results.single())
        assertTrue(queue.isEmpty())
    }
}
