package org.dx340.remote.sources

/**
 * Apple Music 7.1 can keep Now Playing or the queue in front of its navigation
 * stack. Back may pop the underlying list *before* it closes the player. These
 * markers allow navigation only, never reading or selecting an obscured row.
 */
object ApplePlayerPanel {
    private const val ID = "com.apple.android.music:id/"
    private const val COMPOSE = "androidx.compose.ui.platform.ComposeView"
    private const val LIST = "androidx.recyclerview.widget.RecyclerView"
    private const val GROUP = "android.view.ViewGroup"
    private const val LABEL = "android.widget.TextView"
    private val sections = setOf("Playlists", "Artists", "Albums", "Songs")

    enum class Page { PLAYLIST, ALBUM, SECTION, DOWNLOADED, LIBRARY }
    enum class Panel { QUEUE, PLAYER, LYRICS, EMPTY_LYRICS }
    data class View(val window: Int, val track: String, val panel: Panel, val page: Page, val section: String?,
                    val scrolled: AppleRecentGrid.Covered? = null)

    fun inspect(window: Int, nodes: List<UiNode>, playing: AppleLyrics.Track): View? {
        if (nodes.size !in 1..400 || nodes.map { it.path }.distinct().size != nodes.size ||
            AppleUiModel.libraryTab(nodes) != null || nodes.any {
                it.id == ID + "mini_player_content" || it.id == ID + "message" || it.id.startsWith("android:id/") ||
                    it.className == "android.widget.EditText"
            }) return null
        fun child(parent: UiNode, name: String, type: String) = nodes.singleOrNull {
            it.parent == parent.path && it.id == ID + name
        }?.takeIf { it.enabled && it.className == type }
        val root = nodes.singleOrNull { it.path == "0" && it.parent == null && it.className == "android.widget.FrameLayout" }
            ?: return null
        val dialog = child(root, "dialogs_host", COMPOSE) ?: return null
        val empty = nodes.singleOrNull { it.path.startsWith(dialog.path + ".") } ?: return null
        if (empty.parent != dialog.path || empty.id.isNotEmpty() || empty.className != "android.view.View" ||
            empty.clickable || empty.text.isNotEmpty() || empty.description.isNotEmpty()) return null
        val gradient = child(root, "top_and_bottom_gradients", COMPOSE) ?: return null
        val panel = child(root, "player_coordinator", GROUP) ?: return null
        if (nodes.count { it.id == ID + "player_coordinator" } != 1 || panel.clickable) return null
        val current = child(panel, "current_player_item", "android.widget.LinearLayout")
        val queue = child(panel, "queue_main_content", LIST)
        fun queueHeader(list: UiNode): Boolean {
            // With the controls visible the heading is the first child of
            // the queue. Scrolling can move it to a pinned sibling.
            if (nodes.any { it.parent == panel.path && it.id == ID + "header_up_next_container" })
                return child(panel, "header_up_next_container", GROUP) != null
            val heading = child(list, "header_up_next_container", GROUP) ?: return false
            val history = child(panel, "header_history_container", GROUP) ?: return false
            val controls = child(panel, "player_controls", GROUP) ?: return false
            val toggle = child(controls, "player_queue", "android.widget.ImageView") ?: return false
            return heading.path == list.path + ".0" && toggle.selected && toggle.clickable &&
                toggle.description == "Player Queue" &&
                child(history, "header_main_title_textview", LABEL)?.text == "History" &&
                child(heading, "header_main_title_textview", LABEL)?.text == "Continue Playing"
        }
        // Apple Music 7.1.0 can leave View Full Lyrics selected over the
        // cover of an instrumental. There is no lyric list to read. Accept
        // only the observed full player controls for navigation, keeping
        // this distinct from a panel opening or closing between samples.
        fun emptyLyricsPlayer(): Boolean {
            if (nodes.any { it.id == ID + "current_player_item" || it.id == ID + "lyrics_main_content" })
                return false
            val controls = child(panel, "player_controls", GROUP) ?: return false
            val seek = child(controls, "seek_bar_controls", "android.widget.LinearLayout") ?: return false
            if (child(seek, "progress", "android.widget.SeekBar") == null) return false
            fun button(name: String) = child(controls, name, "android.widget.ImageView")?.takeIf { it.clickable }
            val lyrics = button("player_lyrics") ?: return false
            val queueButton = button("player_queue") ?: return false
            val playback = button("play_pause") ?: return false
            return lyrics.selected && lyrics.description == "View Full Lyrics" &&
                !queueButton.selected && queueButton.description == "Player Queue" &&
                (playback.description == "Play" || playback.description == "Pause")
        }
        val kind = when {
            queue != null && current != null &&
                child(current, "mini_player_title", LABEL)?.text == playing.title &&
                child(current, "mini_player_subtitle", LABEL)?.text == playing.artist &&
                child(current, "queue_thumbnail_container", "androidx.cardview.widget.CardView")?.description == "Album Artwork" &&
                queueHeader(queue) &&
                nodes.none { it.id == ID + "lyrics_main_content" } -> Panel.QUEUE
            nodes.any { it.id == ID + "queue_main_content" } -> return null
            else -> {
                val expanded = AppleLyrics.inspect(nodes, playing)?.takeIf { it.expanded } ?: return null
                when {
                    expanded.container != null -> Panel.LYRICS
                    current == null && !expanded.selected -> Panel.PLAYER
                    expanded.selected && emptyLyricsPlayer() -> Panel.EMPTY_LYRICS
                    else -> return null
                }
            }
        }
        fun view(page: Page, section: String? = null) = View(window, playing.key, kind, page, section)
        val content = nodes.filter { it.parent == root.path && it != dialog && it != gradient && it != panel }
        val up = nodes.singleOrNull { it.description == "Navigate up." && it.className == "android.view.View" }
        val buttons = nodes.filter { it.className == "android.widget.Button" &&
            (it.clickable || it.text.isNotEmpty() || it.description.isNotEmpty()) }
        val bar = child(root, "floating_app_bar_container", COMPOSE)
        if (bar != null) {
            if (buttons.isNotEmpty() || content.size != 2 || up == null || !up.path.startsWith(bar.path + ".")) return null
            val page = content.single { it != bar }
            if (page.className != "android.widget.ScrollView") return null
            if (page.id == ID + "playlist_fragment_container") {
                val tracks = child(page, "recycler_view", LIST) ?: return null
                if (nodes.none { it.parent == tracks.path && it.id == ID + "collection_list_item" &&
                        child(it, "track_action_button", "android.widget.ImageView")?.description == "Downloaded Song" }) return null
                return view(Page.PLAYLIST)
            }
            if (page.id != ID + "coordinator") return null
            val title = child(page, "toolbar_title", LABEL)?.text?.takeIf { it in sections } ?: return null
            if (child(page, "library_details_list", if (title == "Albums") "android.widget.GridView" else LIST) == null)
                return null
            return view(Page.SECTION, title)
        }
        val layer = content.singleOrNull()?.takeIf { it.id.isEmpty() && it.className == COMPOSE } ?: return null
        // The album is a Compose collection even when the header has
        // scrolled away. Require the observed download badge and menu on
        // the same song. Never derive an actionable ID from this layer.
        val album = nodes.singleOrNull { it.id == ID + "recycler_view" }
        if (album != null) {
            if (album.path != layer.path + ".0.0.0" || album.className != "android.view.View" ||
                album.count <= 0 || up == null || !up.path.startsWith(layer.path + ".") ||
                nodes.any { it.id == "recently_added_header" || it.id.startsWith("library_categories-") }) return null
            val tracks = nodes.filter { it.parent == album.path && it.className == "android.view.View" &&
                it.id == ID + "collection_list_item" && it.enabled && it.clickable }
            if (buttons.isEmpty() || buttons.any { b -> b.description != "Song Menu Options" || b.id.isNotEmpty() ||
                    b.text.isNotEmpty() || tracks.none { it.path == b.parent } }) return null
            if (tracks.none { row ->
                    child(row, "title", LABEL)?.text?.isNotBlank() == true && buttons.any { it.parent == row.path } &&
                        nodes.any { it.parent == row.path && it.id.isEmpty() && it.description == "Downloaded" &&
                            it.text.isBlank() && it.className == "android.view.View" && !it.clickable }
                }) return null
            return view(Page.ALBUM)
        }
        if (buttons.isNotEmpty()) return null
        if (up == null && nodes.none { it.id == "library_header" || it.id == ID + "library_details_list" }) {
            AppleRecentGrid.covered(nodes, layer)?.let {
                return view(Page.LIBRARY).copy(scrolled = it)
            }
        }
        val recent = nodes.singleOrNull { it.id == "recently_added_header" && it.className == LABEL &&
            it.path.startsWith(layer.path + ".") } ?: return null
        val list = recent.parent ?: return null
        val labels = nodes.filter { it.id.startsWith("library_categories-") }
        if (!labels.all { it.path.startsWith("$list.") && it.className == LABEL && it.id == "library_categories-" + it.text } ||
            !labels.map { it.text }.containsAll(sections)) return null
        fun heading(id: String, text: String) = nodes.count {
            it.parent == list && it.className == LABEL && it.id == id && it.text == text && !it.clickable
        } == 1
        return when {
            recent.text == "Recently Downloaded" && up != null && up.path.startsWith(layer.path + ".") &&
                heading("", "Downloaded") && AppleUiModel.downloaded(nodes) == null -> view(Page.DOWNLOADED)
            recent.text == "Recently Added" && up == null && heading("library_header", "Library") &&
                AppleUiModel.downloaded(nodes) != null -> view(Page.LIBRARY)
            else -> null
        }
    }

    /** One deliberate root request. A delayed redraw never causes a second Back. */
    class Navigation {
        private var last: View? = null
        private var seen: View? = null
        private var since = 0L
        val started get() = last != null
        fun sameWindow(window: Int) = last?.let { it.window == window } ?: true
        fun resetSample() { seen = null }
        fun ready(view: View, now: Long): Boolean {
            val previous = last
            if (previous != null && (previous.window != view.window || previous.track != view.track ||
                    previous.panel != view.panel || !follows(previous, view))) {
                resetSample()
                return false
            }
            if (seen != view || now < since) { seen = view; since = now; return false }
            return now - since >= 200
        }
        fun sent(view: View) {
            require(seen == view)
            last = view
            resetSample()
        }
        private fun follows(from: View, to: View): Boolean = when (from.page) {
            Page.PLAYLIST -> to.page == Page.SECTION && to.section == "Playlists"
            Page.ALBUM -> to.page == Page.SECTION && to.section == "Albums"
            Page.SECTION -> to.page == Page.DOWNLOADED || to.page == Page.LIBRARY
            Page.DOWNLOADED -> to.page == Page.LIBRARY
            Page.LIBRARY -> false
        }
    }
}
