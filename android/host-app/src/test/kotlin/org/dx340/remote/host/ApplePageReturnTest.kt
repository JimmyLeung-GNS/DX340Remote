package org.dx340.remote.host

import org.dx340.remote.host.ApplePageReturn.Window
import org.junit.Assert.*
import org.junit.Test

class ApplePageReturnTest {
    private var time = 0L
    private var issue: String? = null
    private var permitted = true
    private var window = Window.MISSING
    private var launches = 0
    private val queue = ArrayDeque<() -> Unit>()
    private val results = mutableListOf<String?>()
    private val op = ApplePageReturn({ time }, { ms, task -> queue.add { time += ms; task() } },
        { issue }, { window }, { permitted }, { launches++ }, { results.add(it) })
    private fun tick() = queue.removeFirst().invoke()
    private fun drain() { while (queue.isNotEmpty()) { assertTrue(time <= 2000); tick() } }

    private fun wakingPlaylist() = ApplePageReturn({ time }, { ms, task -> queue.add { time += ms; task() } },
        { issue }, { window }, { permitted }, { launches++ }, { results.add(it) }, settlePlaylist = true)

    @Test fun wakingPlaylistKeepsTheOriginalWindowFocusedBeforeReadingControls() {
        window = Window.READY
        wakingPlaylist().start()
        assertTrue(results.isEmpty())
        tick()
        assertEquals(250, time)
        assertEquals(listOf<String?>(null), results)
        assertEquals(0, launches)
    }

    @Test fun noRelaunchOrValidationWhenPlaylistLosesFocusOrPermission() {
        for (changed in Window.entries - Window.READY) {
            window = Window.READY
            results.clear()
            wakingPlaylist().start()
            window = changed
            drain()
            assertEquals(1, results.size)
            assertNotNull(results.single())
            assertEquals(0, launches)
        }
        window = Window.READY
        results.clear()
        wakingPlaylist().start()
        issue = "AUTHORIZATION_DENIED"
        drain()
        assertEquals(listOf("AUTHORIZATION_DENIED"), results)
    }

    @Test fun cancelledOrLatePlaylistWaitCannotSucceedOrRepeat() {
        window = Window.READY
        val first = wakingPlaylist()
        first.start()
        first.cancel("STALE_LIBRARY")
        drain()
        assertEquals(listOf("STALE_LIBRARY"), results)
        results.clear()
        wakingPlaylist().start()
        time += 2000
        tick()
        assertEquals(listOf("UI_FOREGROUND_REQUIRED"), results)
    }

    @Test fun returnsOnceBeforeValidation() {
        op.start()
        repeat(3) { tick() }
        window = Window.OBSCURED
        tick()
        assertTrue(results.isEmpty())
        window = Window.READY
        drain()
        assertEquals(1, launches)
        assertEquals(listOf<String?>(null), results)
    }
    @Test fun waitForWakeWindowToFinishBeforeFirstLaunch() {
        window = Window.TRANSITION
        op.start()
        tick()
        assertEquals(0, launches)
        window = Window.MISSING
        tick()
        window = Window.TRANSITION
        tick()
        window = Window.READY
        drain()
        assertEquals(1, launches)
        assertEquals(listOf<String?>(null), results)
    }
    @Test fun unknownFocusCannotLaunch() {
        window = Window.TRANSITION
        op.start()
        drain()
        assertEquals(0, launches)
        assertEquals(listOf("UI_FOREGROUND_REQUIRED"), results)
    }
    @Test fun currentPageNeedsNoLaunchPermission() {
        window = Window.READY
        permitted = false
        op.start()
        assertEquals(0, launches)
        assertEquals(listOf<String?>(null), results)
    }
    @Test fun noNewWindowOrRetry() {
        op.start()
        window = Window.CHANGED
        drain()
        assertEquals(1, launches)
        assertEquals(listOf("STALE_LIBRARY"), results)
    }
    @Test fun boundedStartupNeverRelaunches() {
        op.start()
        drain()
        assertEquals(2000L, time)
        assertEquals(1, launches)
        assertEquals(listOf("UI_FOREGROUND_REQUIRED"), results)
    }
    @Test fun optOutBlocksLaunch() {
        permitted = false
        op.start()
        assertEquals(0, launches)
        assertEquals(listOf("UI_FOREGROUND_REQUIRED"), results)
    }
    @Test fun revocationDuringLaunchBlocksSuccess() {
        op.start()
        permitted = false
        window = Window.READY
        drain()
        assertEquals(listOf("UI_ACTION_INTERRUPTED"), results)
    }
    @Test fun foregroundLossDuringValidationDoesNotLaunch() {
        window = Window.OBSCURED
        op.start()
        window = Window.MISSING
        drain()
        assertEquals(0, launches)
        assertEquals(listOf("UI_ACTION_INTERRUPTED"), results)
    }
    @Test fun interruptedWaitDoesNotCompleteTwice() {
        op.start()
        op.cancel("STALE_LIBRARY")
        window = Window.READY
        drain()
        assertEquals(listOf("STALE_LIBRARY"), results)
    }
    @Test fun invalidBeforeStartupCannotWakeOrLaunch() {
        issue = "STALE_LIBRARY"
        op.start()
        assertEquals(0, launches)
        assertEquals(listOf("STALE_LIBRARY"), results)
    }
    @Test fun controllerLossDuringLaunchDropsPendingSelection() {
        op.start()
        issue = "AUTHORIZATION_DENIED"
        window = Window.READY
        drain()
        assertEquals(listOf("AUTHORIZATION_DENIED"), results)
    }
}
