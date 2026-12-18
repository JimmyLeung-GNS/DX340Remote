package org.dx340.remote.sources

/** Geometry only for reading covers. No rectangle is ever used to issue an input.
 * Restrict the old display-only screenshot API to the measured portrait layout,
 * complete, visible frames and strict row/title pairs of Apple Music 7.1. */
object ApplePlaylistLayout {
    private const val PREFIX = "com.apple.android.music:id/"
    data class Area(val x: Int, val y: Int, val right: Int, val bottom: Int) {
        val width get() = right - x
        val height get() = bottom - y
        fun contains(r: Area) = x <= r.x && y <= r.y && right >= r.right && bottom >= r.bottom
        fun overlaps(r: Area) = x < r.right && right > r.x && y < r.bottom && bottom > r.y
    }
    data class Crop(val index: Int, val area: Area, val side: Int)
    const val HEADER = -1

    // In the edge-to-edge layout the direct, named ImageView extends behind
    // controls and text. Only the interior between the toolbar (through 231)
    // and the caption (from 1064) is unobscured on this exact layout.
    private fun wideAlbum(nodes: List<UiNode>, list: UiNode, art: UiNode, album: UiNode,
                          boxes: Map<String, Area>, blocked: List<Area>, floor: Int): Crop? {
        val image = nodes.singleOrNull { it.parent == art.path } ?: return null
        val caption = nodes.singleOrNull { it.path == album.parent && it.parent == list.path } ?: return null
        if (image.className != "android.widget.ImageView" || image.id.isNotEmpty() ||
            image.text.isNotEmpty() || image.description != album.text || !image.enabled || image.clickable ||
            !album.enabled || album.clickable || caption.className != "android.view.View" ||
            caption.id.isNotEmpty() || caption.clickable || boxes[image.path] != boxes[art.path] ||
            boxes[caption.path] != Area(53, 1064, 1027, 1477) ||
            boxes[list.path] != Area(0, 0, 1080, 2160)) return null
        val label = boxes[album.path] ?: return null
        if (label.y != 1122 || label.bottom != 1191 || label.width <= 0 ||
            !boxes.getValue(caption.path).contains(label)) return null
        val square = Area(140, 248, 940, 1048)
        if (square.bottom > floor || blocked.any { it.overlaps(square) }) return null
        // An in-app sheet can be a sibling of the list. Only inert, known
        // full-screen containers can surround the image in this variant.
        for (node in nodes) {
            if (node === art || node === image || node === list) continue
            val frame = boxes[node.path] ?: return null
            if (!frame.overlaps(square)) continue
            if (node.path.startsWith(list.path + ".") || frame != boxes[list.path] || node.clickable ||
                node.text.isNotEmpty() || node.description.isNotEmpty() || when (node.className) {
                    "android.view.View", "android.widget.FrameLayout" -> node.id.isNotEmpty()
                    "androidx.compose.ui.platform.ComposeView" -> node.id !in setOf("", PREFIX + "dialogs_host",
                        PREFIX + "top_and_bottom_gradients")
                    "android.view.ViewGroup" -> node.id != PREFIX + "player_coordinator"
                    else -> true
                }) return null
        }
        return Crop(HEADER, square, 112)
    }

    // Read only measured album or playlist headers. Never include account
    // names, titles or adjacent controls in the preview.
    private fun header(nodes: List<UiNode>, list: UiNode, title: String, boxes: Map<String, Area>,
                       blocked: List<Area>, floor: Int): Crop? {
        if (list.id != PREFIX + "recycler_view") return null
        if (list.className == "android.view.View" && list.count > 0) {
            val art = nodes.singleOrNull { it.id == PREFIX + "collection_header_image_view" && it.parent == list.path &&
                it.className == "android.view.View" && !it.clickable && it.enabled } ?: return null
            val album = nodes.singleOrNull { it.id == PREFIX + "collection_header_title" &&
                it.path.startsWith(list.path + ".") && it.className == "android.widget.TextView" &&
                it.text == title && it.text.isNotBlank() } ?: return null
            if (boxes[art.path] == Area(0, 37, 1080, 1477))
                return wideAlbum(nodes, list, art, album, boxes, blocked, floor)
            // The anonymous Compose ImageView names the exact album. Its
            // parent fills a larger decorative area that must not be cropped.
            val holder = nodes.singleOrNull { it.parent == art.path && it.id.isEmpty() &&
                it.className == "android.view.View" && !it.clickable && it.text.isEmpty() && it.description.isEmpty() }
                ?: return null
            val image = nodes.singleOrNull { it.parent == holder.path && it.id.isEmpty() &&
                it.className == "android.widget.ImageView" && !it.clickable && it.text.isEmpty() && it.description == title }
                ?: return null
            if (boxes[art.path] != Area(0, 268, 1080, 990) || boxes[album.path]?.y !in 1040..1130 ||
                boxes[image.path] != Area(179, 268, 901, 990)) return null
            val square = Area(186, 275, 894, 983)
            if (square.bottom > floor || blocked.any { it.overlaps(square) } ||
                nodes.any { it !== art && it !== holder && it !== image &&
                    it.path.startsWith(list.path + ".") && boxes[it.path]?.overlaps(square) != false }) return null
            return Crop(HEADER, square, 112)
        }
        if (list.className != "androidx.recyclerview.widget.RecyclerView" ||
            nodes.singleOrNull { it.path == list.parent }?.id != PREFIX + "playlist_fragment_container") return null
        val header = nodes.singleOrNull { it.parent == list.path && it.id == PREFIX + "collection_page_header" &&
            it.className == "android.view.ViewGroup" && it.enabled } ?: return null
        val label = nodes.singleOrNull { it.parent == header.path && it.id == PREFIX + "collection_header_title" &&
            it.className == "android.widget.TextView" && it.text == title && it.text.isNotBlank() } ?: return null
        val box = boxes[header.path] ?: return null
        val text = boxes[label.path] ?: return null
        if (box != Area(0, 210, 1080, 1382) || text != Area(42, 977, 1038, 1043)) return null
        val cover = Area(196, 243, 884, 931)
        if (cover.bottom > floor || blocked.any { it.overlaps(cover) } ||
            nodes.any { it.path.startsWith(header.path + ".") && boxes[it.path]?.overlaps(cover) != false }) return null
        return Crop(HEADER, cover, 112)
    }

    // The DX340 has a floating system control over the right edge of some
    // Albums rows. Only the verified artwork interior above or beside it and
    // clear of both the section header and player may be read.
    private fun albumInterior(nodes: List<UiNode>, boxes: Map<String, Area>, blocked: List<Area>,
                              list: UiNode, tile: UiNode, title: UiNode, row: UiRow,
                              box: Area, text: Area, floor: Int): Area? {
        if (list.id != PREFIX + "library_details_list" || boxes[list.path] != Area(0, 528, 1080, 2160) ||
            tile.className != "android.widget.FrameLayout" || tile.id.isNotEmpty() ||
            tile.text.isNotEmpty() || tile.description.isNotEmpty() || tile.row !in 2..100000 ||
            tile.column !in 0..1 || row.index != tile.row * 100 + tile.column || row.playable ||
            box.x != 42 + 519 * tile.column || box.width != 477 || title.id != PREFIX + "title" ||
            floor != 1724 || title.clickable || title.text != row.title ||
            text != Area(box.x, text.y, box.right, text.y + 49)) return null
        val artist = nodes.singleOrNull { it.parent == tile.path && it.id == PREFIX + "grid_a_c_subtitle" }
            ?: return null
        val caption = boxes[artist.path] ?: return null
        if (artist.text.isBlank() || artist.text != row.subtitle || artist.clickable ||
            artist.className != "android.widget.TextView" ||
            caption != Area(box.x, text.bottom, box.right, box.bottom - 32)) return null

        // Some captions are 7 or 9 px taller. Their neighbour has the
        // corresponding inset above its art. Anchor to the title in both
        // columns. At the top limit the crop to the visible portion.
        val inset = text.y - box.y
        val measured = when (box.height) {
            618 -> inset == 488
            625 -> inset == 488 || inset == 495
            627 -> inset == 488 || inset == 497
            in 478..607 -> box.y == 528 && inset == box.height - 130
            else -> false
        }
        if (!measured) return null
        val art = Area(box.x + 3, maxOf(box.y, text.y - 488) + 3, box.right - 3, text.y - 14)

        // Only allow the measured obstruction. Leave a margin on all clipped
        // edges and retain at least 70% of the original width and height.
        val control = Area(911, 1349, 1122, 1671)
        if (blocked.any { it.overlaps(art) && it != control }) return null
        val clearBottom = minOf(art.bottom, floor - 8)
        // Apple draws a transient scroll bubble starting at x=1032. Leave
        // eight pixels clear in the right column on BOTH layout samples.
        // An unexpected overlay inside this smaller square still rejects it.
        val side = minOf(if (tile.column == 1) 449 else art.width, clearBottom - art.y)
        val crop = if (blocked.none { it.overlaps(art) }) {
            val x = art.x + (art.width - side) / 2
            val y = art.y + (clearBottom - art.y - side) / 2
            Area(x, y, x + side, y + side)
        } else {
            val above = minOf(side, control.y - 8 - art.y)
            val beside = minOf(side, control.x - 8 - art.x)
            if (above >= beside) {
                val x = art.x + (art.width - above) / 2
                Area(x, art.y, x + above, art.y + above)
            } else {
                val y = art.y + (clearBottom - art.y - beside) / 2
                Area(art.x, y, art.x + beside, y + beside)
            }
        }
        if (crop.width < 330 || !art.contains(crop)) return null
        for (node in nodes) {
            if (node === tile || node === list) continue
            val frame = boxes[node.path] ?: return null
            if (!frame.overlaps(crop)) continue
            if (node.clickable || node.text.isNotEmpty() || node.description.isNotEmpty() ||
                node.path.startsWith(list.path + ".")) return null
            if (node.path == list.parent && node.id == PREFIX + "coordinator" &&
                node.className == "android.widget.ScrollView" && frame == Area(0, 231, 1080, 2160)) continue
            if (frame != Area(0, 0, 1080, 2160) || when (node.className) {
                    "android.view.View", "android.widget.FrameLayout" -> node.id.isNotEmpty()
                    "androidx.compose.ui.platform.ComposeView" -> node.id !in setOf(PREFIX + "dialogs_host",
                        PREFIX + "top_and_bottom_gradients")
                    "android.view.ViewGroup" -> node.id != PREFIX + "player_coordinator"
                    else -> true
                }) return null
        }
        return crop
    }

    fun plan(nodes: List<UiNode>, rows: List<UiRow>, section: String, boxes: Map<String, Area>,
             display: Area, blocked: List<Area>): List<Crop> {
        if (display != Area(0, 0, 1080, 2160) || rows.size !in 1..50 || blocked.size > 64 ||
            nodes.any { it.id == PREFIX + "player_controls" || it.id == PREFIX + "message" }) return emptyList()
        val list = nodes.singleOrNull { it.id in setOf(PREFIX + "library_details_list", PREFIX + "recycler_view") }
            ?: return emptyList()
        val viewport = boxes[list.path] ?: return emptyList()
        val ceiling = maxOf(viewport.y, 216)
        val floor = minOf(1850, nodes.filter { it.id in setOf(PREFIX + "mini_player_content", PREFIX + "top_level_library_page") }
            .mapNotNull { boxes[it.path]?.y }.minOrNull() ?: display.bottom)
        val byPath = nodes.associateBy { it.path }
        val top = header(nodes, list, section, boxes, blocked, floor)
        val planned = rows.mapIndexedNotNull { index, row ->
            val tile = byPath[row.path] ?: return@mapIndexedNotNull null
            if (!tile.enabled || !tile.clickable || tile.parent != list.path) return@mapIndexedNotNull null
            val box = boxes[row.path] ?: return@mapIndexedNotNull null
            val album = section == "Albums" && list.className == "android.widget.GridView" && row.browsable
            val title = nodes.singleOrNull { it.parent == row.path && it.className == "android.widget.TextView" &&
                (!album || it.id == PREFIX + "title") &&
                it.text.take(128) == row.title && it.text.isNotEmpty() } ?: return@mapIndexedNotNull null
            val text = boxes[title.path] ?: return@mapIndexedNotNull null
            if (!box.contains(text) || !viewport.contains(box) || !display.contains(box)) return@mapIndexedNotNull null
            val square = when {
                album && tile.className == "android.widget.FrameLayout" ->
                    albumInterior(nodes, boxes, blocked, list, tile, title, row, box, text, floor)
                        ?: return@mapIndexedNotNull null
                row.browsable && list.className == "android.widget.GridView" &&
                    box.width in 475..479 && box.height in 614..622 && text.y - box.y in 484..492 &&
                    text.x == box.x && title.id == PREFIX + "title" ->
                    Area(box.x + 3, box.y + 3, box.right - 3, box.y + box.width - 3)
                box.x != 0 || box.right != 1080 -> return@mapIndexedNotNull null
                section == "Playlists" && row.browsable && tile.className == "android.view.ViewGroup" &&
                    text.x == 252 && box.height in 209..233 && title.description == title.text ->
                    Area(45, box.bottom - 187, 207, box.bottom - 25)
                section == "Artists" && row.browsable && tile.className == "android.widget.LinearLayout" &&
                    text.x == 210 && box.height in 146..150 ->
                    Area(44, box.y + 13, 166, box.y + 135)
                tile.id == PREFIX + "small_list_d_item" && text.x == 221 && box.height in 166..170 ->
                    Area(55, box.y + 23, 177, box.y + 145)
                tile.id == PREFIX + "collection_list_item" && text.x == 200 && box.height in 145..149 ->
                    Area(44, box.y + 13, 166, box.y + 135)
                else -> return@mapIndexedNotNull null
            }
            if (!box.contains(square) || square.y < ceiling || square.bottom > floor || square.overlaps(text) ||
                blocked.any { it.overlaps(square) }) return@mapIndexedNotNull null
            Crop(index, square, if (square.width >= 300) 112 else if (square.width >= 150) 84 else 54)
        }
        return (listOfNotNull(top) + planned).take(10)
    }
}
