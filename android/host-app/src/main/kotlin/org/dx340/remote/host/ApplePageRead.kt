package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/** One extra snapshot before dispatch. The callback never contains an action.
 * A valid but different page must reach the normal stale-page check unchanged. */
internal object ApplePageRead {
    private const val ID = "com.apple.android.music:id/"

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
