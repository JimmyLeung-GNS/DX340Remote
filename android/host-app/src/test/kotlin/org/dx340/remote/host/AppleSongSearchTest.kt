package org.dx340.remote.host

import org.dx340.remote.host.AppleSongSearch.Settle.Step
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
        else node("0.3.2.0", "header_layout_parent", "android.widget.LinearLayout")
        if (!empty) for (index in 1..2) {
            val path = "0.3.2.$index"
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

    @Test fun changingInterruptedOrEmptyResultsMustSettle() {
        val first = AppleUiModel.parse(sample(true), true)
        val empty = AppleUiModel.parse(sample(true, true), true)
        val s = AppleSongSearch.Settle()
        assertEquals(Step.WAIT, s.observe(first, 0))
        assertEquals(Step.WAIT, s.observe(first, 659))
        assertEquals(Step.READY, s.observe(first, 660))
        s.reset()
        assertEquals(Step.WAIT, s.observe(first, 1700))
        assertEquals(Step.WAIT, s.observe(empty, 4100))
        assertEquals(Step.WAIT, s.observe(empty, 5149))
        assertEquals(Step.READY, s.observe(empty, 5150))
    }

    @Test fun inheritedPositionNeedsBoundedVerifiedReturnToTheFirstScreen() {
        val top = AppleUiModel.parse(sample(true), true)
        val next = top.copy(previous = "list", fingerprint = "next")
        val last = next.copy(fingerprint = "last")
        val s = AppleSongSearch.Settle()
        assertEquals(Step.WAIT, s.observe(last, 0))
        assertEquals(Step.BACKWARD, s.observe(last, 660))
        assertEquals(Step.WAIT, s.observe(next, 1300))
        assertEquals(Step.BACKWARD, s.observe(next, 2000))
        assertEquals(Step.WAIT, s.observe(top, 2600))
        assertEquals(Step.READY, s.observe(top, 3300))
    }

    @Test fun noRepeatedScrollOrArbitraryWalkThroughResults() {
        val view = AppleUiModel.parse(sample(true), true).copy(previous = "list")
        for (pages in listOf(listOf("one", "one"), listOf("two", "one", "two"), listOf("three", "two", "one"))) {
            val s = AppleSongSearch.Settle()
            pages.forEachIndexed { i, name ->
                val page = view.copy(fingerprint = name)
                assertEquals(Step.WAIT, s.observe(page, i * 1200L))
                assertEquals(if (i == pages.lastIndex) Step.STOP else Step.BACKWARD, s.observe(page, i * 1200L + 700))
            }
        }
    }
}
