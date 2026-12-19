package org.dx340.remote.sources

import java.security.MessageDigest

data class UiNode(
    val path: String, val parent: String?, val id: String = "", val text: String = "", val description: String = "",
    val className: String = "", val clickable: Boolean = false, val selected: Boolean = false, val forward: Boolean = false,
    val backward: Boolean = false, val enabled: Boolean = true, val drawingOrder: Int = 0,
    val row: Int = -1, val column: Int = -1, val count: Int = -1
)
data class UiRow(val path: String, val title: String, val subtitle: String = "", val playable: Boolean, val browsable: Boolean,
                 val index: Int? = null)
data class ApplePlaylistFooter(val owner: String, val countAndDuration: String)
data class ParsedAppleUi(val title: String, val rows: List<UiRow>, val back: String?, val scroll: String?, val downloadedRoot: Boolean, val fingerprint: String,
                         val identities: List<String> = emptyList(), val previous: String? = null,
                         val collectionSize: Int? = null, val hiddenTitle: Boolean = false,
                         val layer: String? = null, val trackNumbers: List<String?> = emptyList(),
                         val playlist: Boolean = false,
                         val visibleAlbumFingerprint: String? = null,
                         val singleAlbumProof: String? = null,
                         val playlistFooter: ApplePlaylistFooter? = null) {
    /** An online album can append editorial content below the songs. A
     * seamless first scroll is safe only when the top of this exact numbered
     * album still exposes every original control, label and position. Never
     * use this allowance for playback, renewal or a hidden header. */
    fun canAdvanceGrowingAlbum(other: ParsedAppleUi): Boolean =
        visibleAlbumFingerprint != null && visibleAlbumFingerprint == other.visibleAlbumFingerprint &&
        collectionSize != null && other.collectionSize != null && other.collectionSize > collectionSize &&
        title == other.title && rows.size >= 2 && rows == other.rows && identities == other.identities &&
        rows.all { it.playable && !it.browsable } && identities.distinct().size == rows.size &&
        trackNumbers == other.trackNumbers && trackNumbers.size == rows.size &&
        trackNumbers.withIndex().all { (i, number) -> number == (i + 1).toString() } &&
        !hiddenTitle && !other.hiddenTitle && !playlist && !other.playlist &&
        layer != null && layer == other.layer && previous == null && other.previous == null &&
        scroll != null && scroll == other.scroll && back != null && back == other.back


    /** Only Apple's observed album layer swaps can translate a live path.
     * Track numbers are hidden behind the playing animation. Two visible but
     * different numbers, a different label or any other change fails closed. */
    fun sameControls(other: ParsedAppleUi): Boolean {
        if (fingerprint != other.fingerprint || title != other.title || playlist != other.playlist ||
            playlistFooter != other.playlistFooter || identities != other.identities ||
            trackNumbers.size != other.trackNumbers.size || hiddenTitle != other.hiddenTitle ||
            downloadedRoot != other.downloadedRoot || (layer == null) != (other.layer == null)) return false
        // A single has no adjacent track numbers to establish order. Bind the
        // visible album, artist, date, duration and sole downloaded control
        // before allowing the "1" to disappear behind the playing glyph.
        if (singleAlbumProof != null || other.singleAlbumProof != null)
            return singleAlbumProof == other.singleAlbumProof &&
                visibleAlbumFingerprint != null && visibleAlbumFingerprint == other.visibleAlbumFingerprint &&
                hasNumberedTracks() && other.hasNumberedTracks()
        if (layer != other.layer && (layer == "0.3" || other.layer == "0.3")) {
            // The layout with the mini-player before the album was observed
            // only with the full header. Bind the artist and numbered rows too.
            if (visibleAlbumFingerprint == null || visibleAlbumFingerprint != other.visibleAlbumFingerprint ||
                rows.size < 2 || identities.distinct().size != rows.size ||
                !hasNumberedTracks() || !other.hasNumberedTracks()) return false
        }
        val changed = trackNumbers.indices.filter { trackNumbers[it] != other.trackNumbers[it] }
        if (changed.isNotEmpty() && (layer == null || rows.size < 2 || identities.distinct().size != rows.size ||
            changed.count { trackNumbers[it] == null } > 1 || changed.count { other.trackNumbers[it] == null } > 1 ||
            changed.any { trackNumbers[it] != null && other.trackNumbers[it] != null })) return false
        return true
    }
    private fun hasNumberedTracks() = trackNumbers.size == rows.size &&
        trackNumbers.count { it == null } <= 1 &&
        trackNumbers.withIndex().all { (i, n) -> n == null || n == (i + 1).toString() }

    fun livePath(other: ParsedAppleUi, path: String): String {
        require(sameControls(other)) { "STALE_LIBRARY" }
        if (layer == other.layer) return path
        require(layer != null && other.layer != null && path.startsWith("$layer.")) { "STALE_LIBRARY" }
        return other.layer + path.removePrefix(layer)
    }
    /** The first playback glyph can insert a sibling in the Compose tree.
     * Never reuse paths. A moved list needs a new, stable snapshot and fresh
     * controls. Every track must still have the same full label and action. */
    fun canRenew(other: ParsedAppleUi): Boolean {
        if (singleAlbumProof != null || other.singleAlbumProof != null) return sameControls(other)
        if (layer != other.layer && (layer == "0.3" || other.layer == "0.3") && !sameControls(other)) return false
        if (downloadedRoot || other.downloadedRoot || title != other.title || playlist != other.playlist ||
            playlistFooter != other.playlistFooter ||
            rows.isEmpty() || rows.size != other.rows.size || identities.size != rows.size ||
            identities != other.identities || back == null || other.back == null ||
            (scroll == null) != (other.scroll == null) || (previous == null) != (other.previous == null) ||
            collectionSize != other.collectionSize || hiddenTitle != other.hiddenTitle) return false
        if (trackNumbers.size != other.trackNumbers.size || trackNumbers.indices.any {
            trackNumbers[it] != null && other.trackNumbers[it] != null && trackNumbers[it] != other.trackNumbers[it]
        }) return false
        if (rows == other.rows) return true
        if (collectionSize == null || rows.size < 2 || identities.distinct().size != identities.size) return false
        val parent = rows.first().path.substringBeforeLast('.')
        val freshParent = other.rows.first().path.substringBeforeLast('.')
        var shift: Int? = null
        for ((i, old) in rows.withIndex()) {
            val fresh = other.rows[i]
            if (old.copy(path = fresh.path) != fresh || old.path.substringBeforeLast('.') != parent ||
                fresh.path.substringBeforeLast('.') != freshParent) return false
            val oldIndex = old.path.substringAfterLast('.').toIntOrNull() ?: return false
            val newIndex = fresh.path.substringAfterLast('.').toIntOrNull() ?: return false
            val delta = newIndex - oldIndex
            if (delta !in -1..1 || shift != null && delta != shift) return false
            shift = delta
        }
        return true
    }
    fun samePage(other: ParsedAppleUi) = rows == other.rows && scroll == other.scroll &&
        previous == other.previous && canRenew(other)
}

/** Version-specific semantic model; never uses screen coordinates or private app data. */
object AppleUiModel {
    private const val PREFIX = "com.apple.android.music:id/"
    private const val COMPOSE = "androidx.compose.ui.platform.ComposeView"

    private fun albumLayer(nodes: List<UiNode>, list: String): String? {
        // Apple Music 7.1 can move the gradient behind or in front of the content.
        val layers = nodes.filter { it.path in setOf("0.1", "0.2") &&
            it.className == COMPOSE && !it.clickable }
        if (layers.count { it.id == PREFIX + "top_and_bottom_gradients" } == 1) {
            layers.singleOrNull { it.id.isEmpty() && list.startsWith(it.path + ".") }?.let { return it.path }
        }
        // On the DX340 the playing layout can also insert the mini-player
        // between the gradient and the album. Require the observed siblings,
        // including the selected Library tab outside the content layer.
        if (list != "0.3.0.0.0" || modernTab(nodes)?.path != "0.4.3") return null
        val roots = nodes.filter { it.parent == "0" }
        fun root(path: String, id: String, type: String) = roots.singleOrNull { it.path == path }?.let {
            it.id == id && it.className == type && !it.clickable && it.enabled
        } == true
        return if (roots.size == 5 && root("0.0", PREFIX + "dialogs_host", COMPOSE) &&
            root("0.1", PREFIX + "top_and_bottom_gradients", COMPOSE) &&
            root("0.2", PREFIX + "player_coordinator", "android.view.ViewGroup") &&
            root("0.3", "", COMPOSE) && root("0.4", "", "android.view.ViewGroup")) "0.3" else null
    }
    fun clickable(nodes: List<UiNode>, node: UiNode, within: String? = null): UiNode? {
        val byPath = nodes.associateBy { it.path }; var current: UiNode? = node
        repeat(20) {
            val n = current ?: return null
            if (within != null && !n.path.startsWith("$within.")) return null
            if (n.clickable && n.enabled) return n
            current = byPath[n.parent]
        }
        return null
    }
    private fun modernTab(nodes: List<UiNode>) = nodes.singleOrNull {
        it.id == PREFIX + "top_level_library_page" && it.description == "Library" && it.className == "android.widget.FrameLayout"
    }
    fun libraryTab(nodes: List<UiNode>) = modernTab(nodes)
        ?: nodes.firstOrNull { it.id == PREFIX + "action_library" && it.description == "Library" }
        ?: nodes.firstOrNull { it.id == PREFIX + "navigation_bar_item_large_label_view" && it.text == "Library" }
    fun libraryTabNeedsSettling(nodes: List<UiNode>): Boolean {
        val tab = libraryTab(nodes) ?: return false
        return tab.selected && clickable(nodes, tab) == null
    }
    fun back(nodes: List<UiNode>) = nodes.firstOrNull { it.className == "android.widget.ImageButton" && it.description == "Navigate up" && it.clickable && it.enabled }
        ?: modernTab(nodes)?.let {
            val label = nodes.singleOrNull { it.className == "android.view.View" && it.description == "Navigate up." && it.id.isEmpty() }
            nodes.singleOrNull { label != null && it.path == label.parent && it.className == "android.view.View" &&
                it.id.isEmpty() && it.clickable && it.enabled }
        }
    fun downloaded(nodes: List<UiNode>) = nodes.firstOrNull { it.id == "library_categories-Downloaded" }
    /** Observed source error dialog; inspect only, never click its message or confirmation. */
    fun postDispatchFailure(nodes: List<UiNode>): String? {
        require(nodes.size <= 400 && nodes.map { it.path }.distinct().size == nodes.size) { "UI_TREE_LIMIT" }
        val message = nodes.singleOrNull { it.id == PREFIX + "message" && it.className == "android.widget.TextView" && it.text.isNotBlank() } ?: return null
        val parent = message.parent ?: return null
        val title = nodes.singleOrNull { it.parent == parent && it.id == PREFIX + "title" && it.className == "android.widget.TextView" && it.text.isNotBlank() }
        val confirmation = nodes.singleOrNull { it.parent == parent && it.className == "android.widget.Button" && it.clickable && it.enabled }
        if (confirmation == null || libraryTab(nodes)?.selected == true) return null
        // 7.1 also presents a titleless availability notice. Match only the
        // observed single-action panel. Do not expose its text or accept it.
        if (nodes.size == 3 && title == null &&
            nodes.singleOrNull { it.path == parent }?.className == "android.widget.FrameLayout" &&
            message.text == "This item is not currently available in your country or region." &&
            confirmation.text == "OK") return "APPLE_REGION_NOTICE"
        return if (title != null) "UI_UNEXPECTED_SCREEN" else null
    }
    // Apple 7.1 keeps scrolling into online recommendations after the
    // downloaded tracks. The album duration is a direct, non-actionable
    // footer label. Neither a song title nor a suggestion can end the list.
    private val albumDuration = Regex("""([1-9][0-9]{0,4}) songs?, [0-9]{1,4} (?:seconds?|minutes?|hours?)(?:,? [0-9]{1,2} minutes?)?""")
    private data class Footer(val size: Int, val date: String, val duration: String)
    private fun albumFooter(nodes: List<UiNode>, list: UiNode, rows: List<UiRow>): Footer? {
        if (rows.isEmpty() || rows.any { !it.playable || it.browsable }) return null
        val children = nodes.filter { it.parent == list.path }
        val tracks = children.filter { it.id == PREFIX + "collection_list_item" }
        if (tracks.map { it.path } != rows.map { it.path }) return null
        val end = tracks.last().path.substringAfterLast('.').toIntOrNull() ?: return null
        fun label(node: UiNode) = node.id.isEmpty() && node.className == "android.widget.TextView" &&
            !node.clickable && node.enabled && node.description.isEmpty()
        val count = children.singleOrNull { label(it) && albumDuration.matches(it.text) } ?: return null
        val size = count.text.substringBefore(' ').toIntOrNull() ?: return null
        if (size < rows.size || count.path != "${list.path}.${end + 2}") return null
        val date = children.singleOrNull { it.path == "${list.path}.${end + 1}" && label(it) && it.text.isNotBlank() }
            ?: return null
        return Footer(size, date.text, count.text)
    }

    // On first wake, a short playlist can gain a small scroll range below
    // its last song. Only suppress it if we can account for every child,
    // including the header, the owner and the explicit track count.
    private fun completePlaylist(nodes: List<UiNode>, list: UiNode, rows: List<UiRow>, title: String): ApplePlaylistFooter? {
        if (rows.size !in 1..50 || rows.any { !it.playable || it.browsable || it.subtitle.isBlank() }) return null
        val children = nodes.filter { it.parent == list.path }
        if (children.size != rows.size + 2 || children.withIndex().any { (i, n) ->
                n.path != "${list.path}.$i" || !n.enabled }) return null
        val head = children.first()
        val foot = children.last()
        if (head.id != PREFIX + "collection_page_header" || head.className != "android.view.ViewGroup" ||
            head.clickable || foot.id != PREFIX + "playlist_footer_container" ||
            foot.className != "android.widget.LinearLayout" || foot.clickable) return null
        fun label(parent: UiNode, id: String) = nodes.singleOrNull { it.parent == parent.path && it.id == PREFIX + id }
            ?.takeIf { it.enabled && it.className == "android.widget.TextView" && it.text.isNotBlank() }
        if (label(head, "collection_header_title")?.takeUnless { it.clickable }?.text != title) return null
        val owner = label(head, "collection_header_artist") ?: return null
        val count = label(foot, "collection_song_count_and_duration") ?: return null
        if (count.clickable || count.description.isNotEmpty() || count.path != "${foot.path}.0" ||
            !albumDuration.matches(count.text) || count.text.substringBefore(' ').toIntOrNull() != rows.size) return null
        for ((i, row) in rows.withIndex()) {
            val child = children[i + 1]
            if (child.path != row.path || child.id != PREFIX + "collection_list_item" || !child.clickable ||
                child.className != "android.view.ViewGroup" || nodes.singleOrNull {
                    it.parent == child.path && it.id == PREFIX + "track_action_button"
                }?.description != "Downloaded Song") return null
        }
        return ApplePlaylistFooter(owner.text, count.text)
    }

    // Apple 7.1 leaves ACTION_SCROLL_BACKWARD on the first Albums grid for
    // a short time after scrolling up. It can disappear between publication
    // and a tap. Do not issue a Previous action above the first two headers.
    // Keep the full cell subtrees and grid positions in the fingerprint.
    private fun firstAlbumGrid(nodes: List<UiNode>, grid: UiNode, rows: List<UiRow>): Boolean {
        if (grid.id != PREFIX + "library_details_list" || grid.className != "android.widget.GridView" ||
            !grid.forward || rows.size != 4 || rows.any { !it.browsable || it.playable || it.subtitle.isBlank() } ||
            rows.map { it.index } != listOf(200, 201, 300, 301) ||
            rows.withIndex().any { (i, row) -> row.path != "${grid.path}.${i + 2}" }) return false
        fun header(index: Int, name: String) = nodes.singleOrNull { it.path == "${grid.path}.$index" }?.let {
            it.parent == grid.path && it.id == PREFIX + name && it.className == "android.widget.LinearLayout" &&
                it.row == index && it.column == 0 && !it.clickable
        } == true
        return header(0, "library_details_header_parent") && header(1, "header_layout_parent")
    }

    fun parse(nodes: List<UiNode>, offlineContext: Boolean, collection: ParsedAppleUi? = null): ParsedAppleUi {
        require(nodes.size <= 400) { "UI_TREE_LIMIT" }
        require(libraryTab(nodes)?.selected == true) { postDispatchFailure(nodes) ?: "UI_UNEXPECTED_SCREEN" }
        val marker = nodes.any { it.text == "Only showing music on this device." }
        val categories = nodes.filter { it.id in setOf("library_categories-Albums", "library_categories-Playlists", "library_categories-Songs", "library_categories-Artists") }
        val modern = modernTab(nodes) != null
        // 7.1 replaces the old offline banner. Require the two headings together,
        // under the same list as the categories. Never use the Library shortcut
        // or a track called "Downloaded" as proof of an offline context.
        val heading = nodes.singleOrNull { it.text == "Downloaded" && it.id.isEmpty() &&
            it.className == "android.widget.TextView" && !it.clickable }
        val modernRoot = modern && heading?.parent != null && downloaded(nodes) == null &&
            nodes.any { it.parent == heading.parent && it.id == "recently_added_header" && it.text == "Recently Downloaded" } &&
            categories.isNotEmpty() && categories.all { it.path.startsWith(heading.parent + ".") && it.id == "library_categories-" + it.text }
        val root = modernRoot || (marker && categories.isNotEmpty())
        require(modernRoot || marker || offlineContext) { "UI_DOWNLOADED_CONTEXT_REQUIRED" }
        val container = nodes.firstOrNull { it.id == PREFIX + "library_details_list" || it.id == PREFIX + "recycler_view" }
        val visibleTitle = nodes.firstOrNull { it.id == PREFIX + "collection_header_title" }?.text
            ?: nodes.firstOrNull { it.id == PREFIX + "toolbar_title" }?.text
            ?: nodes.firstOrNull { it.id == PREFIX + "main_title" }?.text
            ?: if (root) "Downloaded" else ""
        // 7.1 removes the entire album header on scroll. Only a validated
        // continuation of the same Downloaded collection can supply its title.
        val collectionSize = container?.takeIf { modern && it.id == PREFIX + "recycler_view" &&
            it.className == "android.view.View" && it.count > 0 }?.count
        // On 7.1 the legacy playlist RecyclerView has no collection count.
        // Require the exact playlist container and verified continuation in the
        // same window. A bare list cannot establish its own Downloaded context.
        val playlist = modern && container?.id == PREFIX + "recycler_view" &&
            container.className == "androidx.recyclerview.widget.RecyclerView" &&
            nodes.singleOrNull { it.path == container.parent }?.let {
                it.id == PREFIX + "playlist_fragment_container" && it.className == "android.widget.ScrollView"
            } == true
        val header = if (visibleTitle.isNotBlank()) visibleTitle else {
            require(offlineContext && collection != null && !collection.downloadedRoot && !root &&
                (collectionSize != null && collectionSize == collection.collectionSize ||
                    playlist && collection.playlist && collection.rows.isNotEmpty() &&
                        collection.rows.none { it.browsable } && nodes.any { it.id == PREFIX + "track_action_button" &&
                            it.description == "Downloaded Song" && it.path.startsWith(container!!.path + ".") }) &&
                container?.backward == true && back(nodes) != null && collection.back != null &&
                nodes.any { it.parent == container.path && it.id == PREFIX + "collection_list_item" }) { "UI_UNEXPECTED_SCREEN" }
            collection.title
        }
        val identities = mutableListOf<String>()
        val rows = if (root) categories.mapNotNull { node -> clickable(nodes, node)?.let { UiRow(it.path, node.text, if (!modern && node.text == "Artists") "Not yet verified in assisted mode" else "", playable = false, browsable = modern || node.text != "Artists") } }
        else {
            require(container != null && header.isNotBlank()) { "UI_UNEXPECTED_SCREEN" }
            val candidates = nodes.filter {
                if (!it.path.startsWith(container.path + ".")) false
                else if (it.id == PREFIX + "title") true
                else if (modern && header == "Artists" && container.id == PREFIX + "library_details_list")
                    it.id.isEmpty() && it.className == "android.widget.TextView" && it.text.isNotBlank() &&
                        nodes.any { row -> row.path == it.parent && row.parent == container.path &&
                            row.className == "android.widget.LinearLayout" && row.clickable && row.enabled }
                else header == "Playlists" && container.id == PREFIX + "library_details_list" &&
                    it.id.isEmpty() && it.className == "android.widget.TextView" && it.text.isNotBlank() && it.text == it.description &&
                    nodes.any { row -> row.path == it.parent && row.parent == container.path && row.className == "android.view.ViewGroup" && row.clickable && row.enabled }
            }
            // Apple 7.1 can expose both title labels but clip both artists at
            // the bottom of the two-column grid. They are fully identified
            // on the next scroll. Defer those cells only, never merge names.
            val grid = modern && container.id == PREFIX + "library_details_list" &&
                container.className == "android.widget.GridView"
            val trailingRow = if (grid && header == "Albums" && container.forward) {
                val titled = candidates.mapTo(mutableSetOf()) { it.parent }
                nodes.filter { it.parent == container.path && it.path in titled && it.clickable && it.enabled &&
                    it.className == "android.widget.FrameLayout" && it.column in 0..1 && it.row in 2..100000 }
                    .maxOfOrNull { it.row }
            } else null
            candidates.mapNotNull { title ->
                val row = clickable(nodes, title, container.path) ?: return@mapNotNull null
                val descendants = nodes.filter { it.path == row.path || it.path.startsWith(row.path + ".") }
                // The observed Songs layout uses action_button; album/playlist tracks use track_action_button.
                // A download badge must belong to this row, never just the surrounding Downloaded screen.
                val downloadedSong = descendants.any {
                    it.id in setOf(PREFIX + "track_action_button", PREFIX + "action_button") && it.description == "Downloaded Song"
                }
                // In 7.1 the album badge is an unlabelled View beside the title,
                // in the same clickable track. Menu buttons and headers do not count.
                val albumBadge = modern && row.id == PREFIX + "collection_list_item" &&
                    title.parent == row.path && descendants.any {
                        it.parent == row.path && it.className == "android.view.View" && it.id.isEmpty() &&
                            !it.clickable && it.description == "Downloaded" && it.text.isBlank()
                    }
                val song = downloadedSong || descendants.any { it.id == PREFIX + "collection_list_item" } || row.id == PREFIX + "collection_list_item" || header == "Songs"
                val albumGrid = grid && row.parent == container.path &&
                    descendants.any { it.parent == row.path && it.id == PREFIX + "grid_a_c_subtitle" }
                if (!song && !albumGrid && header !in setOf("Albums", "Artists", "Playlists")) return@mapNotNull null
                val subtitle = descendants.firstOrNull {
                    it.id == PREFIX + "subtitle" || it.id == PREFIX + "grid_a_c_subtitle" ||
                        (modern && header == "Songs" && it.id.isEmpty() && it.parent == row.path &&
                            it.className == "android.widget.TextView" && it.text.isNotBlank())
                }?.text ?: ""
                // The artist can be clipped on the trailing edge of a Songs page.
                // Its full row appears at the start of the following screen.
                val hasArtists = header == "Songs" && row.id == PREFIX + "small_list_d_item" ||
                    row.id == PREFIX + "collection_list_item" && nodes.any {
                        it.path.startsWith(container.path + ".") && it.id == PREFIX + "subtitle" && it.text.isNotBlank()
                    }
                // Apple clips the download badge and artist independently at the
                // list edges. Never infer either. Wait for the complete row from
                // the adjacent viewport before exposing an action for this track.
                val edge = container.forward && title == candidates.last() ||
                    container.backward && title == candidates.first()
                if (modern && song && edge && (!downloadedSong && !albumBadge &&
                    descendants.none { it.description == "Downloaded" } ||
                    hasArtists && subtitle.isBlank())) return@mapNotNull null
                if (!song && row.row == trailingRow && row.column in 0..1 && row.parent == container.path &&
                    row.className == "android.widget.FrameLayout" && title.parent == row.path &&
                    subtitle.isBlank()) return@mapNotNull null
                val gridPosition = if (albumGrid && row.row in 0..100000 && row.column in 0..99) row.row * 100 + row.column else null
                identities += listOf(row.id, title.text, subtitle, row.className).joinToString("\u0000")
                UiRow(row.path, title.text.take(128), subtitle.take(64), playable = song && (downloadedSong || albumBadge),
                    browsable = !song, index = gridPosition)
            }.distinctBy { it.path }
        }
        val layer = if (collectionSize != null && rows.isNotEmpty()) albumLayer(nodes, container!!.path) else null
        val footer = if (layer != null) albumFooter(nodes, container!!, rows) else null
        val complete = if (playlist && visibleTitle.isNotBlank()) completePlaylist(nodes, container!!, rows, header) else null
        val scroll = (container ?: nodes.firstOrNull { it.forward && categories.any { c -> c.path.startsWith(it.path + ".") } })
            ?.takeIf { it.forward && footer == null && complete == null }?.path
        val previous = container?.takeIf { it.backward && !root &&
            !(modern && header == "Albums" && firstAlbumGrid(nodes, it, rows)) }?.path
        val back = if (root) null else back(nodes)?.path
        fun relative(path: String?) = if (layer != null && path?.startsWith("$layer.") == true)
            "content" + path.removePrefix(layer) else path
        val trackNumbers = mutableListOf<String?>()
        val signature = header + "\u0000" + rows.joinToString("\u0000") { row ->
            // Display truncation must not make two different tracks share an action revision.
            val number = if (layer != null && row.playable &&
                nodes.any { it.path == row.path && it.id == PREFIX + "collection_list_item" }) nodes.singleOrNull {
                it.path == row.path + ".0.0" && it.className == "android.widget.TextView" &&
                    it.text.toIntOrNull() in 1..10000 && it.id.isEmpty() && it.description.isEmpty() && !it.clickable
            } else null
            trackNumbers.add(number?.text)
            val identity = nodes.filter { it !== number && (it.path == row.path || it.path.startsWith(row.path + ".")) }
                .joinToString("\u0000") { "${relative(it.path)}\u0000${it.id}\u0000${it.text}\u0000${it.description}\u0000${it.className}\u0000${it.clickable}\u0000${it.enabled}" }
            "${relative(row.path)}:${row.title}:${row.subtitle}:${row.playable}:${row.browsable}\u0000$identity"
        // A collapsing toolbar can move its Back button among root siblings while
        // the entire collection and every actionable row remain unchanged. Bind
        // navigation availability here; perform() still checks the issued action's
        // exact live path and signature before dispatch. Row paths/identity remain
        // in the fingerprint, so moving/replacing a song still expires its ID.
        } + ":back=${back != null}:${relative(scroll)}:${relative(previous)}:"
        fun digest(value: String) = MessageDigest.getInstance("SHA-256").digest(value.toByteArray())
            .joinToString("") { "%02x".format(it.toInt() and 255) }
        val positions = rows.map { it.index }
        val hash = digest("$signature$collectionSize:$positions" +
            (complete?.let { "\u0000${it.owner}\u0000${it.countAndDuration}" } ?: ""))
        val visible = if (layer != null && previous == null && visibleTitle.isNotBlank() && !playlist) {
            val artist = nodes.singleOrNull { it.id == PREFIX + "artist_name" &&
                it.path.startsWith(container!!.path + ".") && it.text.isNotBlank() }
            artist?.let { digest("$signature$positions:" + it.text) }
        } else null
        val single = if (visible != null && footer?.size == 1 && footer.duration.startsWith("1 song, ") &&
            layer in setOf("0.1", "0.2") && back != null && rows.singleOrNull()?.path == "$layer.0.0.0.2" &&
            identities.size == 1 && (trackNumbers.single() == null || trackNumbers.single() == "1")) {
            digest("$visible\u0000${footer.date}\u0000${footer.duration}")
        } else null
        return ParsedAppleUi(header, rows, back, scroll, root, hash, identities, previous,
            collectionSize, visibleTitle.isBlank(), layer, trackNumbers, playlist, visible, single, complete)
    }
}
