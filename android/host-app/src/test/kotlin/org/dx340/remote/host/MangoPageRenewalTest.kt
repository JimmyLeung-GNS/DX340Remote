package org.dx340.remote.host

import org.dx340.remote.sources.ParsedMangoUi
import org.dx340.remote.sources.UiRow
import org.junit.Assert.*
import org.junit.Test

class MangoPageRenewalTest {
    private val expected = ParsedMangoUi("Music / A", "internal", listOf(
        UiRow("0.1", "Starting.flac", "Audio", true, false),
        UiRow("0.2", "Ending.flac", "Audio", true, false)
    ), "back", "root", "forward", "signature")
    private var page = expected
    private var window = 2
    private var tick = 0L
    private var reads = 0
    private var active = true
    private var afterRead = {}
    private val callbacks = ArrayDeque<Pair<Long, () -> Unit>>()
    private val published = mutableListOf<ParsedMangoUi?>()
    private val check = MangoPageRenewal(2, expected, { tick }, { delay, task -> callbacks.add(delay to task) },
        { active }, { reads++; afterRead(); page },
        { value, id, before -> id == window && value == before }, { published.add(it) })
    private fun step() {
        val (delay, task) = callbacks.removeFirst()
        tick += delay
        task()
    }

    @Test fun twoIndependentFreshReadsBeforePublishingSamePage() {
        check.start()
        step()
        assertTrue(published.isEmpty())
        page = expected.copy()
        step()
        assertEquals(700, tick)
        assertSame(page, published.single())
        assertEquals(2, reads)
        assertTrue(callbacks.isEmpty())
    }

    @Test fun changedOrderOrLabelsFailEvenWithMatchingSignature() {
        check.start()
        step()
        page = expected.copy(rows = expected.rows.reversed())
        step()
        assertNull(published.single())
    }

    @Test fun differentForegroundWindowCannotInheritAFrame() {
        check.start()
        window++
        step()
        assertNull(published.single())
        assertTrue(callbacks.isEmpty())
    }

    @Test fun lateReadOrRevokedAccessWhileReadingCannotPublish() {
        check.start()
        step()
        afterRead = { active = false }
        step()
        assertNull(published.single())
    }

    @Test fun cancellationRaceDoesNotPublishOrReadTwice() {
        check.start()
        step()
        check.cancel()
        step()
        check.cancel()
        assertNull(published.single())
        assertEquals(1, reads)
    }

    @Test fun missingWindowIsSafe() {
        check.start()
        afterRead = { error("UI_SCREEN_UNLOCK_REQUIRED") }
        step()
        assertNull(published.single())
    }

    @Test fun oneRedrawDuringConfirmationRequiresTwoNewObservations() {
        check.start()
        step()
        afterRead = { error("UI_TREE_CHANGED") }
        step()
        afterRead = {}
        step()
        assertTrue(published.isEmpty())
        step()
        assertEquals(4, reads)
        assertEquals(1330, tick)
        assertSame(page, published.single())
    }

    @Test fun repeatedUnstableSnapshotsCannotExtendTheAttempt() {
        check.start()
        afterRead = { error("UI_TREE_CHANGED") }
        step()
        step()
        assertEquals(2, reads)
        assertNull(published.single())
        assertTrue(callbacks.isEmpty())
    }

    @Test fun revocationWhileWaitingForRedrawStopsBeforeAnotherRead() {
        check.start()
        afterRead = { error("UI_TREE_CHANGED") }
        step()
        active = false
        step()
        assertEquals(1, reads)
        assertNull(published.single())
    }

    @Test fun aDeferredRedrawCannotExtendTheTotalDeadline() {
        check.start()
        tick = 2200
        afterRead = { error("UI_TREE_CHANGED") }
        step()
        assertNull(published.single())
        assertTrue(callbacks.isEmpty())
    }

    @Test fun earlyTimerWaitsForTheMinimumGapWithoutAnExtraRead() {
        check.start()
        step()
        tick--
        step()
        assertEquals(1, reads)
        assertTrue(published.isEmpty())
        step()
        assertEquals(701, tick)
        assertSame(page, published.single())
    }

    @Test fun repeatedEarlyCallbacksCannotLoop() {
        check.start()
        tick = 249
        callbacks.removeFirst().second()
        callbacks.removeFirst().second()
        assertEquals(0, reads)
        assertTrue(callbacks.isEmpty())
        assertNull(published.single())
    }

    @Test fun stalledCallbackExpiresThePage() {
        check.start()
        tick = 5_000
        step()
        assertNull(published.single())
        assertEquals(0, reads)
    }
}
