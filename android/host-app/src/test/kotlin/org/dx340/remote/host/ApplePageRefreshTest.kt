package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiPostDispatchCheck
import org.junit.Assert.*
import org.junit.Test

class ApplePageRefreshTest {
    private val prefix = "com.apple.android.music:id/"
    private val compose = "androidx.compose.ui.platform.ComposeView"
    private val group = "android.view.ViewGroup"

    private fun album(playing: Boolean, hidden: Set<Int> = if (playing) setOf(2) else emptySet()): List<UiNode> {
        val content = if (playing) "0.3" else "0.1"
        val list = "$content.0.0.0"
        val layout = mutableListOf(
            UiNode("0.0", "0", prefix + "dialogs_host", className = compose),
            UiNode(content, "0", className = compose),
            UiNode(if (playing) "0.1" else "0.2", "0", prefix + "top_and_bottom_gradients", className = compose),
            UiNode(if (playing) "0.2" else "0.3", "0", prefix + "player_coordinator", className = group),
            UiNode("0.4", "0", className = group),
            UiNode("0.4.3", "0.4", prefix + "top_level_library_page", description = "Library",
                className = "android.widget.FrameLayout", selected = true),
            UiNode(list, "$content.0.0", prefix + "recycler_view", className = "android.view.View", count = 29, forward = true),
            UiNode("$list.1.0", "$list.1", prefix + "collection_header_title", text = "Record"),
            UiNode("$list.1.1", "$list.1", prefix + "artist_name", text = "Group"),
            UiNode("$content.0.1.0.0", "$content.0.1.0", className = "android.view.View", clickable = true),
            UiNode("$content.0.1.0.0.0", "$content.0.1.0.0", description = "Navigate up.", className = "android.view.View")
        )
        for (i in 1..5) {
            val track = "$list.${i + 1}"
            layout.add(UiNode(track, list, prefix + "collection_list_item", clickable = true, className = "android.view.View"))
            layout.add(UiNode("$track.0", track, className = "android.view.View"))
            if (i !in hidden) layout.add(UiNode("$track.0.0", "$track.0", text = "$i", className = "android.widget.TextView"))
            layout.add(UiNode("$track.1", track, prefix + "title", "Title $i"))
            layout.add(UiNode("$track.2", track, className = "android.view.View", description = "Downloaded"))
            layout.add(UiNode("$track.3", track, className = "android.widget.Button", description = "Song Menu Options", clickable = true))
        }
        return layout
    }

    private val initial = AppleUiModel.parse(album(false), true)
    private val playing = album(true, setOf(3))
    private val notice = listOf(
        UiNode("0", null, className = "android.widget.FrameLayout"),
        UiNode("0.0", "0", prefix + "message", "This item is not currently available in your country or region.",
            className = "android.widget.TextView"),
        UiNode("0.1", "0", text = "OK", className = "android.widget.Button", clickable = true)
    )

    private inner class Run {
        var at = 0L
        var permitted = true
        var view = ApplePageRefresh.Sample(0, 9, playing, true, true)
        var attempts = 0
        var builds = 0
        var duringBuild = {}
        var duringRead = {}
        var lost = 0
        val results = mutableListOf<Pair<String?, Int?>>()
        val pending = ArrayDeque<Pair<Long, () -> Unit>>()
        fun later(ms: Long, task: () -> Unit) { pending.add(at + ms to task) }
        fun tick(time: Long? = null) {
            val (due, task) = pending.removeFirst()
            at = time ?: due
            task()
        }
        val refresh = ApplePageRefresh(initial, 9, { at }, ::later, { permitted }, {
            attempts++
            if (lost-- > 0) error("UI_TREE_CHANGED")
            duringRead()
            view.copy(value = attempts)
        }, { input -> builds++; duringBuild(); input }, { error, token -> results.add(error to token) })
        fun lostFinalRead() = refresh.start("UI_TREE_CHANGED", initial)
    }

    @Test fun lateRedrawCanReturnFreshIDsOnlyFromTwoNewAlbumReads() {
        val run = Run()
        var polls = 0
        val check = UiPostDispatchCheck({ run.at }, run::later, { null }, {
            if (++polls == 8) error("UI_TREE_CHANGED")
            null
        }) { issue ->
            assertEquals("UI_TREE_CHANGED", issue)
            run.lostFinalRead()
        }
        check.start()
        repeat(8) { run.tick() }
        assertEquals(1200, run.at)
        run.tick()
        assertTrue(run.results.isEmpty())
        run.tick()
        assertEquals(listOf(null to 2), run.results)
        assertEquals(1, run.builds)
        assertEquals("published", run.refresh.status)
        assertTrue(run.pending.isEmpty())
    }

    @Test fun interruptionBetweenGoodSamplesDropsThePreviousProof() {
        val run = Run()
        run.lostFinalRead()
        run.tick()
        run.lost = 1
        run.tick()
        run.tick()
        assertTrue(run.results.isEmpty())
        run.tick()
        assertEquals(listOf(null to 4), run.results)
    }

    @Test fun noFreshControlsForMissingOrChangedPage() {
        for (change in listOf<(ApplePageRefresh.Sample<Int>) -> ApplePageRefresh.Sample<Int>>(
            { it.copy(window = 10) }, { it.copy(focused = false) }, { it.copy(downloaded = false) },
            { it.copy(nodes = emptyList()) },
            { it.copy(nodes = playing.map { n -> if (n.text == "Title 3") n.copy(text = "Different") else n }) },
            { it.copy(nodes = playing.filterNot { n -> n.description == "Downloaded" }) }
        )) {
            val run = Run()
            run.lostFinalRead()
            run.tick()
            run.view = change(run.view)
            run.tick()
            assertEquals(listOf(ApplePageRefresh.UNCONFIRMED to null), run.results)
            assertEquals(0, run.builds)
            assertTrue(run.pending.isEmpty())
        }
    }

    @Test fun realNoticesStillWinEvenInASeparateNewWindow() {
        for (issue in listOf(null, "UI_TREE_CHANGED")) {
            val run = Run()
            run.refresh.start(issue, initial)
            run.view = run.view.copy(window = 10, nodes = notice, focused = false)
            run.tick()
            assertEquals(listOf("APPLE_REGION_NOTICE" to null), run.results)
            assertEquals(0, run.builds)
        }
        for (error in listOf("UI_UNEXPECTED_SCREEN", "APPLE_REGION_NOTICE", "UI_ACTION_INTERRUPTED",
            "AUTHORIZATION_DENIED", "UI_FOREGROUND_REQUIRED", "UI_ACTION_FAILED")) {
            val run = Run()
            run.refresh.start(error, initial)
            assertEquals(listOf(error to null), run.results)
            assertEquals(0, run.attempts)
        }
    }

    @Test fun boundedReadsAndCancellationLeaveUnresolvedSelectionUnconfirmed() {
        val lost = Run()
        lost.lost = 4
        lost.lostFinalRead()
        repeat(3) { lost.tick() }
        assertTrue(lost.pending.isEmpty())
        val cancelled = Run()
        cancelled.lostFinalRead()
        cancelled.refresh.cancel()
        cancelled.tick()
        assertEquals(0, cancelled.attempts)
        val delayed = Run()
        delayed.lostFinalRead()
        delayed.tick(4201)
        assertEquals(0, delayed.attempts)
        val denied = Run()
        denied.lostFinalRead()
        denied.tick()
        denied.duringRead = { denied.permitted = false }
        denied.tick()
        assertEquals(0, denied.builds)
        val slow = Run()
        slow.duringBuild = { slow.at = 4201 }
        slow.lostFinalRead()
        slow.tick()
        slow.tick()
        for (run in listOf(lost, cancelled, delayed, denied, slow)) {
            assertEquals(listOf(ApplePageRefresh.UNCONFIRMED to null), run.results)
        }
    }

    @Test fun partialAlbumDuringLayerChangeCannotContributeToRenewal() {
        for (partial in listOf(album(true, setOf(2, 3)), playing.filterNot { it.id == prefix + "artist_name" },
            playing.filterNot { it.description == "Song Menu Options" })) {
            val run = Run()
            run.view = run.view.copy(nodes = partial)
            run.lostFinalRead()
            run.tick()
            assertTrue(run.refresh.discardedRedraw)
            run.view = run.view.copy(nodes = playing)
            run.tick()
            assertTrue(run.results.isEmpty())
            assertEquals(0, run.builds)
            run.tick()
            assertEquals(listOf(null to 3), run.results)
            assertEquals("133", run.refresh.layout)
        }
    }

    @Test fun permanentRedrawOrLayerChangeOutsideTheLeaseCannotRenew() {
        val run = Run()
        run.view = run.view.copy(nodes = album(true, setOf(2, 3)))
        run.lostFinalRead()
        run.tick()
        run.tick()
        assertTrue(run.refresh.discardedRedraw)
        assertTrue(run.pending.isEmpty())
        assertEquals(0, run.builds)
        assertEquals(listOf(ApplePageRefresh.UNCONFIRMED to null), run.results)
        for (change in listOf<(Run) -> Unit>({ it.permitted = false }, { it.at = 4201 })) {
            val stopped = Run()
            stopped.view = run.view
            stopped.lostFinalRead()
            stopped.tick()
            change(stopped)
            stopped.tick(stopped.at)
            assertEquals(1, stopped.attempts)
            assertEquals(0, stopped.builds)
        }
    }

    @Test fun newSongNumberDownloadOrIdentityFailsOnTheFirstRead() {
        for (nodes in listOf(
            playing.map { if (it.text == "1") it.copy(text = "10") else it },
            playing.map { if (it.text == "Title 3") it.copy(text = "Changed") else it },
            playing.map { if (it.description == "Downloaded") it.copy(description = "Download") else it },
            playing.map { if (it.count == 29) it.copy(count = 30) else it },
            playing.map { if (it.text == "Record") it.copy(text = "Other album") else it }
        )) {
            val run = Run()
            run.view = run.view.copy(nodes = nodes)
            run.lostFinalRead()
            run.tick()
            assertFalse(run.refresh.discardedRedraw)
            assertEquals(listOf(ApplePageRefresh.UNCONFIRMED to null), run.results)
            assertEquals(0, run.builds)
            assertTrue(run.pending.isEmpty())
        }
    }

    @Test fun cleanObservationRetainsSuccessWhenOptionalRefreshAloneFails() {
        val valid = Run()
        valid.refresh.start(null, initial)
        valid.tick()
        assertEquals(listOf(null to 1), valid.results)
        val gone = Run()
        gone.view = gone.view.copy(window = 10)
        gone.refresh.start(null, initial)
        gone.tick()
        assertEquals(listOf(null to null), gone.results)
    }
}
