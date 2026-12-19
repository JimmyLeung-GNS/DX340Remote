package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/**
 * Apple Music 7.1 can insert a clickable "Disc 1" above the first
 * downloaded tracks. Only a forward read may cross that redraw. The
 * displaced last song must reappear at the start of the next viewport.
 * There are no action IDs or playback mappings in this proof.
 */
internal class AppleDiscHeader private constructor(
    private val first: ParsedAppleUi,
    private val artist: String,
    private val controls: List<List<UiNode>>
) {
    companion object {
        private const val ID = "com.apple.android.music:id/"
        private const val VIEW = "android.view.View"
        private const val LABEL = "android.widget.TextView"

        private fun top(page: ParsedAppleUi, nodes: List<UiNode>, artist: String, offset: Int): Boolean {
            val list = page.scroll ?: return false
            if (page.layer == null || page.visibleAlbumFingerprint == null || page.previous != null ||
                page.hiddenTitle || page.playlist || page.downloadedRoot || page.back == null ||
                list != "${page.layer}.0.0.0" || page.collectionSize == null ||
                page.rows.size !in 2..50 || page.identities.distinct().size != page.rows.size ||
                page.identities.size != page.rows.size || page.rows.any { !it.playable || it.browsable } ||
                page.trackNumbers != (1..page.rows.size).map(Int::toString) ||
                page.rows.withIndex().any { (i, row) -> row.path != "$list.${offset + i}" } ||
                !selected(nodes)) return false
            val title = nodes.singleOrNull { it.id == ID + "collection_header_title" } ?: return false
            val owner = nodes.singleOrNull { it.id == ID + "artist_name" } ?: return false
            return title.parent == "$list.1" && title.text == page.title && title.enabled &&
                !title.clickable && title.className == LABEL && owner.parent == title.parent &&
                owner.text == artist && owner.enabled && owner.className == LABEL &&
                nodes.singleOrNull { it.id == ID + "recycler_view" }?.let {
                    it.path == list && it.enabled && it.forward && !it.backward && !it.clickable && it.className == VIEW
                } == true
        }

        private fun selected(nodes: List<UiNode>) = AppleUiModel.libraryTab(nodes)?.let {
            it.id == ID + "top_level_library_page" && it.selected && it.enabled && !it.clickable
        } == true

        // Compare the whole public row, including full labels, menu and
        // download indicator. Only its location inside the list may move.
        private fun row(nodes: List<UiNode>, path: String) = nodes.filter {
            it.path == path || it.path.startsWith("$path.")
        }.map { node ->
            val relative = node.path.removePrefix(path)
            node.copy(path = relative, parent = if (relative.isEmpty()) null else relative.substringBeforeLast('.'))
        }

        fun capture(page: ParsedAppleUi, artist: String, nodes: List<UiNode>): AppleDiscHeader? {
            if (page.rows.size < 3 || !top(page, nodes, artist, 2)) return null
            val controls = page.rows.map { row(nodes, it.path) }
            for (group in controls) {
                if (group.any { !it.enabled } ||
                    group.singleOrNull { it.path.isEmpty() }?.id != ID + "collection_list_item" ||
                    group.singleOrNull { it.description == "Downloaded" }?.path != ".2" ||
                    group.singleOrNull { it.description == "Song Menu Options" && it.clickable }?.path != ".3" ||
                    group.singleOrNull { it.path == ".0.0" } == null) return null
            }
            return AppleDiscHeader(page, artist, controls)
        }
    }

    fun shifted(kind: String?, from: Int, to: Int, issue: String?, issued: ParsedAppleUi,
                nodes: List<UiNode>): ParsedAppleUi? {
        if (kind != "scroll" || from != 0 || to != 1 || issue != "STALE_LIBRARY" || issued !== first) return null
        val live = runCatching { AppleUiModel.parse(nodes, true) }.getOrNull() ?: return null
        if (!top(live, nodes, artist, 3) || live.title != first.title || live.layer != first.layer ||
            live.back != first.back || live.scroll != first.scroll || live.collectionSize!! <= first.collectionSize!! ||
            live.identities != first.identities.dropLast(1) ||
            live.rows.withIndex().any { (i, r) ->
                first.rows[i].copy(path = r.path) != r || row(nodes, r.path) != controls[i]
            }) return null
        val heading = "${live.scroll}.2"
        val disc = nodes.singleOrNull { it.path == heading } ?: return null
        val label = nodes.singleOrNull { it.parent == heading } ?: return null
        if (disc.id.isNotEmpty() || disc.className != VIEW || !disc.enabled || !disc.clickable ||
            disc.text.isNotEmpty() || disc.description.isNotEmpty() ||
            label.path != "$heading.0" || label.id.isNotEmpty() || label.className != LABEL ||
            !label.enabled || label.clickable || label.description.isNotEmpty() || label.text != "Disc 1") return null
        return live
    }

    fun joined(top: ParsedAppleUi, next: ParsedAppleUi, nodes: List<UiNode>): Boolean {
        val n = first.rows.size
        if (!selected(nodes) || next.downloadedRoot || next.playlist || !next.hiddenTitle ||
            next.title != first.title || next.collectionSize != top.collectionSize ||
            next.layer != top.layer || next.previous != top.scroll || next.back != top.back ||
            next.rows.size < 2 || next.rows.any { !it.playable || it.browsable } ||
            next.identities.size != next.rows.size || next.identities.first() != first.identities.last() ||
            next.identities.drop(1).any { it in first.identities } ||
            next.trackNumbers.size != next.rows.size || next.trackNumbers[1] != (n + 1).toString()) return false
        val boundary = next.rows.first()
        if (boundary != first.rows.last().copy(path = boundary.path)) return false
        // At the upper clip the numeral alone can be outside the window.
        val expected = when (next.trackNumbers.first()) {
            n.toString() -> controls.last()
            null -> controls.last().filterNot { it.path == ".0.0" }
            else -> return false
        }
        return row(nodes, boundary.path) == expected
    }
}
