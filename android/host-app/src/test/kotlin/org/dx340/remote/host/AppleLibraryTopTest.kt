package org.dx340.remote.host

import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.AppleRecentGrid.Tile
import org.junit.Assert.*
import org.junit.Test

class AppleLibraryTopTest {
    private val prefix = "com.apple.android.music:id/"
    private val compose = "androidx.compose.ui.platform.ComposeView"
    private fun node(path: String, id: String = "", kind: String = "android.view.View", label: String = "",
                     click: Boolean = false, text: String = "") =
        UiNode(path, path.substringBeforeLast('.'), id, text, label, kind, clickable = click)

    private val list = node("0.1.0.0").copy(backward = true, forward = true)
    private val grid = listOf(
        node("0.0", prefix + "dialogs_host", compose),
        node("0.1", kind = compose), node("0.1.0"), list,
        node("0.2", prefix + "top_and_bottom_gradients", compose),
        node("0.3", prefix + "player_coordinator", "android.view.ViewGroup"),
        node("0.4", kind = "android.view.ViewGroup"),
        node("0.4.3", prefix + "top_level_library_page", "android.widget.FrameLayout", "Library").copy(selected = true),
        node("0.1.0.1"), node("0.1.0.1.0", click = true), node("0.1.0.1.0.0", label = "New Playlist"),
        node("0.1.0.1.1", click = true), node("0.1.0.1.1.0", label = "More Options"),
        node("0.1.0.0.0", click = true), node("0.1.0.0.0.2", "recently_added_subtitle-AA", "android.widget.TextView", text = "AA"),
        node("0.1.0.0.1", click = true), node("0.1.0.0.1.2", "recently_added_subtitle-BB", "android.widget.TextView", text = "BB")
    )
    private fun inspect(nodes: List<UiNode>) = AppleLibraryTop.inspect(22, nodes)

    @Test fun onlyTheAnonymousRecentGridCanSupplyAScrollTarget() {
        val view = requireNotNull(inspect(grid))
        assertEquals(list.path, view.path)
        assertFalse(list.clickable)
        assertEquals(listOf(Tile("AA", null), Tile("BB", null)), view.tiles)
        assertEquals(view, inspect(grid.map { if (it == list) it.copy(forward = false) else it }))
        assertNull(inspect(grid + node("0.9", "library_categories-Downloaded")))
        assertNull(inspect(grid + node("0.9", label = "Navigate up.")))
        for (id in listOf("recycler_view", "library_details_list", "player_controls", "queue_main_content"))
            assertNull(inspect(grid + node("0.3.1", prefix + id)))
    }

    @Test fun incompleteOrUnrelatedViewsCannotStartScrolling() {
        for (item in grid) {
            assertNull(item.path, inspect(grid - item))
            assertNull(inspect(grid + item))
        }
        fun change(path: String, edit: (UiNode) -> UiNode) =
            assertNull(inspect(grid.map { if (it.path == path) edit(it) else it }))
        change("0.4.3") { it.copy(selected = false, clickable = true) }
        change("0.4.3") { it.copy(id = prefix + "action_library") }
        change(list.path) { it.copy(backward = false) }
        change(list.path) { it.copy(clickable = true) }
        change(list.path) { it.copy(id = "other") }
        change("0.1.0.0.1.2") { it.copy(text = "changed") }
        change("0.1.0.0.1.2") { it.copy(parent = "0.1.0.0.0") }
        change("0.1.0.1.0.0") { it.copy(description = "New") }
        change("0.1.0.1.1") { it.copy(parent = list.path) }
        assertNull(inspect(grid + node("0.1.0.9").copy(backward = true)))
    }

    @Test fun onlyTwoFreshMatchingSamplesCanScroll() {
        val top = AppleLibraryTop()
        val view = requireNotNull(inspect(grid))
        assertFalse(top.ready(view, 300))
        assertFalse(top.ready(view, 200))
        assertFalse(top.ready(view, 379))
        top.resetSample()
        assertFalse(top.ready(view, 500))
        assertFalse(top.ready(view.copy(window = 71), 720))
        assertFalse(top.ready(view, 970))
        assertTrue(top.ready(view, 1150))
        top.sent(view, true)
        assertFalse(top.sameWindow(71))
        assertFalse(top.ready(view, 1500))
        val other = view.copy(tiles = listOf(Tile("CC", null), Tile("DD", null)))
        assertFalse(top.ready(other, 1900))
        assertFalse(top.ready(other, 2200))
    }

    @Test fun pageScrollRequiresProgressAndCannotLoopOrCrossAWindow() {
        val top = AppleLibraryTop()
        val view = requireNotNull(inspect(grid))
        repeat(8) { i ->
            val next = view.copy(tiles = listOf(Tile("AA", null), Tile("artist $i", null)))
            val time = 1600L * i
            assertFalse(top.ready(next, time))
            assertTrue(top.ready(next, time + 200))
            top.sent(next, false)
            assertFalse(top.ready(next.copy(path = "0.9"), time + 500))
            assertFalse(top.ready(next.copy(path = "0.9"), time + 700))
            val changed = view.copy(window = 51, tiles = listOf(Tile("HH", null), Tile("II", null)))
            assertFalse(top.ready(changed, time + 900))
            assertFalse(top.ready(changed, time + 1100))
        }
        assertFalse(top.ready(view, 14000))
        assertFalse(top.ready(view, 14500))
    }

    @Test fun progressIncludesTitlesWhenSeveralRowsAreFromTheSameArtist() {
        val first = node("0.1.0.0.0.1", kind = "android.widget.TextView", text = "First")
        val second = first.copy(text = "Second")
        val top = AppleLibraryTop()
        val view = requireNotNull(inspect(grid + first))
        val next = requireNotNull(inspect(grid + second))
        assertFalse(top.ready(view, 0))
        assertTrue(top.ready(view, 200))
        top.sent(view, false)
        assertFalse(top.ready(next, 500))
        assertTrue(top.ready(next, 750))
        top.sent(next, false)
        assertFalse(top.ready(view, 1000))
        assertFalse(top.ready(view, 1300))
        assertNull(inspect(grid + first.copy(clickable = true)))
        assertNull(inspect(grid + first + second.copy(path = "0.1.0.0.0.3")))
    }

    @Test fun onlyNegotiatedProgressCanUseMoreThanTheColdStartBudget() {
        val top = AppleLibraryTop()
        val view = requireNotNull(inspect(grid))
        repeat(8) { i ->
            val step = view.copy(tiles = listOf(Tile("AA", "Album $i"), Tile("BB", null)))
            val now = 1300L * i
            assertFalse(top.ready(step, now))
            assertTrue(top.ready(step, now + 200))
            top.sent(step, false)
            val allowance = minOf(14_000L, 9000L + 1000L * i)
            assertEquals(9000L, top.sectionLimitMs(false))
            assertEquals(allowance, top.sectionLimitMs(true))
            assertFalse(top.ready(step, now + 1100))
            assertEquals(allowance, top.sectionLimitMs(true))
        }
    }
}
