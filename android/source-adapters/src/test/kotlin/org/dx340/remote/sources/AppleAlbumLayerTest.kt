package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

/** Reduced 7.1.0 tree with the mini-player reordered around the album. */
class AppleAlbumLayerTest {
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

    private fun parse(nodes: List<UiNode>) = AppleUiModel.parse(nodes, true)
    private val paused = parse(album(false))
    private val playing = parse(album(true))

    private fun reject(other: ParsedAppleUi) {
        assertFalse(paused.sameControls(other))
        assertFalse(other.sameControls(paused))
        assertThrows(IllegalArgumentException::class.java) { other.livePath(paused, other.rows.first().path) }
    }

    @Test fun fiveSongsMoveTogetherWhenPausingTrackTwo() {
        assertEquals("0.1", paused.layer)
        assertEquals("0.3", playing.layer)
        assertEquals(listOf("1", null, "3", "4", "5"), playing.trackNumbers)
        assertTrue(paused.sameControls(playing))
        assertTrue(playing.sameControls(paused))
        assertTrue(playing.canRenew(paused))
        assertTrue(paused.canRenew(playing))
        for (i in 0..4) {
            assertEquals(paused.rows[i].path, playing.livePath(paused, playing.rows[i].path))
            assertEquals(playing.rows[i].path, paused.livePath(playing, paused.rows[i].path))
        }
        assertEquals(paused.back, playing.livePath(paused, playing.back!!))
        assertEquals(playing.scroll, paused.livePath(playing, paused.scroll!!))
        assertThrows(IllegalArgumentException::class.java) { playing.livePath(paused, "0.2.0") }
    }

    @Test fun onlyTheRecognizedMiniPlayerHierarchyAllowsTranslation() {
        val nodes = album(true)
        for (root in nodes.filter { it.parent == "0" }) {
            reject(parse(nodes - root))
            for (wrong in listOf(root.copy(className = group + "Other"), root.copy(id = "other"),
                    root.copy(clickable = true), root.copy(enabled = false))) {
                reject(parse(nodes - root + wrong))
            }
        }
        reject(parse(nodes + UiNode("0.5", "0", className = compose)))
        reject(parse(nodes.map { if (it.path == "0.4.3") it.copy(path = "0.4.2") else it }))
    }

    @Test fun onlyOneMissingNumberInAnOtherwiseOrderedAlbum() {
        reject(parse(album(true, setOf(1, 2))))
        reject(parse(album(true).map { if (it.text == "3") it.copy(text = "4") else it }))
        val renumbered = parse(album(false).map { if (it.text == "2") it.copy(text = "9") else it })
        assertFalse(playing.sameControls(renumbered))
        assertFalse(playing.canRenew(renumbered))
    }

    @Test fun shiftedLayerDoesNotAuthorizeAChangedAlbumOrControl() {
        for ((from, to) in listOf("artist_name" to "Different artist", "collection_header_title" to "Different album")) {
            val other = parse(album(true).map { if (it.id == prefix + from) it.copy(text = to) else it })
            reject(other)
            assertFalse(paused.canRenew(other))
        }
        reject(parse(album(true).filterNot { it.id == prefix + "artist_name" }))
        reject(parse(album(true).map { if (it.count == 29) it.copy(count = 30) else it }))
        reject(parse(album(true).map { if (it.text == "Title 2") it.copy(text = "Title 3") else it }))
        reject(parse(album(true).map { if (it.description == "Song Menu Options") it.copy(description = "Other") else it }))
        reject(parse(album(true).map { if (it.path.endsWith(".3.2")) it.copy(description = "Download") else it }))
    }

    @Test fun identicalAmbiguousTracksCannotBorrowAnActionFromTheOtherLayer() {
        fun duplicate(playing: Boolean) = parse(album(playing).map {
            if (it.text == "Title 2") it.copy(text = "Title 1") else it
        })
        assertFalse(duplicate(false).sameControls(duplicate(true)))
        assertFalse(duplicate(true).canRenew(duplicate(false)))
    }
}
