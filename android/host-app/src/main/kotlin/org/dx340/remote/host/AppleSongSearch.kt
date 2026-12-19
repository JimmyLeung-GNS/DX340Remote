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

    /** Apple sometimes carries the previous scroll offset into a new search.
     * Only return the verified beginning. Each backward scroll requires a new
     * stable list, with a hard stop on no progress or a repeated page. */
    class Settle {
        enum class Step { WAIT, BACKWARD, READY, STOP }
        private val visited = mutableSetOf<String>()
        private var previous: ParsedAppleUi? = null
        private var since = 0L

        fun reset() {
            previous = null
        }

        fun observe(view: ParsedAppleUi, now: Long): Step {
            if (previous?.sameControls(view) != true) {
                previous = view
                since = now
                return Step.WAIT
            }
            if (now - since < (if (view.rows.isEmpty()) 1050L else 660L)) return Step.WAIT
            if (view.previous == null) return Step.READY
            if (view.rows.isEmpty() || visited.size >= 2 || !visited.add(view.fingerprint)) return Step.STOP
            reset()
            return Step.BACKWARD
        }
    }
}
