package org.dx340.remote.host

import org.dx340.remote.sources.AppleLyrics.Display
import org.dx340.remote.sources.AppleLyrics.Panel
import org.dx340.remote.host.AppleLyricsReader.View
import org.junit.Assert.*
import org.junit.Test

class AppleLyricsReaderTest {
    private val mini = Panel("mini", null, false, null, emptyList(), null)
    private val expanded = Panel(null, "button", false, null, emptyList(), null, true)
    private val visible = expanded.copy(selected = true, container = "items", lines = listOf("a"))
    private val display = Display("test sample", null, true)
    private val tasks = ArrayDeque<Pair<Long, () -> Unit>>()
    private var now = 0L
    private var active = true
    private var launch = 0
    private var dismiss = 0
    private var first = 0
    private val presses = mutableListOf<String>()
    private val results = mutableListOf<Pair<Display?, String?>>()
    private fun reader(sample: (Int) -> View) = AppleLyricsReader({ now },
        { delay, fn -> tasks.addLast(delay to fn) }, { active }, { sample(first++) },
        { launch++ }, { _, action -> presses += action }, { dismiss++; true },
        { result, error -> results += result to error })
    private fun drain() {
        while (tasks.isNotEmpty()) {
            val (delay, fn) = tasks.removeFirst()
            now += delay
            assertTrue(now < 8000)
            fn()
        }
    }

    @Test fun eachActionOnceAndOnlyTwoMatchingFramesCanReturn() {
        reader {
            when (it) {
                0 -> error("UI_FOREGROUND_REQUIRED")
                1 -> error("UI_TREE_CHANGED")
                2, 3 -> View(6, mini, null)
                4, 5 -> View(6, expanded, null)
                6 -> View(6, visible, display.copy(text = "transient"))
                else -> View(6, visible, display)
            }
        }.start()
        drain()
        assertEquals(listOf("mini", "button"), presses)
        assertEquals(1, launch)
        assertEquals(1, dismiss)
        assertEquals(display to null, results.single())
        assertEquals(9, first)
    }
    @Test fun offlineButtonAndSelectionCanArriveAfterTwoSeconds() {
        reader {
            when {
                now < 2700 -> View(1, expanded.copy(lyrics = null), null)
                now < 5300 -> View(1, expanded, null)
                else -> View(1, visible, display)
            }
        }.start()
        drain()
        assertEquals(display to null, results.single())
        assertEquals(listOf("button"), presses)
        assertTrue(now < 6600)
    }

    @Test fun disabledPanelIsClosedIfWeOpenedIt() {
        reader { View(1, if (it == 0) mini else expanded.copy(lyrics = null), null) }.start()
        drain()
        assertEquals(listOf("mini"), presses)
        assertEquals(1, dismiss)
        assertEquals(null to "LYRICS_UNAVAILABLE", results.single())
    }
    @Test fun neverClosesAnAlreadyExpandedScreen() {
        reader { View(8, visible, display) }.start()
        drain()
        assertTrue(presses.isEmpty())
        assertEquals(0, dismiss)
        assertEquals(display to null, results.single())
    }
    @Test fun rejectChangedWindowAndDoNotClickAgain() {
        reader { View(it + 8, if (it == 0) mini else expanded, null) }.start()
        drain()
        assertEquals(listOf("mini"), presses)
        assertEquals(0, dismiss)
        assertEquals(null to "EXPIRED_ITEM", results.single())
    }
    @Test fun cancelledOrChangedTrackDropsQueuedText() {
        val request = reader { View(8, visible, display) }
        request.start()
        active = false
        drain()
        request.cancel("UI_BUSY")
        assertEquals(null to "EXPIRED_ITEM", results.single())
        assertEquals(1, first)
    }
    @Test fun freshReadOnTheNextSongWaitsForItsOwnMatchingFrames() {
        // Apple can keep one expanded window as the title and row type change.
        // The first request must expire and its last frame must not count.
        reader { View(8, visible, display) }.start()
        active = false
        drain()
        assertEquals(null to "EXPIRED_ITEM", results.single())
        active = true
        val wrapped = visible.copy(lines = List(6) { "row $it" })
        val current = Display((0..5).joinToString("\n") { "Example $it" }, null, true)
        reader {
            when (it) {
                1 -> View(8, null, null) // Header still refers to the previous song.
                2 -> View(8, wrapped, null)
                else -> View(8, wrapped, current)
            }
        }.start()
        drain()
        assertEquals(5, first)
        assertEquals(2, results.size)
        assertEquals(current to null, results.last())
        assertTrue(presses.isEmpty())
        assertEquals(0, dismiss)
    }
    @Test fun interruptionBreaksConsecutiveReadProof() {
        reader {
            when (it) {
                0, 2 -> View(8, visible, display)
                1 -> error("UI_TREE_CHANGED")
                else -> View(8, null, null)
            }
        }.start()
        drain()
        assertEquals(null to "LYRICS_UNAVAILABLE", results.single())
    }
    @Test fun retainedPanelWithoutStableTextTimesOutAndNeverRetries() {
        reader { View(8, if (it == 0) expanded else visible,
            if (it == 0) null else display.copy(text = "sample $it")) }.start()
        drain()
        assertEquals(listOf("button"), presses)
        assertEquals(0, dismiss)
        assertEquals(null to "LYRICS_UNAVAILABLE", results.single())
    }
}
