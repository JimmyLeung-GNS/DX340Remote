package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiRow

/** Apple Music 7.1.0's Downloaded playlist header. These start a collection.
 * An expanded player's shuffle toggle (even over this page) is never eligible. */
internal data class ApplePlaylistControls private constructor(
    val play: UiNode, val shuffle: UiNode, private val owner: String, private val title: String,
    private val rows: List<UiRow>, private val edge: List<UiNode>
) {
    enum class Button(val key: String) { PLAY("playlistPlayId"), SHUFFLE("playlistShuffleId") }
    operator fun get(button: Button) = if (button == Button.PLAY) play else shuffle

    fun matches(page: ParsedAppleUi, nodes: List<UiNode>) = this == capture(page, nodes)

    // A known, passive empty message can preserve a route back to the list,
    // never the right to play it. Bind the header to the original pair too.
    fun matchesEmptyPlaylist(page: ParsedAppleUi, nodes: List<UiNode>, child: AppleSectionReturn.Child,
                             positions: Map<String, Int>): Boolean {
        if (page.title != title || page.rows != rows ||
            child.inspectPlaylist(page, nodes, positions) != ApplePlaylistCheck.EMPTY) return false
        val header = nodes.singleOrNull { it.id == ID + "collection_page_header" } ?: return false
        return pair(header, nodes) == (play to shuffle)
    }

    // A short playlist can expose its last tracks and footer after one read.
    // Bind it to the opening header even if the phone has scrolled away.
    fun covers(opening: ApplePlaylistControls) = title == opening.title && owner == opening.owner &&
        rows.take(opening.rows.size) == opening.rows

    companion object {
        private const val ID = "com.apple.android.music:id/"
        private const val TEXT = "android.widget.TextView"
        private const val LINEAR = "android.widget.LinearLayout"

        private fun pair(header: UiNode, nodes: List<UiNode>): Pair<UiNode, UiNode>? {
            fun button(id: String, type: String, parent: String, clickable: Boolean = true) =
                nodes.singleOrNull { it.id == ID + id }?.takeIf {
                    it.enabled && it.className == type && it.parent == parent && it.clickable == clickable
                }
            val bar = button("playback_buttons", LINEAR, header.path) ?: return null
            val shuffle = button("button_shuffle", "android.widget.FrameLayout", bar.path) ?: return null
            val play = button("button_play", LINEAR, bar.path) ?: return null
            val label = button("button_label", TEXT, play.path, false) ?: return null
            if (shuffle.path != bar.path + ".0" || shuffle.description != "play shuffled" ||
                play.path != bar.path + ".1" || play.description != "Play" ||
                label.path != play.path + ".0" || label.text != "Play" || label.description.isNotEmpty() ||
                listOf(bar, shuffle, play).any { it.text.isNotEmpty() || it.selected || it.forward || it.backward } ||
                nodes.count { it.path.startsWith(bar.path + ".") } != 3) return null
            return play to shuffle
        }

        fun capture(page: ParsedAppleUi, nodes: List<UiNode>): ApplePlaylistControls? {
            if (!page.playlist || page.downloadedRoot || page.hiddenTitle || page.back == null ||
                page.title.isBlank() || page.rows.size !in 2..50 || page.rows.any {
                    !it.playable || it.browsable || it.title.isBlank() || it.subtitle.isBlank()
                } || page.previous != null && page.playlistFooter == null ||
                !ApplePlaylistCheck.playlistSurface(nodes) || AppleUiModel.libraryTab(nodes)?.selected != true ||
                AppleUiModel.back(nodes)?.path != page.back ||
                nodes.any { it.id.startsWith(ID + "error_page_") || it.id == ID + "new_playlist_add_music_container" })
                return null
            fun unique(id: String, type: String, parent: String, click: Boolean = false) =
                nodes.singleOrNull { it.id == ID + id }?.takeIf {
                    it.enabled && it.className == type && it.parent == parent && it.clickable == click
                }
            val surface = unique("playlist_fragment_container", "android.widget.ScrollView", "0") ?: return null
            val list = unique("recycler_view", "androidx.recyclerview.widget.RecyclerView", surface.path) ?: return null
            if (!ApplePlaylistCheck.completePaths(nodes, surface.path) ||
                list.path != (page.scroll ?: page.previous ?: list.path) ||
                list.backward != (page.previous != null) || page.scroll == null && page.playlistFooter == null) return null
            val header = unique("collection_page_header", "android.view.ViewGroup", list.path) ?: return null
            if (header.path != list.path + ".0" ||
                unique("collection_header_title", TEXT, header.path)?.text != page.title) return null
            val owner = unique("collection_header_artist", TEXT, header.path, true)?.text ?: return null
            if (owner.isBlank() || owner.length >= 512 || page.title.length >= 512) return null
            val (play, shuffle) = pair(header, nodes) ?: return null

            val children = nodes.filter { it.parent == list.path }
            val tracks = nodes.filter { it.id == ID + "collection_list_item" }
            val count = page.rows.size
            if (tracks.size !in count..count + 1 || children.size != tracks.size + (if (page.playlistFooter == null) 1 else 2) ||
                page.rows.withIndex().any { (i, row) ->
                    row.path != list.path + "." + (i + 1) || tracks[i].parent != list.path ||
                        !ApplePlaylistCheck.track(tracks[i], row, nodes, false)
                }) return null
            page.playlistFooter?.let { footer ->
                val foot = unique("playlist_footer_container", LINEAR, list.path) ?: return null
                if (foot.path != list.path + "." + (count + 1) || footer.owner != owner || tracks.size != count ||
                    unique("collection_song_count_and_duration", TEXT, foot.path)?.text != footer.countAndDuration) return null
            }
            // 7.1 often clips the last artist. Retain its exact visible
            // subtree for comparison. Never turn this into a song action.
            val edge = tracks.getOrNull(count)?.let { row ->
                val title = nodes.singleOrNull { it.parent == row.path && it.id == ID + "title" }?.text ?: return null
                if (page.scroll == null || title.isBlank() || title.length >= 512 || row.parent != list.path ||
                    row.path != list.path + "." + (count + 1) ||
                    !ApplePlaylistCheck.track(row, UiRow(row.path, title, playable = true, browsable = false), nodes, true))
                    return null
                nodes.filter { it.path == row.path || it.path.startsWith(row.path + ".") }
            }.orEmpty()
            return ApplePlaylistControls(play, shuffle, owner, page.title, page.rows, edge)
        }
    }
}
