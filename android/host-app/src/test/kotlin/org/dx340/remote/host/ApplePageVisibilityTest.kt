package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class ApplePageVisibilityTest {
    private val id = "com.apple.android.music:id/"
    private val controls = id + "player_controls" to "android.view.ViewGroup"
    private val title = id + "title" to "android.widget.TextView"
    private val artist = id + "subtitle" to "android.widget.TextView"
    private val current = id + "current_player_item" to "android.widget.LinearLayout"
    private val upNext = id + "queue_main_content" to "androidx.recyclerview.widget.RecyclerView"
    private val mini = id + "mini_player_content" to "android.view.ViewGroup"
    private val panels = listOf(listOf(title, artist, controls), listOf(current, upNext), listOf(current, controls))

    private val compose = "androidx.compose.ui.platform.ComposeView"
    private val shell = listOf(id + "dialogs_host" to compose, id + "top_and_bottom_gradients" to compose,
        id + "player_coordinator" to "android.view.ViewGroup", "" to "android.view.ViewGroup")
    private val bar = id + "floating_app_bar_container" to compose
    private val surfaces = mapOf(
        ApplePageVisibility.Surface.PLAYLIST to shell + bar + (id + "playlist_fragment_container" to "android.widget.ScrollView"),
        ApplePageVisibility.Surface.SECTION to shell + bar + (id + "coordinator" to "android.widget.ScrollView"),
        ApplePageVisibility.Surface.COMPOSE_PAGE to shell + ("" to compose)
    )

    @Test fun localBackAndFolderChangesRetireOnlyTheOldShape() {
        for ((issued, roots) in surfaces) {
            assertEquals(issued, ApplePageVisibility.surface(roots))
            assertEquals(issued, ApplePageVisibility.surface(roots.reversed()))
            assertTrue(ApplePageVisibility.changed(issued, ApplePageVisibility.Surface.PLAYER))
            for ((new, visible) in surfaces)
                assertEquals(issued != new, ApplePageVisibility.changed(issued, ApplePageVisibility.surface(visible)))
        }
    }

    @Test fun ambiguousOrIncompleteLayoutsNeverProveAPageChange() {
        for ((issued, roots) in surfaces) {
            assertFalse(ApplePageVisibility.changed(null, issued))
            assertFalse(ApplePageVisibility.changed(issued, null))
            assertNull(ApplePageVisibility.surface(roots + ("other" to "popup")))
            for (node in roots) {
                assertNull(ApplePageVisibility.surface(roots - node))
                assertNull(ApplePageVisibility.surface(roots + node))
                assertNull(ApplePageVisibility.surface(roots - node + (node.first to "other")))
                assertNull(ApplePageVisibility.surface(roots - node + ("other" to node.second)))
            }
        }
        assertNull(ApplePageVisibility.surface(emptyList()))
        assertNull(ApplePageVisibility.surface(shell + bar + ("" to compose)))
        assertFalse(ApplePageVisibility.changed(null, null))
    }

    @Test fun expandedPanelsInvalidateButCollapsedOrMixedTreesDoNot() {
        for (panel in panels) {
            assertTrue(ApplePageVisibility.covered(panel))
            assertTrue(ApplePageVisibility.covered(panel.reversed()))
            assertFalse(ApplePageVisibility.covered(panel + mini))
            assertFalse(ApplePageVisibility.covered(panel + panel))
            assertFalse(ApplePageVisibility.covered(panel + List(23) { "other" to "view" }))
        }
        assertFalse(ApplePageVisibility.covered(listOf(mini)))
    }

    @Test fun partialOrLookalikeControlsAreNotProof() {
        for (panel in panels) for (item in panel) {
            val rest = panel - item
            assertFalse(ApplePageVisibility.covered(rest))
            assertFalse(ApplePageVisibility.covered(rest + ("unrelated:id/" + item.first.substringAfter('/') to item.second)))
            assertFalse(ApplePageVisibility.covered(rest + (item.first to "other")))
        }
    }
}
