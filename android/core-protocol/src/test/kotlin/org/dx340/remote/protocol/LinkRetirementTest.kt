package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class LinkRetirementTest {
    private class Timer {
        val tasks = mutableListOf<() -> Unit>()
        val delays = mutableListOf<Long>()
        val cancelled = mutableSetOf<Int>()
        fun schedule(delay: Long, action: () -> Unit): () -> Unit {
            delays += delay
            val index = tasks.size; tasks += action
            return { cancelled += index }
        }
    }
    @Test fun callbackClosesBeforeReplacementAndCancelsDeadline() {
        val timer = Timer(); val state = LinkRetirement<Any>(timer::schedule); val link = Any(); val events = mutableListOf<String>()
        state.retire(link, { events += "disconnect" }, { events += "close:$it" })
        state.whenIdle { events += "connect" }
        assertEquals(listOf(2_000L), timer.delays)
        assertEquals(listOf("disconnect"), events)
        assertTrue(state.disconnected(link))
        assertEquals(listOf("disconnect", "close:disconnected", "connect"), events)
        assertTrue(0 in timer.cancelled)
        timer.tasks[0](); assertEquals(3, events.size)
    }
    @Test fun missingCallbackIsBoundedAndLateOldCallbackCannotCloseReplacement() {
        val timer = Timer(); val state = LinkRetirement<Any>(timer::schedule); val old = Any(); val next = Any(); val closed = mutableListOf<String>()
        state.retire(old, {}, { closed += "old:$it" })
        state.whenIdle { state.retire(next, {}, { closed += "next:$it" }) }
        timer.tasks[0]()
        assertEquals(listOf("old:deadline"), closed)
        assertFalse(state.disconnected(old)); timer.tasks[0]()
        assertTrue(state.contains(next)); assertEquals(1, closed.size)
        state.disconnected(next); assertEquals(listOf("old:deadline", "next:disconnected"), closed)
    }
    @Test fun userCancelPreventsQueuedReconnectButStillReleasesOldClient() {
        val timer = Timer(); val state = LinkRetirement<Any>(timer::schedule); val link = Any(); val events = mutableListOf<String>()
        state.retire(link, {}, { events += "closed" }); state.whenIdle { events += "connect" }
        state.cancelWaiting(); timer.tasks[0]()
        assertEquals(listOf("closed"), events)
    }
    @Test fun onlyLatestExplicitConnectionChoiceStartsAfterCleanup() {
        val timer = Timer(); val state = LinkRetirement<Any>(timer::schedule); val link = Any(); val events = mutableListOf<String>()
        state.retire(link, {}, {}); state.whenIdle { events += "obsolete" }; state.whenIdle { events += "latest" }
        state.disconnected(link); assertEquals(listOf("latest"), events)
    }
    @Test fun stalledReplacementWaitsOnlyForItsOwnReleasedLink() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val old = Any()
        var closed = false
        var opened = 0
        state.retire(old, {}, { closed = true }, pause = LinkRetirement.Pause.DISCOVERY)
        assertEquals(LinkRetirement.Pause.DISCOVERY, state.pause)
        assertFalse(state.linkReleased { true })
        state.disconnected(old)
        state.whenIdle { opened++ }
        assertTrue(closed)
        assertEquals(0, opened)
        assertFalse(state.linkReleased { it !== old })
        assertTrue(state.linkReleased { it === old })
        assertEquals(LinkRetirement.Pause.NONE, state.pause)
        timer.tasks.forEach { it() }
        assertEquals(1, opened)
    }

    @Test fun missingReleaseAfterDiscoveryHasABoundAndHonorsCancellation() {
        for (cancel in listOf(true, false)) {
            val timer = Timer()
            val state = LinkRetirement<Any>(timer::schedule)
            var opened = 0
            state.retire(Any(), {}, {}, pause = LinkRetirement.Pause.DISCOVERY)
            timer.tasks[0]()
            assertEquals(listOf(2_000L, 4_500L), timer.delays)
            state.whenIdle { opened++ }
            if (cancel) state.cancelWaiting()
            timer.tasks[1]()
            assertEquals(if (cancel) 0 else 1, opened)
            assertFalse(state.awaitingRelease)
        }
    }

    @Test fun timedOutWriteClosesPromptlyButWaitsBeforeReopening() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val link = Any()
        val events = mutableListOf<String>()
        assertFalse(state.awaitingRelease)
        state.retire(link, {}, { events += "close:$it" }, pause = LinkRetirement.Pause.WRITE)
        assertTrue(state.awaitingRelease)
        state.whenIdle { events += "connect" }
        assertEquals(listOf(2_000L), timer.delays)
        assertTrue(state.disconnected(link))
        assertEquals(listOf("close:disconnected"), events)
        assertFalse(state.contains(link))
        assertTrue(state.awaitingRelease)
        assertFalse(state.disconnected(link))
        assertEquals(listOf(2_000L, 7_500L), timer.delays)
        timer.tasks[0]()
        assertEquals(1, events.size)
        timer.tasks[1]()
        assertFalse(state.awaitingRelease)
        timer.tasks[1]()
        assertEquals(listOf("close:disconnected", "connect"), events)
    }

    @Test fun callbackDeadlineStillAllowsAnIdleIntervalAndCancellation() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val link = Any()
        val events = mutableListOf<String>()
        state.retire(link, {}, { events += it }, pause = LinkRetirement.Pause.WRITE)
        timer.tasks[0]()
        state.whenIdle { events += "cancelled" }
        assertEquals(listOf("deadline"), events)
        assertFalse(state.disconnected(link))
        state.cancelWaiting()
        timer.tasks[1]()
        state.whenIdle { events += "manual" }
        assertEquals(listOf("deadline", "manual"), events)
    }

    @Test fun oldTimerCannotReleaseANewerWaitOrOverrideTheLatestChoice() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val events = mutableListOf<String>()
        repeat(2) { index ->
            val link = Any()
            state.retire(link, {}, {}, pause = LinkRetirement.Pause.WRITE)
            assertTrue(state.disconnected(link))
            state.whenIdle { events += "obsolete" }
            state.whenIdle { events += "connect$index" }
            if (index > 0) timer.tasks[1]()
            assertEquals(index, events.size)
            timer.tasks[2 * index + 1]()
        }
        assertEquals(listOf("connect0", "connect1"), events)
    }

    @Test fun cleanDisconnectStillOpensWithoutExtraDelayAfterTimedOutWrite() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val events = mutableListOf<String>()
        val first = Any()
        state.retire(first, {}, { events += "closed" }, pause = LinkRetirement.Pause.WRITE)
        state.disconnected(first)
        timer.tasks[1]()
        val second = Any()
        state.retire(second, {}, { events += "second" })
        assertFalse(state.awaitingRelease)
        state.whenIdle { events += "return" }
        assertTrue(state.disconnected(second))
        assertEquals(listOf("closed", "second", "return"), events)
        assertEquals(listOf(2_000L, 7_500L, 2_000L), timer.delays)
    }

    @Test fun matchingLinkDownShortensOnlyTheWaitAfterClose() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val old = Any()
        val other = Any()
        val events = mutableListOf<String>()
        state.retire(old, {}, { events += "close" }, pause = LinkRetirement.Pause.WRITE)
        state.whenIdle { events += "connect" }
        assertFalse(state.linkReleased { it === old })
        state.disconnected(old)
        assertFalse(state.linkReleased { it === other })
        assertEquals(listOf("close"), events)
        assertTrue(state.linkReleased { it === old })
        assertTrue(1 in timer.cancelled)
        assertFalse(state.awaitingRelease)
        assertFalse(state.linkReleased { true })
        timer.tasks[1]()
        assertEquals(listOf("close", "connect"), events)
    }

    @Test fun cancellingDuringTheWaitCannotBeUndoneByLinkDownOrTimer() {
        val timer = Timer()
        val state = LinkRetirement<Any>(timer::schedule)
        val old = Any()
        state.retire(old, {}, {}, pause = LinkRetirement.Pause.WRITE)
        state.disconnected(old)
        state.whenIdle { fail("automatic connection was cancelled") }
        state.cancelWaiting()
        assertTrue(state.linkReleased { it === old })
        var opened = false
        state.whenIdle { opened = true }
        assertTrue(opened)
        timer.tasks[1]()
        assertFalse(state.linkReleased { true })
    }

    @Test fun disconnectFailureReleasesImmediatelyAndCallbackIdentityIsExact() {
        val timer = Timer(); val state = LinkRetirement<Any>(timer::schedule); val events = mutableListOf<String>()
        val first = String(charArrayOf('x')); val equalButDifferent = String(charArrayOf('x'))
        state.retire(first, {}, { events += it }); assertFalse(state.disconnected(equalButDifferent)); state.disconnected(first)
        state.retire(Any(), { throw IllegalStateException("radio unavailable") }, { events += it })
        state.whenIdle { events += "idle" }
        assertEquals(listOf("disconnected", "disconnect_failed", "idle"), events)
    }
}
