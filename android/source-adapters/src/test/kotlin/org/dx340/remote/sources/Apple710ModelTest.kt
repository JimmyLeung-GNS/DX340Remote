package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

/** Reduced shapes from the installed 7.1.0/1635 UI. No device-specific titles or account data. */
class Apple710ModelTest {
    private val prefix = "com.apple.android.music:id/"
    private val tab = UiNode("0.5.3", "0.5", prefix + "top_level_library_page", description = "Library",
        className = "android.widget.FrameLayout", selected = true)
    @Test fun onlyACompleteDownloadedPlaylistIgnoresExtraSpaceBelowItsFooter() {
        val list = UiNode("0.2.2", "0.2", prefix + "recycler_view",
            className = "androidx.recyclerview.widget.RecyclerView", forward = true, backward = true)
        fun part(suffix: String, id: String, type: String, text: String = "", click: Boolean = false) =
            UiNode("${list.path}.$suffix", "${list.path}.$suffix".substringBeforeLast('.'), prefix + id,
                text, className = if (type == "ViewGroup") "android.view.ViewGroup" else "android.widget.$type", clickable = click)
        val owner = part("0.1", "collection_header_artist", "TextView", "Owner", true)
        val count = part("3.0", "collection_song_count_and_duration", "TextView", "2 songs, 7 minutes")
        val tree = buildList {
            add(tab)
            add(UiNode("0.2", "0", prefix + "playlist_fragment_container", className = "android.widget.ScrollView"))
            add(list)
            add(part("0", "collection_page_header", "ViewGroup"))
            add(part("0.0", "collection_header_title", "TextView", "Mix"))
            add(owner)
            for (i in 1..2) {
                add(part("$i", "collection_list_item", "ViewGroup", click = true))
                add(part("$i.0", "title", "TextView", "Song $i"))
                add(part("$i.1", "subtitle", "TextView", "Artist"))
                add(part("$i.2", "track_action_button", "ImageView").copy(description = "Downloaded Song"))
            }
            add(part("3", "playlist_footer_container", "LinearLayout"))
            add(count)
        }
        fun parsed(view: List<UiNode>) = AppleUiModel.parse(view, true)
        val complete = parsed(tree)
        assertEquals(ApplePlaylistFooter("Owner", "2 songs, 7 minutes"), complete.playlistFooter)
        assertFalse(complete.canRenew(parsed(tree - count + count.copy(text = "2 songs, 8 minutes"))))
        assertFalse(complete.canRenew(parsed(tree - owner + owner.copy(text = "Other owner"))))
        assertFalse(complete.canRenew(parsed(tree - count)))
        assertNull(complete.scroll)
        assertEquals(list.path, complete.previous)
        assertTrue(complete.sameControls(parsed(tree.map { if (it == list) it.copy(forward = false) else it })))
        for (edit in listOf(
            tree - count, tree - owner, tree + owner, tree + count, tree - count + count.copy(clickable = true),
            tree - count + count.copy(text = "3 songs, 7 minutes"),
            tree - count + count.copy(parent = list.path),
            tree + part("4", "collection_list_item", "ViewGroup", click = true),
            tree.filterNot { it.path.endsWith("2.1.2") && it.id.endsWith("track_action_button") }
        )) {
            val other = parsed(edit)
            assertNull(other.playlistFooter)
            assertEquals(list.path, other.scroll)
            assertFalse(complete.sameControls(other))
        }
        assertFalse(complete.sameControls(parsed(tree - owner + owner.copy(text = "Different"))))
        assertFalse(complete.sameControls(parsed(tree - count + count.copy(text = "2 songs, 8 minutes"))))
        assertFalse(complete.sameControls(parsed(tree.map {
            if (it.id == prefix + "title") it.copy(text = if (it.text == "Song 1") "Song 2" else "Song 1") else it
        })))
    }

    private val root = listOf(tab,
        UiNode("0.1.0", "0.1", text = "Downloaded", className = "android.widget.TextView"),
        UiNode("0.1.1", "0.1", clickable = true),
        UiNode("0.1.1.0", "0.1.1", "library_categories-Artists", "Artists"),
        UiNode("0.1.2", "0.1", "recently_added_header", "Recently Downloaded"))
    @Test fun requiresBothHeadingsInTheDownloadedList() {
        val page = AppleUiModel.parse(root, false)
        assertTrue(page.downloadedRoot)
        assertTrue(page.rows.single().browsable)
        listOf(root.dropLast(1), root.drop(1), root + UiNode("0.6", "0", "library_categories-Downloaded"),
            root.map { if (it == root.last()) it.copy(parent = "0.7") else it },
            root.map { if (it == tab) it.copy(selected = false) else it }).forEach { nodes ->
            assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(nodes, false) }
        }
    }
    @Test fun collectionBadgeMustBeANonActionSiblingOfThisTrackTitle() {
        val nodes = listOf(tab, UiNode("0.1", "0", prefix + "recycler_view", forward = true),
            UiNode("0.1.0", "0.1", prefix + "collection_header_title", "Record"),
            UiNode("0.1.1", "0.1", prefix + "collection_list_item", clickable = true),
            UiNode("0.1.1.1", "0.1.1", prefix + "title", "A"),
            UiNode("0.1.1.2", "0.1.1", className = "android.view.View", description = "Downloaded"),
            UiNode("0.1.2", "0.1", prefix + "collection_list_item", clickable = true),
            UiNode("0.1.2.1", "0.1.2", prefix + "title", "B"),
            UiNode("0.1.2.2", "0.1.2", className = "android.view.View", description = "Downloaded", clickable = true),
            UiNode("0.2.0", "0.2", className = "android.view.View", clickable = true),
            UiNode("0.2.0.0", "0.2.0", className = "android.view.View", description = "Navigate up."))
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(nodes, false) }
        val result = AppleUiModel.parse(nodes, true)
        assertEquals("0.2.0", result.back)
        assertEquals(listOf(true, false), result.rows.map { it.playable })
        val cloud = nodes.map { if (it.description == "Downloaded") it.copy(description = "Download") else it }
        assertTrue(AppleUiModel.parse(cloud, true).rows.none { it.playable })
        assertNotEquals(result.fingerprint, AppleUiModel.parse(cloud, true).fingerprint)
    }
    @Test fun hiddenAlbumHeaderNeedsProvenContinuationAndCompleteEdges() {
        val nodes = listOf(tab, UiNode("0.1", "0", prefix + "recycler_view", forward = true,
                className = "android.view.View", count = 12),
            UiNode("0.1.0", "0.1", prefix + "collection_header_title", "Album"),
            UiNode("0.1.1", "0.1", prefix + "collection_list_item", clickable = true),
            UiNode("0.1.1.1", "0.1.1", prefix + "title", "Clipped"),
            UiNode("0.1.2", "0.1", prefix + "collection_list_item", clickable = true),
            UiNode("0.1.2.1", "0.1.2", prefix + "title", "Full"),
            UiNode("0.1.2.2", "0.1.2", className = "android.view.View", description = "Downloaded"),
            UiNode("0.2.0", "0.2", className = "android.view.View", clickable = true),
            UiNode("0.2.0.0", "0.2.0", className = "android.view.View", description = "Navigate up."))
        val first = AppleUiModel.parse(nodes, true)
        val scrolled = listOf(tab, nodes[1].copy(backward = true)) + nodes.drop(3)
        val next = AppleUiModel.parse(scrolled, true, first)
        assertEquals("Album", next.title)
        assertTrue(next.hiddenTitle)
        assertEquals("Full", next.rows.single().title)
        assertTrue(next.rows.single().playable)
        assertEquals("0.1", next.previous)
        assertFalse(first.samePage(next))
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(scrolled, true) }
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(scrolled, false, first) }
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(scrolled, true, first.copy(collectionSize = 9)) }
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(scrolled.dropLast(1), true, first) }
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.parse(nodes - nodes[2], true, first) }
    }
    @Test fun albumRedrawOnlyMovesKnownLayersAndHidesOnePlayingNumber() {
        fun album(layer: String, hidden: Int? = null, gradient: Boolean = true,
                  title: String = "Two", number: String = "2", badge: String = "Downloaded"): ParsedAppleUi {
            val sibling = if (layer == "0.1") "0.2" else "0.1"
            val compose = "androidx.compose.ui.platform.ComposeView"
            val list = "$layer.0.0.0"
            val nodes = mutableListOf(tab,
                UiNode(layer, "0", className = compose),
                UiNode(sibling, "0", if (gradient) prefix + "top_and_bottom_gradients" else "", className = compose),
                UiNode(list, "$layer.0.0", prefix + "recycler_view", className = "android.view.View", forward = true, count = 12),
                UiNode("$list.0", list, prefix + "collection_header_title", "Record"))
            for (i in 1..3) {
                val path = "$list.$i"
                nodes.add(UiNode(path, list, prefix + "collection_list_item", clickable = true))
                nodes.add(UiNode("$path.1", path, prefix + "title", if (i == 2) title else "Song $i"))
                nodes.add(UiNode("$path.2", path, className = "android.view.View", description = if (i == 2) badge else "Downloaded"))
                if (hidden != i) nodes.add(UiNode("$path.0.0", "$path.0", text = if (i == 2) number else "$i",
                    className = "android.widget.TextView"))
            }
            return AppleUiModel.parse(nodes, true)
        }
        val paused = album("0.1")
        val playing = album("0.2", 2)
        assertTrue(paused.sameControls(playing))
        assertTrue(playing.sameControls(paused))
        assertTrue(playing.sameControls(album("0.2", 1)))
        assertEquals("0.2.0.0.0.2", paused.livePath(playing, "0.1.0.0.0.2"))
        assertThrows(IllegalArgumentException::class.java) { paused.livePath(playing, "0.3.0") }
        for (other in listOf(album("0.2", 2, gradient = false), album("0.1", title = "Different"),
                album("0.1", number = "9"), album("0.1", badge = "Download"), album("0.2", title = "Song 1", hidden = 2))) {
            assertFalse(paused.sameControls(other))
        }
    }
    @Test fun metadataMayGrowOnlyBelowTheFirstIdenticalNumberedAlbumForScrolling() {
        fun album(elements: Int, artist: String = "Band", badge: String = "Downloaded",
                  first: String = "First", menu: String = "Song Menu Options"): ParsedAppleUi {
            val layer = "0.1"
            val list = "$layer.0.0.0"
            val compose = "androidx.compose.ui.platform.ComposeView"
            val tree = mutableListOf(tab, UiNode(layer, "0", className = compose),
                UiNode("0.2", "0", prefix + "top_and_bottom_gradients", className = compose),
                UiNode(list, "$layer.0.0", prefix + "recycler_view", className = "android.view.View", forward = true, count = elements),
                UiNode("$list.0", list, prefix + "collection_header_title", "Record"),
                UiNode("$list.1", list, prefix + "artist_name", artist),
                UiNode("$layer.0.1", "$layer.0", className = "android.view.View", clickable = true),
                UiNode("$layer.0.1.0", "$layer.0.1", className = "android.view.View", description = "Navigate up."))
            for (i in 1..3) {
                val path = "$list.${i+1}"
                tree.add(UiNode(path, list, prefix + "collection_list_item", clickable = true))
                tree.add(UiNode("$path.1", path, prefix + "title", if (i == 1) first else "Track $i"))
                tree.add(UiNode("$path.2", path, className = "android.view.View", description = badge))
                tree.add(UiNode("$path.3", path, className = "android.view.View", description = menu, clickable = true))
                tree.add(UiNode("$path.0.0", "$path.0", text = "$i", className = "android.widget.TextView"))
            }
            return AppleUiModel.parse(tree, true)
        }
        val early = album(23)
        val late = album(28)
        assertTrue(early.canAdvanceGrowingAlbum(late))
        assertFalse(early.sameControls(late))
        assertFalse(early.canRenew(late))
        assertThrows(IllegalArgumentException::class.java) { early.livePath(late, early.rows.first().path) }
        for (changed in listOf(early, album(22), album(28, artist = "Other"), album(28, badge = "Download"),
            album(28, first = "Different"), album(28, menu = "Another action"), late.copy(hiddenTitle = true),
            late.copy(trackNumbers = listOf("2", "3", "4")), late.copy(previous = "another"),
            late.copy(layer = null), late.copy(playlist = true), late.copy(back = null))) {
            assertFalse(early.canAdvanceGrowingAlbum(changed))
        }
    }
    @Test fun renewalAllowsOnlyUniformCollectionShiftAndFreshLabels() {
        val old = ParsedAppleUi("Album",
            listOf(UiRow("0.1.1", "First", playable = true, browsable = false),
                UiRow("0.1.2", "Second", playable = true, browsable = false)),
            "0.2", "0.1", false, "frame1", listOf("first", "second"), "0.1", 10, true)
        val moved = old.copy(fingerprint = "frame2", rows = old.rows.mapIndexed { i, v -> v.copy(path = "0.2.${i+2}") },
            scroll = "0.2", previous = "0.2")
        assertTrue(old.canRenew(moved))
        assertFalse(old.samePage(moved))
        assertTrue(moved.samePage(moved.copy(fingerprint = "glyph change")))
        assertFalse(old.canRenew(moved.copy(rows = moved.rows.reversed())))
        assertFalse(old.canRenew(moved.copy(collectionSize = 11)))
        assertFalse(old.canRenew(moved.copy(identities = listOf("different", "second"))))
        assertFalse(old.canRenew(moved.copy(rows = listOf(moved.rows.first(), moved.rows.last().copy(path = "0.2.8")))))
        assertFalse(old.canRenew(moved.copy(rows = listOf(moved.rows.first(), moved.rows.last().copy(playable = false)))))
        assertFalse(old.canRenew(moved.copy(previous = null)))
        assertFalse(old.canRenew(moved.copy(back = null)))
    }
    @Test fun firstAlbumsGridKeepsItsActionsWhenBackwardScrollSettles() {
        val grid = UiNode("0.3.2", "0.3", prefix + "library_details_list", className = "android.widget.GridView",
            forward = true, backward = true)
        val cells = (2..5).flatMap { i ->
            val path = "${grid.path}.$i"
            listOf(UiNode(path, grid.path, className = "android.widget.FrameLayout", clickable = true,
                row = 1 + i / 2, column = i % 2),
                UiNode("$path.0", path, prefix + "title", "Album $i", className = "android.widget.TextView"),
                UiNode("$path.1", path, prefix + "grid_a_c_subtitle", "Band", className = "android.widget.TextView"))
        }
        val nodes = listOf(tab, UiNode("0.2", "0", prefix + "toolbar_title", "Albums"), grid,
            UiNode("0.3.2.0", grid.path, prefix + "library_details_header_parent",
                className = "android.widget.LinearLayout", row = 0, column = 0),
            UiNode("0.3.2.1", grid.path, prefix + "header_layout_parent",
                className = "android.widget.LinearLayout", row = 1, column = 0)) + cells
        fun changed(path: String, edit: (UiNode) -> UiNode) =
            AppleUiModel.parse(nodes.map { if (it.path == path) edit(it) else it }, true)
        val published = AppleUiModel.parse(nodes, true)
        val settled = changed(grid.path) { it.copy(backward = false) }
        assertNull(published.previous)
        assertTrue(published.sameControls(settled))
        assertEquals("0.3.2.2", published.livePath(settled, published.rows.first().path))
        assertFalse(published.sameControls(changed("0.3.2.2.1") { it.copy(text = "Other band") }))
        assertFalse(published.sameControls(changed("0.3.2.5.0") { it.copy(description = "Changed") }))
        assertFalse(published.sameControls(changed("0.3.2.2") { it.copy(row = 4) }))
        assertEquals(grid.path, changed("0.3.2.0") { it.copy(row = 1) }.previous)
        assertEquals(grid.path, changed("0.3.2.1") { it.copy(id = "") }.previous)
        assertEquals(grid.path, changed("0.3.2.5") { it.copy(column = 0) }.previous)
        assertEquals(grid.path, changed("0.3.2.2.1") { it.copy(text = "") }.previous)
        assertEquals(grid.path, changed("0.2") { it.copy(text = "Artist") }.previous)
    }

    @Test fun deferBothClippedTitlesUntilTheirGridRowHasArtists() {
        val cells = listOf(tab, UiNode("0.1", "0", prefix + "toolbar_title", "Albums"),
            UiNode("0.2", "0", prefix + "library_details_list", className = "android.widget.GridView", forward = true))
        fun cell(row: Int, col: Int, name: String, artist: String? = null): List<UiNode> {
            val path = "0.2.${row * 2 + col}"
            return listOfNotNull(
                UiNode(path, "0.2", className = "android.widget.FrameLayout", clickable = true, row = row, column = col),
                UiNode("$path.0", path, prefix + "title", name, className = "android.widget.TextView"),
                artist?.let { UiNode("$path.1", path, prefix + "grid_a_c_subtitle", it, className = "android.widget.TextView") })
        }
        val interior = cell(17, 0, "No artist") + cell(17, 1, "One", "Band")
        val cut = cell(18, 0, "One") + cell(18, 1, "Two")
        val complete = cell(18, 0, "One", "Band") + cell(18, 1, "Two", "Two")
        val edge = AppleUiModel.parse(cells + interior + cut, true)
        val next = AppleUiModel.parse(cells + complete, true)
        assertEquals(listOf("No artist", "One", "One", "Two"), (edge.rows + next.rows).map { it.title })
        assertEquals(listOf(null, 1701, 1800, 1801), (edge.rows + next.rows).map { it.index })
        assertEquals(edge.rows.size, edge.identities.size)
        assertEquals(3, AppleUiModel.parse(cells + interior + cell(18, 0, "One", "Band") +
            cell(18, 1, "Two", ""), true).rows.size)
        assertEquals(4, AppleUiModel.parse(cells.map { it.copy(forward = false) } + interior + cut, true).rows.size)
    }

    @Test fun artistAndAlbumRowsOpenCollectionsOnly() {
        val artists = listOf(tab, UiNode("0.1", "0", prefix + "toolbar_title", "Artists"),
            UiNode("0.2", "0", prefix + "library_details_list"),
            UiNode("0.2.1", "0.2", className = "android.widget.LinearLayout", clickable = true),
            UiNode("0.2.1.0", "0.2.1", text = "Band", className = "android.widget.TextView"))
        val artist = AppleUiModel.parse(artists, true).rows.single()
        assertTrue(artist.browsable && !artist.playable)
        val albums = listOf(tab, artists[1].copy(text = "Band"), artists[2].copy(className = "android.widget.GridView"),
            artists[3], artists[4].copy(id = prefix + "title", text = "Album"),
            UiNode("0.2.1.1", "0.2.1", prefix + "grid_a_c_subtitle", "2026"))
        val album = AppleUiModel.parse(albums, true).rows.single()
        assertEquals("2026", album.subtitle)
        assertTrue(album.browsable && !album.playable)
    }
}
