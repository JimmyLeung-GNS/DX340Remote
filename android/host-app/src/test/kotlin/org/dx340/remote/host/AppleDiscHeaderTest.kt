package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiRow
import org.junit.Assert.*
import org.junit.Test

class AppleDiscHeaderTest {
    private val id = "com.apple.android.music:id/"
    private val list = "0.2.0.0.0"
    private val view = "android.view.View"
    private val text = "android.widget.TextView"
    private val compose = "androidx.compose.ui.platform.ComposeView"

    private fun album(disc: Boolean, next: Boolean = false, clipped: Boolean = true) = buildList {
        fun node(path: String, resource: String = "", label: String = "", description: String = "",
                 type: String = view, button: Boolean = false) {
            add(UiNode(path, path.substringBeforeLast('.'), resource, label, description, type, button))
        }
        node("0.1", id + "top_and_bottom_gradients", type = compose)
        node("0.2", type = compose)
        add(UiNode("0.4.3", "0.4", id + "top_level_library_page", description = "Library",
            className = "android.widget.FrameLayout", selected = true))
        node("0.2.0.1.0.0", button = true)
        node("0.2.0.1.0.0.0", description = "Navigate up.")
        add(UiNode(list, "0.2.0.0", id + "recycler_view", className = view, forward = true,
            backward = next, count = if (disc) 36 else 29))
        if (!next) {
            node("$list.1.0", id + "collection_header_title", "Record", type = text)
            node("$list.1.1", id + "artist_name", "Artist", type = text, button = true)
            if (disc) {
                node("$list.2", button = true)
                node("$list.2.0", label = "Disc 1", type = text)
            }
        }
        val tracks = when {
            next -> 5..11
            disc -> 1..4
            else -> 1..5
        }
        for (n in tracks) {
            val offset = if (next) n - 4 else if (disc) n + 2 else n + 1
            val path = "$list.$offset"
            node(path, id + "collection_list_item", button = true)
            node("$path.0")
            node("$path.1", id + "title", "Song $n", type = text)
            node("$path.2", description = "Downloaded")
            node("$path.3", description = "Song Menu Options", type = "android.widget.Button", button = true)
            if (!next || n != 5 || !clipped) node("$path.0.0", label = n.toString(), type = text)
        }
    }

    private val before = album(false)
    private val after = album(true)
    private val issued = AppleUiModel.parse(before, true)
    private val folder = ParsedAppleUi("Albums", listOf("Record", "Other").mapIndexed { i, title ->
        UiRow("grid.$i", title, "Artist", playable = false, browsable = true, index = i)
    }, "back", "grid", false, "original", listOf("one", "two"))
    private val albums = AppleSectionReturn.capture("Albums", folder, emptyMap())!!
    private val proof = albums.openChild(0, issued, emptyMap(), before)!!.child!!.disc!!
    private fun shift(nodes: List<UiNode> = after) = proof.shifted("scroll", 0, 1, "STALE_LIBRARY", issued, nodes)
    private fun change(nodes: List<UiNode>, path: String, update: (UiNode) -> UiNode): List<UiNode> {
        val target = nodes.single { it.path == path }
        return nodes.map { if (it === target) update(it) else it }
    }

    @Test fun onlyTheFirstReadOfTheOriginalAlbumCanScroll() {
        val top = shift()!!
        assertFalse(issued.sameControls(top))
        assertFalse(issued.canAdvanceGrowingAlbum(top))
        assertFalse(issued.canRenew(top))
        assertThrows(IllegalArgumentException::class.java) { issued.livePath(top, issued.rows.first().path) }
        for (kind in listOf("play", "previous", "back", "browse", null))
            assertNull(proof.shifted(kind, 0, 1, "STALE_LIBRARY", issued, after))
        assertNull(proof.shifted("scroll", 1, 2, "STALE_LIBRARY", issued, after))
        assertNull(proof.shifted("scroll", 0, 0, "STALE_LIBRARY", issued, after))
        assertNull(proof.shifted("scroll", 0, 1, "UI_ACTION_FAILED", issued, after))
        assertNull(proof.shifted("scroll", 0, 1, "STALE_LIBRARY", issued.copy(), after))
        assertNull(shift(before))
        assertNull(AppleDiscHeader.capture(top, "Artist", after))
        assertNull(AppleDiscHeader.capture(issued, "Other", before))
        assertNull(albums.openChild(1, issued, emptyMap(), before))
    }

    @Test fun onlyOneExactDiscHeadingAndUnchangedDownloadedPrefix() {
        for (bad in listOf(
            change(after, "$list.2.0") { it.copy(text = "Disc 2") },
            change(after, "$list.2.0") { it.copy(clickable = true) },
            after + UiNode("$list.2.1", "$list.2", text = "Other"),
            change(after, "$list.1.1") { it.copy(text = "Other") },
            change(after, "$list.1.0") { it.copy(text = "Other") },
            change(after, "0.4.3") { it.copy(selected = false) },
            change(after, list) { it.copy(count = 29) },
            change(after, list) { it.copy(backward = true) },
            change(after, "$list.4.1") { it.copy(text = "Song 3") },
            change(after, "$list.6.0.0") { it.copy(text = "7") },
            change(after, "$list.4.3") { it.copy(description = "Other") },
            change(after, "$list.4.2") { it.copy(description = "Download") },
            change(after, "$list.5") { it.copy(enabled = false) },
            after.filterNot { it.path.startsWith("$list.6") }
        )) assertNull(shift(bad))
    }

    @Test fun oneDisplacedSongMustJoinTheTwoPagesWithTheNextNumber() {
        val top = shift()!!
        val full = album(true, next = true, clipped = false)
        val clipped = album(true, next = true)
        fun joined(nodes: List<UiNode>) = proof.joined(top, AppleUiModel.parse(nodes, true, top), nodes)
        assertThrows(IllegalArgumentException::class.java) {
            joined(change(clipped, "0.4.3") { it.copy(selected = false) })
        }
        assertTrue(joined(full))
        assertTrue(joined(clipped))
        for (bad in listOf(
            change(full, "$list.1.0.0") { it.copy(text = "4") },
            change(clipped, "$list.1.1") { it.copy(text = "Other") },
            change(clipped, "$list.1.2") { it.copy(description = "Download") },
            change(clipped, "$list.1.3") { it.copy(clickable = false) },
            change(clipped, "$list.2.0.0") { it.copy(text = "7") },
            change(clipped, "$list.3.1") { it.copy(text = "Song 5") },
            change(clipped, "0.4.3") { it.copy(enabled = false) },
            clipped.filterNot { it.path == "$list.2.0.0" },
            clipped.filterNot { it.path.startsWith("$list.1.") }
        )) assertFalse(joined(bad))
    }
}
