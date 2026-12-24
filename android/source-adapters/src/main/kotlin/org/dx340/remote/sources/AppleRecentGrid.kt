package org.dx340.remote.sources

/** The main Library can be scrolled under an expanded player. Recognize its
 * toolbar and recent tiles separately from the surrounding screen. Only the
 * host's uncovered, selected Library tab can issue a scroll action. */
object AppleRecentGrid {
    private const val VIEW = "android.view.View"
    private const val TEXT = "android.widget.TextView"
    private const val RECENT = "recently_added_subtitle-"
    data class Tile(val artist: String, val title: String?)
    data class Grid(val path: String, val tiles: List<Tile>)

    data class Covered(val categories: List<String>, val tiles: List<Tile>, val cards: List<String> = emptyList())

    // At this scroll position Apple Music 7.1 frames three named cards
    // above the complete category list. Their Button nodes are inert. Match
    // this group exactly and retain only labels for a second stable sample.
    private fun cardLabels(content: List<UiNode>, list: String): List<String>? {
        val cards = content.filter { it.className == "android.widget.Button" }
        if (cards.isEmpty()) return emptyList()
        if (cards.size != 3) return null
        val byPath = content.associateBy { it.path }
        return (0..2).map { i ->
            val slot = "$list.$i"
            fun part(suffix: String, type: String = VIEW, clickable: Boolean = false): UiNode? {
                val path = slot + suffix
                return byPath[path]?.takeIf {
                    it.parent == path.substringBeforeLast('.') && it.id.isEmpty() && it.className == type &&
                        it.clickable == clickable && it.enabled && !it.selected && !it.forward && !it.backward &&
                        it.description.isEmpty() && (if (type == TEXT) it.text.isNotBlank() else it.text.isEmpty())
                }
            }
            if (content.count { it.path.startsWith("$slot.") } != 5 || part("") == null ||
                part(".0", clickable = true) == null || part(".0.0") == null || part(".0.0.0") == null ||
                part(".0.2", "android.widget.Button") == null) return null
            part(".0.1", TEXT)?.text ?: return null
        }
    }

    // The Queue and its seek bar have their own scroll actions. Only inspect
    // the Library layer here. No path from behind the panel leaves this check.
    internal fun covered(nodes: List<UiNode>, layer: UiNode): Covered? {
        val content = nodes.filter { it.path.startsWith(layer.path + ".") }
        val grid = inspect(content, layer) ?: return null
        val list = grid.path
        val cards = cardLabels(content, list) ?: return null
        if (content.any { (it.className != VIEW && it.className != TEXT && it.className != "android.widget.Button") ||
                it.selected ||
                it.description.isNotEmpty() && it.description != "New Playlist" && it.description != "More Options" ||
                it.id.isNotEmpty() && !it.id.startsWith(RECENT) && !it.id.startsWith("library_categories-") &&
                it.id != "recently_added_header" }) return null
        val labels = content.filter { it.id.startsWith("library_categories-") }
        val headings = content.filter { it.id == "recently_added_header" }
        // As the top rows leave the viewport, only a suffix of the observed
        // categories and the Recently Added heading remain, then just tiles.
        if (cards.isEmpty() && headings.isEmpty() && labels.isEmpty()) return Covered(emptyList(), grid.tiles)
        val heading = headings.singleOrNull() ?: return null
        if (heading.parent != list || heading.path != "$list.${cards.size + labels.size}" ||
            heading.className != TEXT || heading.text != "Recently Added" || heading.clickable || !heading.enabled)
            return null
        val order = listOf("Playlists", "Artists", "Albums", "Songs", "Downloaded", "TV & Movies")
        if (labels.size > order.size || (cards.isNotEmpty() && labels.size != order.size)) return null
        val visible = order.takeLast(labels.size)
        val byPath = content.associateBy { it.path }
        for ((index, name) in visible.withIndex()) {
            val parent = byPath["$list.${cards.size + index}"] ?: return null
            val label = byPath["${parent.path}.1"] ?: return null
            if (parent.parent != list || parent.className != VIEW || parent.id.isNotEmpty() ||
                !parent.clickable || !parent.enabled || label.parent != parent.path || label.className != TEXT ||
                label.id != "library_categories-$name" || label.text != name || label.clickable || !label.enabled)
                return null
        }
        return Covered(visible, grid.tiles, cards)
    }

    fun inspect(nodes: List<UiNode>, layer: UiNode): Grid? {
        if (!layer.enabled || layer.clickable) return null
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
        return Grid(list.path, tiles)
    }
}
