package org.dx340.remote.host

import org.dx340.remote.sources.AppleUiModel
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/** An explicit filter inside Downloaded > Songs. Never the Search tab or an
 * arbitrary editable control. The text is private to this live page. */
internal object AppleSongSearch {
    const val PARENT = "ui:search-songs"
    private const val ID = "com.apple.android.music:id/"
    const val FIELD = ID + "search_src_text"
    const val HINT = "Search in Songs"
    const val FIELD_CLASS = "android.widget.AutoCompleteTextView"

    fun validRequest(parent: String?, page: Int, revision: String?, term: String?, available: Boolean) =
        available && parent == PARENT && page == 0 && !revision.isNullOrBlank() && term != null &&
            term.length <= 96 && term == term.trim() &&
            term.codePoints().noneMatch { value ->
                Character.isISOControl(value) || Character.getType(value) == Character.FORMAT.toInt() ||
                    value in 0xd800..0xdfff || value == 0x2028 || value == 0x2029
            }

    // Only an empty field or our exact previous term can be replaced.
    fun matches(expected: String?, text: CharSequence?, hint: Boolean): Boolean =
        if (expected == null) text.isNullOrEmpty() || hint && text.toString() == HINT
        else !hint && expected.isNotEmpty() && text?.toString() == expected

    fun view(nodes: List<UiNode>, parsed: ParsedAppleUi, filtered: Boolean): UiNode? {
        if (parsed.title != "Songs" || parsed.back == null || parsed.downloadedRoot || parsed.playlist ||
            parsed.hiddenTitle || parsed.layer != null || parsed.collectionSize != null ||
            ApplePageVisibility.surface(nodes.filter { it.parent == "0" }.map { it.id to it.className }) !=
                ApplePageVisibility.Surface.SECTION ||
            nodes.any { it.id == ID + "message" || it.id == ID + "player_controls" || it.id == ID + "queue_main_content" } ||
            AppleUiModel.back(nodes)?.path != parsed.back) return null
        fun one(id: String, type: String) = nodes.singleOrNull { it.id == ID + id }?.takeIf {
            it.enabled && it.className == type
        }
        val tab = one("top_level_library_page", "android.widget.FrameLayout") ?: return null
        val section = one("coordinator", "android.widget.ScrollView") ?: return null
        val title = one("toolbar_title", "android.widget.TextView") ?: return null
        val search = one("search_view", "androidx.appcompat.widget.LinearLayoutCompat") ?: return null
        val list = one("library_details_list", "androidx.recyclerview.widget.RecyclerView") ?: return null
        if (!tab.selected || tab.description != "Library" || section.parent != "0" ||
            listOf(title, search, list).any { it.parent != section.path } ||
            title.text != "Songs" || search.description != HINT || search.clickable) return null
        val clears = nodes.filter { it.id == ID + "search_close_btn" }
        if (filtered) {
            val clear = clears.singleOrNull() ?: return null
            if (!clear.enabled || !clear.clickable || clear.description != "Clear query" ||
                clear.className != "android.widget.ImageView" || !clear.path.startsWith(search.path + ".") ||
                nodes.any { it.id == ID + "header_layout_parent" }) return null
        } else if (clears.isNotEmpty()) return null
        if (parsed.rows.isEmpty() && (!filtered || list.forward || list.backward ||
                nodes.any { it.path.startsWith(list.path + ".") })) return null
        for (row in parsed.rows) {
            if (!row.playable || row.browsable || row.title.isBlank() ||
                nodes.none { it.path == row.path && it.parent == list.path && it.id == ID + "small_list_d_item" &&
                    it.enabled && it.clickable && it.className == "android.widget.FrameLayout" } ||
                nodes.none { it.path.startsWith(row.path + ".") && it.id == ID + "action_button" &&
                    it.description == "Downloaded Song" }) return null
        }
        return search
    }

    // A scroll offset can survive a change of term. A screen from the middle
    // of a list must never be presented as the beginning, even on a redraw
    // which temporarily omits the scroll-back action.
    fun atStart(nodes: List<UiNode>, page: ParsedAppleUi, filtered: Boolean): Boolean {
        if (page.previous != null || view(nodes, page, filtered) == null) return false
        if (page.rows.isEmpty()) return filtered
        val list = nodes.single { it.id == ID + "library_details_list" }
        fun header(index: Int, name: String) = nodes.singleOrNull { it.id == ID + name }?.let {
            it.parent == list.path && it.path == "${list.path}.$index" && it.enabled &&
                it.className == "android.widget.LinearLayout" && !it.clickable
        } == true
        return header(0, "library_details_header_parent") && (filtered || header(1, "header_layout_parent"))
    }

    // Only the exact two labels used to go from Songs to Downloaded and back.
    // In particular the ordinary Library tab also has a Songs shortcut.
    fun navigationLabel(nodes: List<UiNode>, page: ParsedAppleUi, back: Boolean): UiNode? {
        if (nodes.any { it.id == ID + "message" || it.id == ID + "player_controls" || it.id == ID + "queue_main_content" })
            return null
        val label = if (back) {
            if (page.title != "Songs" || page.downloadedRoot || page.back == null) return null
            nodes.singleOrNull { it.description == "Navigate up." && it.id.isEmpty() && it.text.isEmpty() &&
                it.parent == page.back && it.className == "android.view.View" }
        } else {
            if (!page.downloadedRoot || page.title != "Downloaded" || AppleUiModel.downloaded(nodes) != null ||
                nodes.none { it.id == "recently_added_header" && it.text == "Recently Downloaded" }) return null
            val entry = page.rows.singleOrNull { it.title == "Songs" && it.browsable && !it.playable } ?: return null
            nodes.singleOrNull { it.id == "library_categories-Songs" && it.text == "Songs" &&
                it.parent == entry.path && it.className == "android.widget.TextView" }
        } ?: return null
        if (!label.enabled || label.clickable) return null
        val control = nodes.singleOrNull { it.path == label.parent } ?: return null
        return label.takeIf { control.clickable && control.enabled && control.className == "android.view.View" &&
            control.id.isEmpty() && control.text.isEmpty() && control.description.isEmpty() }
    }

    enum class Stage { CURRENT, DOWNLOADS, SONGS, RESULTS, FINISHED }
    enum class Action { UP, SONGS, EDIT, PUBLISH }

    /** One submission can leave Songs once, enter Songs once, and edit once.
     * No other navigation or playback actions are possible on this path. */
    class Route(val clear: Boolean) {
        var stage = Stage.CURRENT
            private set

        fun advance(scrolled: Boolean = false): Action {
            val step = when (stage) {
                Stage.CURRENT -> if (scrolled) Action.UP else Action.EDIT
                Stage.DOWNLOADS -> Action.SONGS
                Stage.SONGS -> if (clear) Action.PUBLISH else Action.EDIT
                Stage.RESULTS -> Action.PUBLISH
                Stage.FINISHED -> error("STALE_LIBRARY")
            }
            stage = when (step) {
                Action.UP -> Stage.DOWNLOADS
                Action.SONGS -> Stage.SONGS
                Action.EDIT -> Stage.RESULTS
                Action.PUBLISH -> Stage.FINISHED
            }
            return step
        }
    }

    /** Two matching samples before accepting a destination. Never count an
     * interrupted or partially drawn screen toward the settling interval. */
    class Settle {
        private var previous: ParsedAppleUi? = null
        private var since = 0L

        fun reset() {
            previous = null
        }

        fun ready(page: ParsedAppleUi, now: Long, result: Boolean): Boolean {
            if (page.previous != null || previous?.sameControls(page) != true || now < since) {
                previous = page.takeIf { it.previous == null }
                since = now
                return false
            }
            val wait = when {
                !result -> 450L
                page.rows.isEmpty() -> 1050L
                else -> 660L
            }
            return now - since >= wait
        }
    }
}
