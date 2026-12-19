package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiRow

/** After playback 7.1 can show the top or empty view of a downloaded
 * playlist. Neither view can supply a playback action for the full list. */
internal enum class ApplePlaylistCheck {
    INTACT, EMPTY, FIRST_PAGE;

    // A normal redraw may have finished by the second observation. Otherwise
    // require two observations of the same condition before navigating.
    fun confirm(next: ApplePlaylistCheck) = next.takeIf { it == INTACT || it == this }

    companion object {
        const val PARENT = "ui:check-playlist"
        private const val ID = "com.apple.android.music:id/"
        private val blocked = setOf("message", "player_controls", "queue_main_content", "lyrics",
            "library_details_list", "toolbar_title", "main_title")

        private fun playlistSurface(nodes: List<UiNode>) =
            nodes.size in 1..400 && nodes.map { it.path }.distinct().size == nodes.size &&
                ApplePageVisibility.surface(nodes.filter { it.parent == "0" }.map { it.id to it.className }) ==
                    ApplePageVisibility.Surface.PLAYLIST &&
                nodes.none { it.id.removePrefix(ID) in blocked || it.id.startsWith("library_categories-") }

        // During a redraw the scrolled list can disappear before the top
        // header is attached. This can only permit another read.
        fun loading(issued: ParsedAppleUi, nodes: List<UiNode>): Boolean {
            if (!playlistSurface(nodes) || AppleUiModel.libraryTab(nodes)?.selected != true ||
                AppleUiModel.back(nodes)?.path != issued.back) return false
            val surface = nodes.single { it.id == ID + "playlist_fragment_container" && it.parent == "0" }
            val list = nodes.singleOrNull { it.id == ID + "recycler_view" } ?: return false
            return list.path == issued.previous && list.parent == surface.path &&
                list.className == "androidx.recyclerview.widget.RecyclerView" && list.enabled &&
                nodes.none { it.id == ID + "collection_header_title" || it.id == ID + "collection_header_artist" ||
                    it.id == ID + "collection_list_item" || it.id == ID + "track_action_button" }
        }

        // At the bottom of the first viewport Apple may clip only the
        // artist. The partial row is evidence for navigation, never a target.
        private fun clipped(edge: UiNode, row: UiRow, nodes: List<UiNode>): Boolean {
            if (edge.path != row.path || edge.id != ID + "collection_list_item" ||
                !edge.clickable || !edge.enabled || edge.className != "android.view.ViewGroup" ||
                edge.text.isNotEmpty() || edge.description.isNotEmpty()) return false
            val children = nodes.filter { it.path.startsWith(edge.path + ".") }
            if (children.size !in 2..3 || children.any { it.parent != edge.path || !it.enabled }) return false
            fun child(index: Int, id: String, type: String, text: String = "", description: String = "",
                      clickable: Boolean = false) = children.any {
                it.path == "${edge.path}.$index" && it.id == ID + id && it.className == type &&
                    it.clickable == clickable && it.text == text && it.description == description
            }
            return child(0, "title", "android.widget.TextView", text = row.title) &&
                child(2, "track_action_button", "android.widget.ImageView", description = "Downloaded Song") &&
                (children.size == 2 || child(3, "menu_action_button", "android.widget.ImageView",
                    description = "Song Menu Options", clickable = true))
        }

        fun inspect(issued: ParsedAppleUi, artist: String, nodes: List<UiNode>, starred: Boolean,
                    first: ParsedAppleUi? = null): ApplePlaylistCheck? {
            val path = issued.scroll ?: issued.previous?.takeIf { issued.playlistFooter?.owner == artist } ?: return null
            if (issued.back == null || !issued.playlist || issued.hiddenTitle ||
                !playlistSurface(nodes) || AppleUiModel.libraryTab(nodes)?.selected != true ||
                AppleUiModel.back(nodes)?.path != issued.back) return null
            fun node(id: String, type: String, parent: String? = null, clickable: Boolean = false): UiNode? =
                nodes.singleOrNull { it.id == ID + id }?.takeIf {
                    it.className == type && it.enabled && it.clickable == clickable &&
                        (parent == null || it.parent == parent)
                }
            val surface = node("playlist_fragment_container", "android.widget.ScrollView", "0") ?: return null
            val list = node("recycler_view", "androidx.recyclerview.widget.RecyclerView", surface.path) ?: return null
            val header = node("collection_page_header", "android.view.ViewGroup", path) ?: return null
            if (list.path != path || header.path != "$path.0" ||
                node("collection_header_title", "android.widget.TextView", header.path)?.text != issued.title ||
                node("collection_header_artist", "android.widget.TextView", header.path, true)?.text != artist) return null

            val live = runCatching { AppleUiModel.parse(nodes, true, issued) }.getOrNull() ?: return null
            val errorPage = nodes.any { it.id.startsWith(ID + "error_page_") }
            val addMusic = nodes.any { it.id == ID + "new_playlist_add_music_container" }
            if (!errorPage && !addMusic) {
                fun matches(page: ParsedAppleUi) = page.sameControls(live) && page.rows == live.rows &&
                    page.scroll == live.scroll && page.back == live.back && page.previous == live.previous
                if (matches(issued)) return INTACT
                if (first == null || !list.forward || list.backward || !matches(first) ||
                    nodes.any { it.id == ID + "playlist_footer_container" ||
                        it.id == ID + "collection_song_count_and_duration" }) return null
                val known = first.rows.mapTo(mutableSetOf(header.path)) { it.path }
                val extra = nodes.filter { it.parent == path && it.path !in known }
                if (extra.isNotEmpty()) {
                    val edge = extra.singleOrNull() ?: return null
                    val expected = issued.rows.getOrNull(first.rows.size) ?: return null
                    if (!clipped(edge, expected, nodes)) return null
                }
                return FIRST_PAGE
            }

            if (list.backward || live.rows.isNotEmpty() || !live.playlist || live.previous != null ||
                nodes.any { it.id == ID + "collection_list_item" || it.id == ID + "track_action_button" ||
                    it.id == ID + "playlist_footer_container" || it.id == ID + "collection_song_count_and_duration" } ||
                nodes.count { it.parent == path } != 2 || nodes.count { it.path.startsWith("$path.1.") } != 2) return null
            // The pinned list displays a passive explanation instead of the
            // Add Music control. Do not treat a general error as an empty list.
            if (errorPage) {
                if (!starred || addMusic || !list.forward || live.scroll != path ||
                    nodes.count { it.id.startsWith(ID + "error_page_") } != 2) return null
                val empty = nodes.singleOrNull { it.parent == path && it.path == "$path.1" } ?: return null
                if (empty.id.isNotEmpty() || empty.className != "android.widget.LinearLayout" ||
                    empty.clickable || !empty.enabled || empty.text.isNotEmpty() || empty.description.isNotEmpty() ||
                    empty.forward || empty.backward) return null
                fun label(index: Int, id: String, text: String) =
                    node(id, "android.widget.TextView", empty.path)?.let {
                        it.path == "${empty.path}.$index" && it.text == text && it.description.isEmpty()
                    } == true
                return EMPTY.takeIf { label(0, "error_page_title", "No Songs Added") &&
                    label(1, "error_page_description", "Songs you favourite will appear here.") }
            }
            val empty = node("new_playlist_add_music_container", "android.widget.LinearLayout", path, true) ?: return null
            if (starred || list.forward || live.scroll != null || empty.path != "$path.1" ||
                node("list_left_icon", "android.widget.ImageView", empty.path)?.description != "Add Songs" ||
                node("list_title", "android.widget.TextView", empty.path)?.text != "Add Music") return null
            return EMPTY
        }
    }
}
