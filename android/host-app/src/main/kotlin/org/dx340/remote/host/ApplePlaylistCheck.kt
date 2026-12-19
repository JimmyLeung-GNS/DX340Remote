package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiRow

/** After playback 7.1 can show the top or empty view of a downloaded
 * playlist. Neither view can supply a playback action for the full list. */
internal enum class ApplePlaylistCheck {
    INTACT, EMPTY, FIRST_PAGE, SEARCH_HEADER, OFFSET_HEADER;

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

        private fun completePaths(nodes: List<UiNode>, root: String): Boolean {
            val paths = nodes.mapTo(mutableSetOf()) { it.path }
            return nodes.none { it.path.startsWith("$root.") &&
                (it.parent != it.path.substringBeforeLast('.') || it.parent !in paths) }
        }

        // 7.1 can publish all the tracks and the exact footer before the
        // RecyclerView advertises its previous action on wake. This sample
        // must be discarded. Never manufacture an action from a missing flag.
        fun missingPrevious(issued: ParsedAppleUi, nodes: List<UiNode>): Boolean {
            val path = issued.previous ?: return false
            if (issued.playlistFooter == null || issued.scroll != null || !playlistSurface(nodes) ||
                AppleUiModel.libraryTab(nodes)?.selected != true) return false
            val list = nodes.singleOrNull { it.id == ID + "recycler_view" } ?: return false
            if (list.path != path || list.backward || list.forward || !list.enabled || list.clickable ||
                list.className != "androidx.recyclerview.widget.RecyclerView" ||
                nodes.any { it.id.startsWith(ID + "error_page_") || it.id == ID + "new_playlist_add_music_container" })
                return false
            val live = runCatching { AppleUiModel.parse(nodes, true, issued) }.getOrNull() ?: return false
            if (live.hiddenTitle || !live.playlist || live.downloadedRoot || live.previous != null || live.scroll != null ||
                live.back != issued.back || live.title != issued.title || live.rows != issued.rows ||
                live.identities != issued.identities || live.playlistFooter != issued.playlistFooter) return false
            val rows = nodes.filter { it.id == ID + "collection_list_item" }
            return rows.size == issued.rows.size && rows.withIndex().all { (i, item) ->
                track(item, issued.rows[i], nodes, clipped = false)
            }
        }

        // Classify only for a local test report. A rejection must never
        // supply a control or an ID. Keep private labels out of diagnostics.
        fun rejectedLayout(issued: ParsedAppleUi, nodes: List<UiNode>): String = when {
            !playlistSurface(nodes) -> "surface"
            AppleUiModel.libraryTab(nodes)?.selected != true -> "tab"
            AppleUiModel.back(nodes)?.path != issued.back -> "back"
            nodes.none { it.id == ID + "recycler_view" } -> "container"
            nodes.none { it.id == ID + "collection_header_title" } -> "header"
            nodes.none { it.id == ID + "collection_header_artist" } -> "owner"
            nodes.any { it.id.startsWith(ID + "error_page_") } -> "message"
            nodes.any { it.id == ID + "new_playlist_add_music_container" } -> "empty"
            else -> {
                val items = nodes.count { it.id == ID + "collection_list_item" }
                val labels = nodes.count { it.id == ID + "title" }
                val badges = nodes.count { it.id == ID + "track_action_button" }
                "rows-$items-$labels-$badges"
            }
        }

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

        // Only the trailing row may lack its artist. This is evidence for
        // a single scroll, never a source of playback actions.
        private fun track(edge: UiNode, row: UiRow, nodes: List<UiNode>, clipped: Boolean): Boolean {
            if (edge.path != row.path || edge.id != ID + "collection_list_item" ||
                !edge.clickable || !edge.enabled || edge.className != "android.view.ViewGroup" ||
                edge.text.isNotEmpty() || edge.description.isNotEmpty()) return false
            val children = nodes.filter { it.path.startsWith(edge.path + ".") }
            val required = if (clipped) 2 else 3
            if (children.size !in required..required + 1 || children.any {
                    it.parent != edge.path || !it.enabled || it.forward || it.backward
                }) return false
            fun child(index: Int, id: String, type: String, text: String = "", description: String = "",
                      clickable: Boolean = false) = children.any {
                it.path == "${edge.path}.$index" && it.id == ID + id && it.className == type &&
                    it.clickable == clickable && it.text == text && it.description == description
            }
            return child(0, "title", "android.widget.TextView", text = row.title) &&
                (clipped || child(1, "subtitle", "android.widget.TextView", text = row.subtitle)) &&
                child(2, "track_action_button", "android.widget.ImageView", description = "Downloaded Song") &&
                (children.size == required || child(3, "menu_action_button", "android.widget.ImageView",
                    description = "Song Menu Options", clickable = true))
        }

        // These two other 7.1 layouts expose either a passive Search bar or
        // both directions of scroll near the top. Neither is the issued
        // page. Require a known, complete short playlist and every visible
        // control including the clipped label and its own download badge.
        private fun shiftedTop(nodes: List<UiNode>, surface: UiNode, list: UiNode, first: ParsedAppleUi,
                               live: ParsedAppleUi, issued: ParsedAppleUi): ApplePlaylistCheck? {
            val n = live.rows.size
            if (first.rows.size != 5 || issued.rows.size != 7 || live.hiddenTitle || !live.playlist ||
                live.back != first.back || live.scroll != list.path || surface.backward ||
                live.rows != issued.rows.take(n) || live.identities != issued.identities.take(n) ||
                n !in 4..5 || live.identities.size != n) return null
            val controls = nodes.filter { it.parent == surface.path && it.path != list.path }
            val kind = when {
                list.backward && !surface.forward && controls.isEmpty() && n == 5 -> OFFSET_HEADER
                !list.backward && surface.forward && controls.size == 2 && n == 4 -> {
                    fun search(index: Int, id: String, type: String, label: String) = controls.any {
                        it.path == "${surface.path}.$index" && it.id == ID + id && it.className == type &&
                            it.text == label && it.description == label && it.clickable && it.enabled &&
                            !it.selected && !it.forward && !it.backward && nodes.none { c -> c.parent == it.path }
                    }
                    if (!search(0, "icon_search", "android.widget.ImageView", "") ||
                        !search(1, "dummyView", "android.widget.TextView", "Search")) return null
                    SEARCH_HEADER
                }
                else -> return null
            }
            val tracks = nodes.filter { it.parent == list.path && it.path != "${list.path}.0" }
            if (tracks.size != n + 1 || !tracks.withIndex().all { (i, item) ->
                    track(item, issued.rows[i], nodes, clipped = i == n)
                }) return null
            return kind
        }

        fun inspect(issued: ParsedAppleUi, artist: String, nodes: List<UiNode>, starred: Boolean,
                    first: ParsedAppleUi? = null, onLoading: (() -> Unit)? = null): ApplePlaylistCheck? {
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
            if (list.path != path || header.path != "$path.0" || !completePaths(nodes, surface.path) ||
                node("collection_header_title", "android.widget.TextView", header.path)?.text != issued.title ||
                node("collection_header_artist", "android.widget.TextView", header.path, true)?.text != artist) return null

            val live = runCatching { AppleUiModel.parse(nodes, true, issued) }.getOrNull() ?: return null
            val errorPage = nodes.any { it.id.startsWith(ID + "error_page_") }
            val addMusic = nodes.any { it.id == ID + "new_playlist_add_music_container" }
            if (!errorPage && !addMusic) {
                // On wake Android can expose just this header while the
                // list is redrawn. An empty shell can request one later
                // observation. It is never an EMPTY or an INTACT verdict.
                if (onLoading != null && first != null && live.playlist && live.rows.isEmpty() &&
                    !list.backward && !surface.forward && nodes.none {
                        it.id == ID + "collection_list_item" || it.id == ID + "track_action_button" ||
                            it.id == ID + "title" || it.id == ID + "subtitle" ||
                            it.id == ID + "playlist_footer_container" || it.id == ID + "collection_song_count_and_duration" ||
                            it.parent == surface.path && it.path != path
                    }) {
                    val below = nodes.filter { it.parent == path && it.path != header.path }
                    val shell = below.singleOrNull()
                    if (below.isEmpty() || shell != null && shell.path == "$path.1" &&
                        shell.className == "android.widget.LinearLayout" && shell.id.isEmpty() &&
                        shell.enabled && !shell.clickable && !shell.forward && !shell.backward &&
                        shell.text.isEmpty() && shell.description.isEmpty() && nodes.none { it.parent == shell.path })
                        onLoading()
                    return null
                }
                fun matches(page: ParsedAppleUi) = page.sameControls(live) && page.rows == live.rows &&
                    page.scroll == live.scroll && page.back == live.back && page.previous == live.previous
                if (matches(issued)) return INTACT
                if (first == null || !list.forward ||
                    nodes.any { it.id == ID + "playlist_footer_container" ||
                        it.id == ID + "collection_song_count_and_duration" }) return null
                if (list.backward || surface.forward) return shiftedTop(nodes, surface, list, first, live, issued)
                if (!matches(first) || nodes.any { it.parent == surface.path && it.path != list.path }) return null
                val known = first.rows.mapTo(mutableSetOf(header.path)) { it.path }
                val extra = nodes.filter { it.parent == path && it.path !in known }
                if (extra.isNotEmpty()) {
                    val edge = extra.singleOrNull() ?: return null
                    val expected = issued.rows.getOrNull(first.rows.size) ?: return null
                    if (!track(edge, expected, nodes, clipped = true)) return null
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
