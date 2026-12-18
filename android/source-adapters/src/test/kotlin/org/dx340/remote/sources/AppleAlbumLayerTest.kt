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
    @Test fun stopAtDownloadedSongsBeforeRecommendations() {
        val list = "0.1.0.0.0"
        val footer = listOf(
            UiNode("$list.7", list, text = "15 July 2026", className = "android.widget.TextView"),
            UiNode("$list.8", list, text = "5 songs, 17 minutes", className = "android.widget.TextView"),
            UiNode("$list.9.0", "$list.9", text = "Show Complete Album", className = "android.widget.TextView", clickable = true))
        val page = parse(album(false) + footer)
        assertEquals(5, page.rows.size)
        assertTrue(page.rows.all { it.playable })
        assertNull(page.scroll)
        val count = footer[1]
        for (invalid in listOf(count.copy(text = "4 songs, 3 minutes"), count.copy(clickable = true),
            count.copy(parent = "$list.6"), count.copy(id = prefix + "title"), count.copy(path = "$list.4"),
            count.copy(text = "Show Complete Album"), count.copy(text = "5 songs, 17 minutes of music"))) {
            assertEquals(list, parse(album(false) + footer[0] + invalid).scroll)
        }
        assertEquals(list, parse(album(false) + count).scroll)
        val missing = album(false).filterNot { it.path == "$list.6.2" }
        assertEquals(list, parse(missing + footer).scroll)
    }

    @Test fun oneSongAndTwoSongAlbumsDoNotScrollIntoOtherAlbums() {
        val list = "0.1.0.0.0"
        for (size in 1..2) {
            val content = album(false).filterNot { node ->
                ((size + 2)..6).any { node.path == "$list.$it" || node.path.startsWith("$list.$it.") }
            }
            val summary = if (size == 1) "1 song, 3 minutes" else "2 songs, 5 minutes"
            val page = parse(content + listOf(
                UiNode("$list.${size + 2}", list, text = "15 July 2026", className = "android.widget.TextView"),
                UiNode("$list.${size + 3}", list, text = summary, className = "android.widget.TextView")))
            assertNull(page.scroll)
            assertEquals(size, page.rows.size)
        }
    }

    private fun single(playing: Boolean): List<UiNode> {
        val list = "0.1.0.0.0"
        val rows = album(false, if (playing) setOf(1) else emptySet()).filterNot { node ->
            (3..6).any { node.path == "$list.$it" || node.path.startsWith("$list.$it.") }
        } + listOf(
            UiNode("$list.3", list, text = "30 April 2026", className = "android.widget.TextView"),
            UiNode("$list.4", list, text = "1 song, 3 minutes", className = "android.widget.TextView"))
        fun swap(path: String) = when {
            path == "0.2" -> "0.1"
            path.startsWith("0.1") -> "0.2" + path.removePrefix("0.1")
            else -> path
        }
        return if (playing) rows.map { it.copy(path = swap(it.path), parent = it.parent?.let(::swap)) } else rows
    }

    @Test fun oneDownloadedTrackCanHideItsNumberWithACompleteSingleHeaderAndFooter() {
        val initial = parse(single(false))
        val live = parse(single(true))
        assertNotNull(live.singleAlbumProof)
        assertTrue(initial.sameControls(live))
        assertTrue(live.canRenew(initial))
        assertTrue(initial.canRenew(live))
        assertEquals("0.2.0.0.0.2", initial.livePath(live, initial.rows.single().path))
        val changes = mapOf("Group" to "Different", "Record" to "Other", "Title 1" to "Title 2",
            "30 April 2026" to "30 April 2025", "1 song, 3 minutes" to "1 song, 4 minutes")
        for ((from, to) in changes) {
            val modified = parse(single(true).map { if (it.text == from) it.copy(text = to) else it })
            assertFalse(initial.sameControls(modified))
            assertFalse(modified.canRenew(initial))
        }
        for (incomplete in listOf(
            single(true).filterNot { it.id == prefix + "artist_name" },
            single(true).filterNot { it.text == "30 April 2026" },
            single(true).map { if (it.text == "1 song, 3 minutes") it.copy(text = "2 songs, 6 minutes") else it },
            single(true).map { if (it.description == "Downloaded") it.copy(description = "Download") else it },
            single(true).map { if (it.count == 29) it.copy(count = 28) else it })) {
            assertFalse(initial.canRenew(parse(incomplete)))
            assertFalse(parse(incomplete).sameControls(initial))
        }
        assertFalse(parse(single(false).map { if (it.text == "1") it.copy(text = "2") else it }).canRenew(live))
    }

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
