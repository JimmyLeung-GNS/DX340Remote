package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.UiNode

/** An explicit Library request can start below the Downloaded shortcut.
 * Only identify the scroll container. Never tap a recent album or its toolbar. */
internal class AppleLibraryTop {
    data class Tile(val artist: String, val title: String?)
    data class View(val window: Int, val path: String, val tiles: List<Tile>)

    companion object {
        private const val PREFIX = "com.apple.android.music:id/"
        private const val VIEW = "android.view.View"
        private const val TEXT = "android.widget.TextView"
        private const val RECENT = "recently_added_subtitle-"

        fun inspect(window: Int, nodes: List<UiNode>): View? {
            if (nodes.size !in 1..400 || nodes.map { it.path }.distinct().size != nodes.size) return null
            val tab = AppleUiModel.libraryTab(nodes) ?: return null
            if (tab.id != PREFIX + "top_level_library_page" || !tab.selected || tab.clickable || !tab.enabled ||
                nodes.any { it.description == "Navigate up." || it.id == PREFIX + "recycler_view" ||
                    it.id == PREFIX + "library_details_list" || it.id == PREFIX + "player_controls" ||
                    it.id == PREFIX + "queue_main_content" || it.id == "library_categories-Downloaded" }) return null
            val shape = nodes.filter { it.parent == "0" }.map { it.id to it.className }
            if (ApplePageVisibility.surface(shape) != ApplePageVisibility.Surface.COMPOSE_PAGE) return null
            val layer = nodes.singleOrNull { it.parent == "0" && it.id.isEmpty() &&
                it.className == "androidx.compose.ui.platform.ComposeView" } ?: return null
            val byPath = nodes.associateBy { it.path }
            fun plain(n: UiNode?, button: Boolean = false) = n != null && n.id.isEmpty() &&
                n.className == VIEW && n.text.isEmpty() && n.description.isEmpty() && n.enabled && n.clickable == button
            val list = nodes.singleOrNull { it.backward } ?: return null
            val page = byPath[list.parent] ?: return null
            if (!plain(list) || !plain(page) || page.parent != layer.path) return null
            // Both observed toolbar labels must have distinct button parents.
            // They identify the main Library, never a playlist creation action.
            val buttons = listOf("New Playlist", "More Options").map { name ->
                val label = nodes.singleOrNull { it.description == name && it.className == VIEW &&
                    it.id.isEmpty() && !it.clickable && it.enabled } ?: return null
                byPath[label.parent]?.takeIf { plain(it, true) } ?: return null
            }
            val toolbar = byPath[buttons.first().parent] ?: return null
            if (buttons[0] == buttons[1] || buttons.last().parent != toolbar.path ||
                !plain(toolbar) || toolbar.parent != page.path || toolbar.path == list.path) return null
            val labels = nodes.filter { it.id.startsWith(RECENT) }
            if (labels.size < 2 || labels.map { it.parent }.distinct().size != labels.size) return null
            val children = nodes.groupBy { it.parent }
            val tiles = labels.map { label ->
                val tile = byPath[label.parent] ?: return null
                if (!plain(tile, true) || tile.parent != list.path || label.className != TEXT || label.clickable ||
                    !label.enabled || label.text.isBlank() || label.id != RECENT + label.text) return null
                // Several consecutive rows can have the very same artist.
                // The first title can be clipped above the visible viewport.
                val titles = children[tile.path].orEmpty().filter { it != label && it.className == TEXT }
                if (titles.size > 1 || titles.any { it.id.isNotEmpty() || it.clickable || !it.enabled ||
                        it.text.isBlank() }) return null
                Tile(label.text, titles.singleOrNull()?.text)
            }
            return View(window, list.path, tiles)
        }
    }

    // Only the current request holds these samples. They are never exported.
    private var sample: View? = null
    private var since = 0L
    private val sent = mutableSetOf<List<Tile>>()
    private var window: Int? = null
    private var jumped = false
    val started get() = window != null
    // Absolute ceiling from the original start. Only distinct, verified
    // scroll targets earn additional time, never a repeated wait or redraw.
    fun sectionLimitMs(extended: Boolean): Long = if (extended)
        minOf(14_000L, 9000L + 1000L * (sent.size - 1).coerceAtLeast(0)) else 9000L
    fun sameWindow(id: Int) = !started || window == id
    fun resetSample() { sample = null }

    fun ready(view: View, now: Long): Boolean {
        if (!sameWindow(view.window) || jumped || sent.size >= 8 || view.tiles in sent) {
            resetSample()
            return false
        }
        if (sample != view || now < since) {
            sample = view
            since = now
            return false
        }
        return now - since >= 180
    }

    fun sent(view: View, toPosition: Boolean) {
        check(sample == view && sameWindow(view.window) && sent.add(view.tiles))
        window = view.window
        jumped = toPosition
        resetSample()
    }
}
