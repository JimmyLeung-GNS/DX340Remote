package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/** One extra snapshot before dispatch. The callback never contains an action.
 * A valid but different page must reach the normal stale-page check unchanged. */
internal object ApplePageRead {
    private const val ID = "com.apple.android.music:id/"

    // Downloaded Songs puts a non-interactive heading between groups of
    // tracks. It occupies one real list position (for example, "B" after
    // the last A row). Never bridge an absent child or invent a song index.
    private fun groupHeading(nodes: List<UiNode>, list: UiNode, index: Int): Boolean {
        if (nodes.any { it.id == ID + "search_close_btn" }) return false
        val path = "${list.path}.$index"
        val heading = nodes.singleOrNull { it.path == path } ?: return false
        if (heading.parent != list.path || heading.id != ID + "header_layout_parent" ||
            heading.className != "android.widget.LinearLayout" || !heading.enabled || heading.clickable ||
            heading.text.isNotEmpty() || heading.description.isNotEmpty()) return false
        val label = nodes.singleOrNull { it.path.startsWith("$path.") } ?: return false
        return label.parent == path && label.path == "$path.0" && label.id == ID + "header_main_title_textview" &&
            label.className == "android.widget.TextView" && label.enabled && !label.clickable &&
            label.text.isNotBlank() && label.description == "${label.text} Heading"
    }

    // On wake Android 13 can splice two sets of children into one Songs
    // list. For example rows 0..3, 6..10 with the title of row 0 again at 6.
    // Never deduplicate names or splice rows back together. Only request one
    // new full snapshot, which must still pass every original comparison.
    fun incompleteSongs(previous: ParsedAppleUi, nodes: List<UiNode>): String? {
        if (previous.title != "Songs" || previous.downloadedRoot || previous.playlist ||
            previous.hiddenTitle || previous.back == null || previous.layer != null ||
            previous.rows.isEmpty() || previous.rows.any { !it.playable || it.browsable } ||
            AppleUiModel.libraryTab(nodes)?.selected != true || AppleUiModel.back(nodes) == null ||
            nodes.any { it.id == ID + "message" || it.id == ID + "player_controls" ||
                it.id == ID + "queue_main_content" || it.id == ID + "collection_header_title" }) return null
        val section = nodes.singleOrNull { it.parent == "0" && it.id == ID + "coordinator" &&
            it.className == "android.widget.ScrollView" } ?: return null
        if (nodes.singleOrNull { it.id == ID + "toolbar_title" }?.let {
                it.parent == section.path && it.text == "Songs" } != true) return null
        val list = nodes.singleOrNull { it.parent == section.path && it.id == ID + "library_details_list" &&
            it.className == "androidx.recyclerview.widget.RecyclerView" } ?: return null
        val rows = nodes.filter { it.parent == list.path && it.id == ID + "small_list_d_item" }
        if (rows.size < 3) return null
        val indexes = rows.map { it.path.substringAfterLast('.').toIntOrNull() ?: return null }
        for ((a, b) in indexes.zipWithNext()) {
            if (b == a + 1 || b == a + 2 && groupHeading(nodes, list, a + 1)) continue
            return "songs-gap"
        }
        // Apple can clip a badge or artist at either boundary. A hole
        // inside a complete row is different. Keep both edges untouched.
        for (i in 1 until rows.lastIndex) {
            val prefix = rows[i].path + "."
            if (nodes.none { it.path.startsWith(prefix) && it.id == ID + "title" && it.text.isNotBlank() })
                return "songs-title"
            if (nodes.none { it.path.startsWith(prefix) && it.id == ID + "action_button" &&
                    it.description == "Downloaded Song" }) return "songs-badge"
        }
        return null
    }

    fun incomplete(previous: ParsedAppleUi, nodes: List<UiNode>): String? {
        if (!previous.hiddenTitle || previous.back == null || !previous.playlist ||
            previous.previous == null || previous.rows.isEmpty() || previous.rows.any { it.browsable } ||
            AppleUiModel.libraryTab(nodes)?.selected != true) return null
        val playlist = nodes.singleOrNull { it.id == ID + "playlist_fragment_container" &&
            it.className == "android.widget.ScrollView" } ?: return null
        val list = nodes.singleOrNull { it.id == ID + "recycler_view" && it.parent == playlist.path &&
            it.className == "androidx.recyclerview.widget.RecyclerView" } ?: return null
        // Only a partially exposed continuation of the scrolled playlist.
        // A different section, a panel or a dialog is not a redraw.
        if (nodes.any { it.id == ID + "message" || it.id == ID + "collection_header_title" ||
            it.id == ID + "toolbar_title" || it.id == ID + "main_title" ||
            it.id == ID + "player_controls" || it.id == ID + "queue_main_content" }) return null
        if (nodes.none { it.parent == list.path && it.id == ID + "collection_list_item" }) return null
        return when {
            AppleUiModel.back(nodes) == null -> "back"
            !list.backward -> "scroll"
            nodes.none { it.path.startsWith(list.path + ".") && it.id == ID + "track_action_button" &&
                it.description == "Downloaded Song" } -> "badge"
            else -> null
        }
    }

    // A playlist check includes the passive empty-state classifier. A
    // rejected or changed layout is final. Only a torn framework read can
    // be discarded once, before any action or decision to reopen the list.
    fun <T> playlist(current: () -> Boolean, discard: () -> Unit, read: () -> T?): T? =
        onceMore(ifCurrent = { issue ->
            if (issue != "UI_TREE_CHANGED" || !current()) false
            else {
                discard()
                true
            }
        }) {
            if (!current()) null else read()?.takeIf { current() }
        }

    fun <T> onceMore(ifCurrent: (String) -> Boolean, read: () -> T): T {
        val failure = try { return read() } catch (e: IllegalStateException) {
            if (e.message != "UI_TREE_CHANGED") throw e
            e
        } catch (e: IllegalArgumentException) {
            if (e.message != "UI_UNEXPECTED_SCREEN") throw e
            e
        }
        if (!ifCurrent(failure.message!!)) throw failure
        return read()
    }
}
