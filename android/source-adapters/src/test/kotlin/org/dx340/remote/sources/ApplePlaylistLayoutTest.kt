package org.dx340.remote.sources

import org.dx340.remote.sources.ApplePlaylistLayout.Area
import org.dx340.remote.sources.ApplePlaylistLayout.Crop
import org.junit.Assert.*
import org.junit.Test

class ApplePlaylistLayoutTest {
    private val prefix = "com.apple.android.music:id/"
    private val display = Area(0, 0, 1080, 2160)
    private val list = UiNode("0.1", "0", prefix + "library_details_list",
        className = "androidx.recyclerview.widget.RecyclerView")
    private val tile = UiNode("0.1.0", "0.1", className = "android.view.ViewGroup", clickable = true)
    private val title = UiNode("0.1.0.0", "0.1.0", text = "Mix", description = "Mix", className = "android.widget.TextView")
    private val row = UiRow(tile.path, "Mix", playable = false, browsable = true)
    private val nodes = listOf(list, tile, title)
    private val boxes = mapOf(list.path to display, tile.path to Area(0, 391, 1080, 603),
        title.path to Area(252, 443, 1030, 506))
    private fun plan(tree: List<UiNode> = nodes, bounds: Map<String, Area> = boxes,
                     screen: Area = display, blocked: List<Area> = emptyList(), name: String = "Playlists") =
        ApplePlaylistLayout.plan(tree, listOf(row), name, bounds, screen, blocked)

    @Test fun cropExcludesTextAndTouchesOnlyVerifiedRow() {
        assertEquals(Crop(0, Area(45, 416, 207, 578), 84), plan().single())
        assertEquals(plan(), plan(blocked = listOf(Area(207, 417, 600, 500))))
        assertTrue(plan(blocked = listOf(Area(206, 417, 600, 500))).isEmpty())
        assertTrue(plan(nodes + list.copy(path = "0.2")).isEmpty())
        assertTrue(plan(nodes + UiNode("0.5", "0", prefix + "player_controls")).isEmpty())
        assertTrue(plan(nodes + UiNode("0.5", "0", prefix + "message")).isEmpty())
        assertTrue(plan(nodes + UiNode("0.5", "0", prefix + "mini_player_content"),
            boxes + ("0.5" to Area(0, 450, 1080, 600))).isEmpty())
        assertTrue(plan(screen = Area(0, 0, 2160, 1080)).isEmpty())
        assertTrue(plan(bounds = boxes - title.path).isEmpty())
        assertTrue(plan(nodes.dropLast(1) + title.copy(description = "")).isEmpty())
        assertTrue(plan(nodes.dropLast(1) + title.copy(text = "Other")).isEmpty())
        assertTrue(plan(listOf(list, tile.copy(enabled = false), title)).isEmpty())
        assertTrue(plan(bounds = boxes + (tile.path to Area(0, 330, 1080, 603))).isEmpty())
    }
    @Test fun gridDoesNotIncludeToolbarOrPartialTiles() {
        val tree = listOf(list.copy(className = "android.widget.GridView"), tile, title.copy(id = prefix + "title"))
        val bounds = boxes + mapOf(tile.path to Area(42, 400, 519, 1018),
            title.path to Area(42, 888, 519, 948))
        assertEquals(Crop(0, Area(45, 403, 516, 874), 112), plan(tree, bounds, name = "Albums").single())
        assertTrue(plan(tree, bounds + (title.path to Area(42, 667, 519, 725)), name = "Albums").isEmpty())
        assertTrue(plan(tree, bounds + (tile.path to Area(42, 398, 414, 1018)), name = "Albums").isEmpty())
    }

    private val control = Area(911, 1349, 1122, 1671)
    private fun gridTile(y: Int, column: Int = 1, blocked: List<Area> = listOf(control),
                         extra: UiNode? = null, position: Int = 500 + column,
                         subtitle: String = "Artist", height: Int = 618, floor: Int = 1724,
                         section: String = "Albums", titleTop: Int = 488, artistHeight: Int = 49,
                         artistName: String = "Artist", extraArea: Area? = null): List<Crop> {
        val x = 42 + 519 * column
        val grid = list.copy(className = "android.widget.GridView")
        val item = tile.copy(className = "android.widget.FrameLayout", row = 5, column = column)
        val label = title.copy(id = prefix + "title", description = "")
        val artist = label.copy(path = item.path + ".1", id = prefix + "grid_a_c_subtitle", text = artistName)
        val player = UiNode("0.2", "0", prefix + "mini_player_content")
        val tree = listOfNotNull(grid, item, label, artist, player, extra)
        val areas = mutableMapOf(grid.path to Area(0, 528, 1080, 2160), item.path to Area(x, y, x + 477, y + height),
            label.path to Area(x, y + titleTop, x + 477, y + titleTop + 49),
            artist.path to Area(x, y + titleTop + 49, x + 477, y + titleTop + 49 + artistHeight),
            player.path to Area(53, floor, 1027, 1850))
        if (extra != null) areas[extra.path] = extraArea ?: Area(x + 36, y + 44, x + 100, y + 182)
        return ApplePlaylistLayout.plan(tree, listOf(row.copy(index = position, subtitle = subtitle)), section,
            areas, display, blocked)
    }

    @Test fun measuredRightControlOnlyReducesTheAffectedAlbum() {
        assertEquals(Crop(0, Area(45, 1219, 516, 1690), 112), gridTile(1216, 0).single())
        assertEquals(Crop(0, Area(575, 1230, 1024, 1679), 112), gridTile(1216, blocked = emptyList()).single())
        assertEquals(Crop(0, Area(564, 1285, 903, 1624), 112), gridTile(1216).single())
        assertEquals(Crop(0, Area(582, 907, 1016, 1341), 112), gridTile(904).single())
        assertEquals(Crop(0, Area(50, 1255, 511, 1716), 112), gridTile(1252, 0).single())
        assertEquals(Crop(0, Area(564, 1316, 903, 1655), 112), gridTile(1252).single())
    }

    @Test fun rightTileKeepsTheSameClearInteriorAsTheScrollBubbleFades() {
        val bubble = UiNode("0.4", "0", prefix + "fastscroller_bubble", clickable = true,
            className = "android.widget.ImageView", description = "A")
        val initial = gridTile(556)
        assertEquals(Area(575, 570, 1024, 1019), initial.single().area)
        for (y in listOf(535, 545)) {
            assertEquals(initial, gridTile(556, extra = bubble, extraArea = Area(1032, y, 1080, y + 79)))
            assertTrue(gridTile(556, extra = bubble, extraArea = Area(1023, y, 1080, y + 79)).isEmpty())
        }
        assertTrue(gridTile(556, blocked = listOf(Area(1023, 570, 1080, 614))).isEmpty())
    }

    @Test fun albumArtAlignsToBothMeasuredTallCaptionVariants() {
        for (extra in listOf(7, 9)) {
            val height = 618 + extra
            val left = gridTile(985, 0, height = height, titleTop = 488 + extra).single()
            assertEquals(Area(45, 988 + extra, 516, 1459 + extra), left.area)
            val right = gridTile(985, height = height, artistHeight = 49 + extra).single()
            assertEquals(353, right.area.width)
            assertFalse(right.area.overlaps(control))
            assertTrue(gridTile(985, 0, height = height).isEmpty())
            assertTrue(gridTile(985, 0, height = height, titleTop = 489, artistHeight = 48 + extra).isEmpty())
        }
        assertEquals(471, gridTile(680, 0, subtitle = "Mix", artistName = "Mix").single().area.width)
        assertTrue(gridTile(680, 0, height = 626, artistHeight = 57).isEmpty())
    }

    @Test fun topEdgeRequiresAnIdentifiedVisibleSquareAndBothLabels() {
        val cut = gridTile(528, 0, height = 478, titleTop = 348).single()
        assertEquals(Area(115, 531, 446, 862), cut.area)
        assertTrue(gridTile(527, 0, height = 478, titleTop = 348).isEmpty())
        assertTrue(gridTile(529, 0, height = 478, titleTop = 348).isEmpty())
        assertTrue(gridTile(528, 0, height = 477, titleTop = 347).isEmpty())
        assertTrue(gridTile(528, 0, height = 478, titleTop = 347).isEmpty())
        assertTrue(gridTile(528, 0, height = 478, titleTop = 348, position = 501).isEmpty())
        assertTrue(gridTile(528, 0, height = 478, titleTop = 348, blocked = listOf(cut.area)).isEmpty())
        assertTrue(gridTile(528, 0, height = 595, titleTop = 465, extra = UiNode("0.4", "0", text = "Overlay")).isEmpty())
    }

    @Test fun albumInteriorRejectsUnrecognizedInterference() {
        assertTrue(gridTile(1216, blocked = listOf(control.copy(x = 912))).isEmpty())
        assertTrue(gridTile(1216, blocked = listOf(control, Area(650, 1205, 799, 1380))).isEmpty())
        assertTrue(gridTile(1216, extra = UiNode("0.4", "0", text = "dialog")).isEmpty())
        assertTrue(gridTile(1216, extra = UiNode("0.1.0.2", "0.1.0", clickable = true)).isEmpty())
        assertTrue(gridTile(1216, floor = 1723).isEmpty())
    }

    @Test fun albumInteriorRejectsMissingIdentityOrSeverelyClippedTiles() {
        assertTrue(gridTile(1216, position = 500).isEmpty())
        assertTrue(gridTile(1216, subtitle = "Other").isEmpty())
        assertTrue(gridTile(1216, section = "Playlists").isEmpty())
        assertTrue(gridTile(1216, height = 615).isEmpty())
        assertTrue(gridTile(1528, 0).isEmpty())
        assertTrue(gridTile(1528).isEmpty())
        assertTrue(gridTile(528, height = 334).isEmpty())
    }
    @Test fun playlistHeaderCannotIncludeAccountTextOrAnOverlay() {
        val container = UiNode("0", null, prefix + "playlist_fragment_container")
        val tree = listOf(container, list.copy(id = prefix + "recycler_view"),
            tile.copy(id = prefix + "collection_page_header"), title.copy(id = prefix + "collection_header_title"))
        val bounds = boxes + mapOf(tile.path to Area(0, 210, 1080, 1382),
            title.path to Area(42, 977, 1038, 1043))
        assertEquals(Crop(-1, Area(196, 243, 884, 931), 112), plan(tree, bounds, name = "Mix").single())
        assertTrue(plan(tree, bounds, name = "Another").isEmpty())
        assertTrue(plan(tree.drop(1), bounds, name = "Mix").isEmpty())
        assertTrue(plan(tree + UiNode("0.1.0.1", tile.path, prefix + "collection_header_artist"),
            bounds + ("0.1.0.1" to Area(145, 852, 601, 947)), name = "Mix").isEmpty())
        assertTrue(plan(tree, bounds, blocked = listOf(Area(220, 244, 380, 300)), name = "Mix").isEmpty())
    }
    @Test fun wideAlbumUsesOnlyTheClearInteriorOfTheNamedImage() {
        val grid = list.copy(id = prefix + "recycler_view", className = "android.view.View", count = 36)
        val art = tile.copy(id = prefix + "collection_header_image_view", className = "android.view.View",
            clickable = false)
        val image = UiNode("0.1.0.0", art.path, className = "android.widget.ImageView", description = "Mix")
        val caption = UiNode("0.1.1", grid.path, className = "android.view.View")
        val label = title.copy(id = prefix + "collection_header_title", path = "0.1.1.0", parent = caption.path)
        val bar = UiNode("0.2", "0", className = "android.view.View")
        val tree = listOf(grid, art, image, caption, label, bar)
        val wide = Area(0, 37, 1080, 1477)
        val bounds = mapOf(grid.path to display, art.path to wide, image.path to wide,
            caption.path to Area(53, 1064, 1027, 1477), label.path to Area(179, 1122, 902, 1191),
            bar.path to Area(0, 0, 1080, 231))
        fun test(view: List<UiNode> = tree, areas: Map<String, Area> = bounds, cover: Area? = null) =
            plan(view, areas, blocked = listOfNotNull(cover), name = "Mix")
        assertEquals(Crop(-1, Area(140, 248, 940, 1048), 112), test().single())
        assertEquals(test(), test(cover = Area(0, 0, 1080, 248)))
        assertTrue(test(cover = Area(939, 1047, 1030, 1650)).isEmpty())
        assertTrue(test(tree - image).isEmpty())
        assertTrue(test(tree - image + image.copy(description = "Other")).isEmpty())
        assertTrue(test(tree - image + image.copy(clickable = true)).isEmpty())
        assertTrue(test(tree - caption).isEmpty())
        assertTrue(test(tree + image.copy(path = "0.1.0.1")).isEmpty())
        assertTrue(test(areas = bounds - label.path).isEmpty())
        assertTrue(test(areas = bounds + (image.path to wide.copy(y = 35))).isEmpty())
        assertTrue(test(areas = bounds + (caption.path to Area(53, 1040, 1027, 1477))).isEmpty())
        assertTrue(test(areas = bounds + (bar.path to Area(0, 0, 1080, 249))).isEmpty())
        assertTrue(test(tree + UiNode("0.3", "0", text = "Dialog", className = "android.view.View"),
            bounds + ("0.3" to display)).isEmpty())
    }

    @Test fun insetAlbumRejectsAnUnexpectedHolderOrUnknownSurface() {
        val tree = listOf(list.copy(id = prefix + "recycler_view", className = "android.view.View", count = 14),
            tile.copy(id = prefix + "collection_header_image_view", className = "android.view.View", clickable = false),
            title.copy(id = prefix + "collection_header_title", path = "0.1.1.0", parent = "0.1.1"),
            UiNode("0.1.0.0", tile.path, className = "android.view.View"),
            UiNode("0.1.0.0.0", "0.1.0.0", className = "android.widget.ImageView", description = "Mix"))
        val bounds = mapOf(list.path to display, tile.path to Area(0, 268, 1080, 990),
            "0.1.1.0" to Area(53, 1048, 1027, 1191), "0.1.0.0.0" to Area(179, 268, 901, 990))
        assertTrue(plan(tree.dropLast(1), bounds, name = "Mix").isEmpty())
        assertTrue(plan(tree.dropLast(1) + tree.last().copy(description = "Other"), bounds, name = "Mix").isEmpty())
        assertEquals(Crop(-1, Area(186, 275, 894, 983), 112), plan(tree, bounds, name = "Mix").single())
        assertTrue(plan(tree, bounds + (tile.path to Area(0, 37, 1080, 1477)), name = "Mix").isEmpty())
        assertTrue(plan(tree, bounds - "0.1.1.0", name = "Mix").isEmpty())
    }
}
