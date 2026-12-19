package org.dx340.remote.host

import org.dx340.remote.host.AppleSongSearch.Action
import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.UiNode
import org.junit.Assert.*
import org.junit.Test

class AppleSongSearchTest {
    private val id = "com.apple.android.music:id/"
    private val compose = "androidx.compose.ui.platform.ComposeView"
    private val layout = "android.widget.FrameLayout"
    private val view = "android.view.View"

    private fun sample(filtered: Boolean, empty: Boolean = false) = buildList {
        fun node(path: String, name: String, type: String, label: String = "", text: String = "",
                 click: Boolean = false, active: Boolean = false) {
            add(UiNode(path, path.substringBeforeLast('.'), if (name.isEmpty()) "" else id + name,
                text, label, type, click, active))
        }
        node("0.0", "dialogs_host", compose)
        node("0.1", "top_and_bottom_gradients", compose)
        node("0.2", "floating_app_bar_container", compose)
        node("0.3", "coordinator", "android.widget.ScrollView")
        node("0.4", "player_coordinator", "android.view.ViewGroup")
        node("0.5", "", "android.view.ViewGroup")
        node("0.5.3", "top_level_library_page", layout, "Library", active = true)
        node("0.2.0", "", view, click = true)
        node("0.2.0.0", "", view, "Navigate up.")
        node("0.3.0", "toolbar_title", "android.widget.TextView", text = "Songs")
        node("0.3.1", "search_view", "androidx.appcompat.widget.LinearLayoutCompat", "Search in Songs")
        node("0.3.2", "library_details_list", "androidx.recyclerview.widget.RecyclerView")
        if (filtered) node("0.3.1.1", "search_close_btn", "android.widget.ImageView", "Clear query", click = true)
        else node("0.3.2.1", "header_layout_parent", "android.widget.LinearLayout")
        if (!empty) node("0.3.2.0", "library_details_header_parent", "android.widget.LinearLayout")
        if (!empty) for (index in 1..2) {
            val path = "0.3.2.${if (filtered) index else index + 1}"
            node(path, "small_list_d_item", layout, click = true)
            node("$path.0", "title", "android.widget.TextView", text = "Same song")
            node("$path.1", "action_button", "android.widget.ImageView", "Downloaded Song")
        }
    }
    private fun available(nodes: List<UiNode>, filtered: Boolean = true) =
        AppleSongSearch.view(nodes, AppleUiModel.parse(nodes, true), filtered) != null

    @Test fun boundedExplicitRequestsOnly() {
        val parent = AppleSongSearch.PARENT
        fun accepts(term: String?) = AppleSongSearch.validRequest(parent, 0, "revision", term, true)
        for (term in listOf("", "A B", "春", "風のたより", "👋", "x".repeat(96))) assertTrue(accepts(term))
        for (term in listOf(null, " ", "\n", " x", "x ", "é\u0000a", "a\tb", "x\u202ey", "a\u2028b",
            "a\u2029b", "a\ud800b", "\udc00", "x".repeat(97))) assertFalse(accepts(term))
        assertFalse(AppleSongSearch.validRequest(null, 0, "revision", "a", true))
        assertFalse(AppleSongSearch.validRequest("other", 0, "revision", "a", true))
        assertFalse(AppleSongSearch.validRequest(parent, 1, "revision", "a", true))
        assertFalse(AppleSongSearch.validRequest(parent, 0, "", "a", true))
        assertFalse(AppleSongSearch.validRequest(parent, 0, "revision", "a", false))
    }

    @Test fun neverReplaceUnownedTextEvenWhenItLooksLikeAHint() {
        assertTrue(AppleSongSearch.matches(null, null, false))
        assertTrue(AppleSongSearch.matches(null, "Search in Songs", true))
        assertTrue(AppleSongSearch.matches("A", "A", false))
        assertFalse(AppleSongSearch.matches(null, "Search in Songs", false))
        assertFalse(AppleSongSearch.matches(null, "owner input", true))
        assertFalse(AppleSongSearch.matches(null, "owner input", false))
        assertFalse(AppleSongSearch.matches("A", "a", false))
        assertFalse(AppleSongSearch.matches("A", "", false))
        assertFalse(AppleSongSearch.matches("A", "A", true))
    }

    @Test fun ordinaryAndFilteredPagesAreDistinctEvenWithDuplicateTitles() {
        val full = sample(false)
        val results = sample(true)
        assertTrue(available(full, false))
        assertTrue(available(results))
        assertEquals(2, AppleUiModel.parse(results, true).rows.size)
        assertFalse(available(full))
        assertFalse(available(results, false))
        assertFalse(available(results + full.single { it.id == id + "header_layout_parent" }))
        assertFalse(available(results.filter { it.id != id + "search_close_btn" }))
    }

    @Test fun onlyCompleteEmptyResultCanFinish() {
        val nothing = sample(true, true)
        assertTrue(available(nothing))
        assertFalse(available(sample(false, true), false))
        assertFalse(available(nothing + UiNode("0.3.2.0", "0.3.2")))
        assertFalse(available(nothing.map { if (it.path == "0.3.2") it.copy(forward = true) else it }))
    }

    @Test fun refuseMissingBadgesWrongFieldPanelsAndChangedControls() {
        val nodes = sample(true)
        for (name in listOf("action_button", "search_view", "search_close_btn", "coordinator",
                "small_list_d_item", "dialogs_host", "floating_app_bar_container"))
            assertFalse(name, available(nodes.filter { it.id != id + name }))
        val search = nodes.single { it.id == id + "search_view" }
        assertFalse(available(nodes + search.copy(path = "0.3.7")))
        for (wrong in listOf(search.copy(description = "Search in Albums"), search.copy(parent = "0.4"),
                search.copy(className = view), search.copy(enabled = false), search.copy(clickable = true)))
            assertFalse(available(nodes.map { if (it == search) wrong else it }))
        assertFalse(available(nodes + UiNode("0.0.5", "0.0", id + "message")))
        assertFalse(available(nodes + UiNode("0.4.7", "0.4", id + "player_controls")))
        assertFalse(available(nodes.map { if (it.id == id + "search_close_btn") it.copy(clickable = false) else it }))
    }

    private fun scrolled() = buildList {
        val header = sample(true, true)
        addAll(header.map { if (it.path == "0.3.2") it.copy(forward = true, backward = true) else it })
        for (i in 0..10) {
            val row = "0.3.2.$i"
            add(UiNode(row, "0.3.2", id + "small_list_d_item", clickable = true, className = layout))
            if (i == 10) continue // Only the top of the last frame is visible.
            add(UiNode("$row.0", row, id + "title", if (i < 2) "Duplicate" else "Song $i"))
            add(UiNode("$row.1", row, text = "Artist", className = "android.widget.TextView"))
            add(UiNode("$row.2", row, id + "action_button", description = "Downloaded Song"))
        }
    }

    private fun letterBoundary() = scrolled().filterNot {
        it.path == "0.3.1.1" || it.path.startsWith("0.3.2.3.")
    }.map {
        if (it.path != "0.3.2.3") it else it.copy(id = id + "header_layout_parent",
            className = "android.widget.LinearLayout", clickable = false)
    } + UiNode("0.3.2.3.0", "0.3.2.3", id + "header_main_title_textview",
        "B", "B Heading", "android.widget.TextView")

    @Test fun downloadedSongsIncludeAPassiveLetterHeadingBetweenTracks() {
        val nodes = letterBoundary()
        val issued = AppleUiModel.parse(nodes, true)
        assertTrue(available(nodes, filtered = false))
        assertEquals(9, issued.rows.size)
        assertEquals("0.3.2.4", issued.rows[3].path)
        assertFalse(issued.rows.any { it.title == "B" })
        assertNull(ApplePageRead.incompleteSongs(issued, nodes))
        // Accepting the layout does not grant authority to reuse changed IDs.
        val changed = nodes.map { if (it.path == "0.3.2.4.0") it.copy(text = "Another song") else it }
        assertFalse(issued.sameControls(AppleUiModel.parse(changed, true, issued)))
    }

    @Test fun letterHeadingCannotMaskMissingSongContent() {
        val complete = letterBoundary()
        val issued = AppleUiModel.parse(complete, true)
        val label = complete.last()
        for (broken in listOf(
            complete - label,
            complete + label.copy(path = "0.3.2.3.1"),
            complete - label + label.copy(clickable = true),
            complete - label + label.copy(description = "Play"),
            complete - label + label.copy(id = id + "title"),
            complete.map { if (it.path == "0.3.2.3") it.copy(clickable = true) else it },
            complete.map { if (it.path == "0.3.2.3") it.copy(id = id + "other") else it },
            complete.filterNot { it.path.startsWith("0.3.2.4") },
            complete + sample(true).single { it.id == id + "search_close_btn" }
        )) assertEquals("songs-gap", ApplePageRead.incompleteSongs(issued, broken))
        assertEquals("songs-badge", ApplePageRead.incompleteSongs(issued,
            complete.filterNot { it.path == "0.3.2.4.2" }))
        assertEquals("songs-title", ApplePageRead.incompleteSongs(issued,
            complete.filterNot { it.path == "0.3.2.2.0" }))
    }

    @Test fun partialSongsDiscardTheEntireSnapshotEvenWhenTheFirstRowsMatch() {
        val full = scrolled()
        val issued = AppleUiModel.parse(full, true)
        assertEquals(10, issued.rows.size)
        assertNull(ApplePageRead.incompleteSongs(issued, full))
        val gap = full.filterNot { it.path.startsWith("0.3.2.4") || it.path.startsWith("0.3.2.5") }
        val badge = full.filterNot { it.path == "0.3.2.3.2" }
        val title = full.filterNot { it.path == "0.3.2.3.0" }
        for ((reason, partial) in listOf("songs-gap" to gap, "songs-badge" to badge, "songs-title" to title)) {
            assertEquals(reason, ApplePageRead.incompleteSongs(issued, partial))
            for (second in listOf(full, full.map { if (it.path == "0.3.2.4.0") it.copy(text = "Changed") else it })) {
                var count = 0
                val actual = ApplePageRead.onceMore({ it == "UI_TREE_CHANGED" }) {
                    val nodes = if (count++ == 0) partial else second
                    check(ApplePageRead.incompleteSongs(issued, nodes) == null) { "UI_TREE_CHANGED" }
                    AppleUiModel.parse(nodes, true, issued)
                }
                assertEquals(2, count)
                assertEquals(second === full, issued.sameControls(actual))
            }
        }
    }

    @Test fun noSecondChanceForChangedPageDialogOrAnotherTab() {
        val full = scrolled()
        val issued = AppleUiModel.parse(full, true)
        val gap = full.filterNot { it.path.startsWith("0.3.2.4") }
        for (nodes in listOf(
            gap + UiNode("0.7", "0", id + "message"),
            gap + UiNode("0.7", "0", id + "queue_main_content"),
            gap.map { if (it.path == "0.5.3") it.copy(selected = false) else it },
            gap.map { if (it.path == "0.3.0") it.copy(text = "Albums") else it },
            full.map { if (it.path == "0.3.2.2.0") it.copy(text = "Different song") else it },
            full.filterNot { it.path == "0.3.2.0.2" }
        )) assertNull(ApplePageRead.incompleteSongs(issued, nodes))
        var reads = 0
        assertThrows(IllegalStateException::class.java) {
            ApplePageRead.onceMore({ it == "UI_TREE_CHANGED" }) {
                reads++
                check(ApplePageRead.incompleteSongs(issued, gap) == null) { "UI_TREE_CHANGED" }
            }
        }
        assertEquals(2, reads)
    }

    @Test fun requirePhysicalHeadersBeforePublishingTheFirstScreen() {
        for (filtered in listOf(false, true)) {
            val top = sample(filtered)
            val parsed = AppleUiModel.parse(top, true)
            assertTrue(AppleSongSearch.atStart(top, parsed, filtered))
            assertFalse(AppleSongSearch.atStart(top, parsed.copy(previous = "list"), filtered))
            for (name in listOf("library_details_header_parent", "header_layout_parent")) {
                if (filtered && name == "header_layout_parent") continue
                val h = top.single { it.id == id + name }
                assertFalse(AppleSongSearch.atStart(top - h, parsed, filtered))
                assertFalse(AppleSongSearch.atStart(top + h, parsed, filtered))
                assertFalse(AppleSongSearch.atStart(top - h + h.copy(clickable = true), parsed, filtered))
                assertFalse(AppleSongSearch.atStart(top - h + h.copy(parent = "0.4"), parsed, filtered))
            }
        }
        val zero = sample(true, true)
        assertTrue(AppleSongSearch.atStart(zero, AppleUiModel.parse(zero, true), true))
    }

    @Test fun checkExactNavigationLabelsOnDownloadedAndSongs() {
        val songs = sample(true)
        val filtered = AppleUiModel.parse(songs, true)
        val tab = songs.single { it.id == id + "top_level_library_page" }
        val downloads = listOf(tab,
            UiNode("0.1.0", "0.1", text = "Downloaded", className = "android.widget.TextView"),
            UiNode("0.1.1", "0.1", clickable = true, className = view),
            UiNode("0.1.1.1", "0.1.1", "library_categories-Songs", "Songs", className = "android.widget.TextView"),
            UiNode("0.1.2", "0.1", "recently_added_header", "Recently Downloaded"))
        val root = AppleUiModel.parse(downloads, false)
        for (up in listOf(false, true)) {
            val nodes = if (up) songs else downloads
            val page = if (up) filtered else root
            val label = AppleSongSearch.navigationLabel(nodes, page, up)!!
            val control = nodes.single { it.path == label.parent }
            assertNull(AppleSongSearch.navigationLabel(nodes, page, !up))
            for (bad in listOf(nodes - label, nodes + label, nodes - label + label.copy(enabled = false),
                    nodes - label + label.copy(clickable = true), nodes - label + label.copy(parent = "0.4"),
                    nodes - control + control.copy(clickable = false), nodes - control + control.copy(text = "Play"),
                    nodes + UiNode("0.9", "0", id + "message"))) {
                assertNull(AppleSongSearch.navigationLabel(bad, page, up))
            }
        }
        assertNull(AppleSongSearch.navigationLabel(downloads.dropLast(1), root, false))
        assertNull(AppleSongSearch.navigationLabel(downloads + UiNode("0.7", "0", "library_categories-Downloaded"), root, false))
    }

    @Test fun oneRequestNeverNavigatesTwiceOrEditsTwice() {
        for (clear in listOf(false, true)) for (scrolled in listOf(false, true)) {
            val route = AppleSongSearch.Route(clear)
            if (scrolled) {
                assertEquals(Action.UP, route.advance(true))
                assertEquals(Action.SONGS, route.advance())
            }
            if (!scrolled || !clear) assertEquals(Action.EDIT, route.advance())
            assertEquals(Action.PUBLISH, route.advance())
            assertEquals(AppleSongSearch.Stage.FINISHED, route.stage)
            assertThrows(IllegalStateException::class.java) { route.advance() }
        }
    }

    @Test fun changingInterruptedScrolledOrEmptyScreensMustSettle() {
        val first = AppleUiModel.parse(sample(true), true)
        val empty = AppleUiModel.parse(sample(true, true), true)
        val s = AppleSongSearch.Settle()
        assertFalse(s.ready(first, 0, true))
        assertFalse(s.ready(first, 659, true))
        assertTrue(s.ready(first, 660, true))
        s.reset()
        assertFalse(s.ready(first, 1700, false))
        assertFalse(s.ready(first, 2149, false))
        assertTrue(s.ready(first, 2150, false))
        assertFalse(s.ready(first.copy(previous = "list"), 2800, false))
        assertFalse(s.ready(first, 3500, false))
        assertFalse(s.ready(empty, 4100, true))
        assertFalse(s.ready(empty, 5149, true))
        assertTrue(s.ready(empty, 5150, true))
    }
}
