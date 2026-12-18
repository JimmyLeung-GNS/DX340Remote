package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.UiNode
import org.junit.Assert.*
import org.junit.Test

class ApplePageReadTest {
    private val id = "com.apple.android.music:id/"
    private val tab = UiNode("0.5.3", "0.5", id + "top_level_library_page", description = "Library",
        className = "android.widget.FrameLayout", selected = true)
    private val list = UiNode("0.2.2", "0.2", id + "recycler_view",
        className = "androidx.recyclerview.widget.RecyclerView", backward = true)
    private val back = UiNode("0.3.0", "0.3", className = "android.view.View", clickable = true)
    private val badge = UiNode("0.2.2.0.1", "0.2.2.0", id + "track_action_button", description = "Downloaded Song")
    private val title = UiNode("0.2.2.0.0", "0.2.2.0", id + "title", "Song")
    private val header = UiNode("0.2.2.1", "0.2.2", id + "collection_header_title", "Playlist")
    private val nodes = listOf(tab, list, back, title, badge,
        UiNode("0.3.0.0", "0.3.0", className = "android.view.View", description = "Navigate up."),
        UiNode("0.2", "0", id + "playlist_fragment_container", className = "android.widget.ScrollView"),
        UiNode("0.2.2.0", list.path, id + "collection_list_item", clickable = true))
    private val first = AppleUiModel.parse(nodes + header, true)
    private val issued = AppleUiModel.parse(nodes, true, first)

    @Test fun incompleteWakeCanOnlyProvideANewSnapshot() {
        for ((missing, partial) in listOf("back" to (nodes - back), "scroll" to (nodes - list + list.copy(backward = false)),
            "badge" to (nodes - badge))) {
            var reads = 0
            val current = ApplePageRead.onceMore({ issue ->
                assertEquals("UI_UNEXPECTED_SCREEN", issue)
                assertEquals(missing, ApplePageRead.incomplete(issued, partial))
                true
            }) { AppleUiModel.parse(if (reads++ == 0) partial else nodes, true, issued) }
            assertEquals(2, reads)
            assertTrue(issued.sameControls(current))
        }
        assertNull(ApplePageRead.incomplete(issued, nodes))
    }

    @Test fun changedRowsDoNotRegainOldControls() {
        var reads = 0
        val parsed = ApplePageRead.onceMore({ true }) {
            if (reads++ == 0) error("UI_TREE_CHANGED")
            AppleUiModel.parse(nodes - title + title.copy(text = "Different"), true, issued)
        }
        assertEquals(2, reads)
        assertFalse(issued.sameControls(parsed))
    }

    @Test fun noRecoveryForADifferentContext() {
        val partial = nodes - back
        assertNull(ApplePageRead.incomplete(first, partial))
        assertNull(ApplePageRead.incomplete(issued.copy(playlist = false), partial))
        assertNull(ApplePageRead.incomplete(issued, partial - list))
        assertNull(ApplePageRead.incomplete(issued, partial - tab))
        assertNull(ApplePageRead.incomplete(issued, partial - tab + tab.copy(selected = false)))
        assertNull(ApplePageRead.incomplete(issued, partial + header))
        for (block in listOf("message", "player_controls", "queue_main_content"))
            assertNull(ApplePageRead.incomplete(issued, partial + UiNode("0.7", "0", id + block)))
    }

    @Test fun neverRetryAnActionOrAChangedWindow() {
        for (failure in listOf("STALE_LIBRARY", "UI_PLAYER_COVERED", "UI_ACTION_FAILED", "APPLE_REGION_NOTICE",
            "AUTHORIZATION_DENIED", "UI_FOREGROUND_REQUIRED", "UI_TREE_LIMIT", "UI_SCREEN_UNLOCK_REQUIRED")) {
            var reads = 0
            val error = runCatching { ApplePageRead.onceMore<Any>({ true }) { reads++; error(failure) } }
            assertEquals(failure, error.exceptionOrNull()?.message)
            assertEquals(1, reads)
        }
        for (current in listOf(false, true)) {
            var reads = 0
            val error = runCatching { ApplePageRead.onceMore<Any>({ current }) { reads++; error("UI_TREE_CHANGED") } }
            assertEquals("UI_TREE_CHANGED", error.exceptionOrNull()?.message)
            assertEquals(if (current) 2 else 1, reads)
        }
    }
}
