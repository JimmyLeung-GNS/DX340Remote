package org.dx340.remote.host

import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode

/**
 * Re-enter the first viewport through Downloaded after window replacement
 * or a long scroll. Retain no old action IDs in this proof.
 */
internal class AppleSectionReturn private constructor(
    val section: String,
    private val first: ParsedAppleUi,
    private val positions: List<Int>,
    val child: Child? = null
) {
    companion object {
        const val FIRST_SONGS = "ui:first-songs"
        const val FIRST_PLAYLIST = "ui:first-playlist"
        private const val ID = "com.apple.android.music:id/"
        private const val STARRED = "Favourite Songs\u00a0\u00a0"
        private val sections = setOf("Playlists", "Artists", "Albums", "Songs")
        private fun order(view: ParsedAppleUi, positions: Map<String, Int>): List<Int>? {
            val order = view.rows.map { it.index ?: positions[it.path] ?: return null }
            return order.takeIf { it.firstOrNull()?.let { n -> n >= 0 } == true &&
                it.zipWithNext().all { (a, b) -> a < b } }
        }

        fun capture(section: String?, view: ParsedAppleUi, positions: Map<String, Int>): AppleSectionReturn? {
            if (section == null || section !in sections || view.title != section || view.downloadedRoot ||
                view.hiddenTitle || view.playlist || view.previous != null || view.scroll == null ||
                view.back == null || view.layer != null || view.rows.size !in 2..50 ||
                view.identities.size != view.rows.size || view.identities.distinct().size != view.rows.size ||
                view.rows.any { it.title.isBlank() || it.playable != (section == "Songs") ||
                    it.browsable == it.playable }) return null
            return AppleSectionReturn(section, view, order(view, positions) ?: return null)
        }
    }

    class Child internal constructor(val index: Int, private val tracks: ParsedAppleUi, private val artist: String,
                                     private val sequence: List<Int>, private val starred: Boolean = false,
                                     val disc: AppleDiscHeader? = null) {
        fun accepts(issued: ParsedAppleUi) = issued.title == tracks.title &&
            issued.playlist == tracks.playlist && issued.collectionSize == tracks.collectionSize &&
            issued.rows.all { it.playable && !it.browsable }

        fun canCheck(view: ParsedAppleUi): Boolean = tracks.playlist && !tracks.hiddenTitle &&
            tracks.scroll != null && view.scroll == tracks.scroll && view.previous == null &&
            tracks.back != null && view.back == tracks.back && sequence == (1..view.rows.size).toList() &&
            tracks.rows == view.rows && tracks.sameControls(view)

        // One scroll can expose the entire short playlist, including the
        // original rows, owner and exact count. A hidden or partial header,
        // a missing position or an overlapping later page is insufficient.
        fun complete(view: ParsedAppleUi, positions: Map<String, Int>): Boolean =
            canCheck(tracks) && accepts(view) && view.playlistFooter?.owner == artist &&
                !view.hiddenTitle && !view.downloadedRoot && view.layer == null &&
                view.scroll == null && view.previous == tracks.scroll && view.back == tracks.back &&
                view.rows.size in (tracks.rows.size + 1)..50 &&
                view.rows.take(tracks.rows.size) == tracks.rows &&
                view.identities.size == view.rows.size && view.identities.distinct().size == view.rows.size &&
                view.identities.take(tracks.rows.size) == tracks.identities &&
                order(view, positions) == (1..view.rows.size).toList()

        fun inspectPlaylist(issued: ParsedAppleUi, nodes: List<UiNode>,
                            positions: Map<String, Int> = emptyMap(), onLoading: (() -> Unit)? = null): ApplePlaylistCheck? {
            val first = when {
                canCheck(issued) -> null
                complete(issued, positions) -> tracks
                else -> return null
            }
            return ApplePlaylistCheck.inspect(issued, artist, nodes, starred && index == 0 && issued.title == STARRED, first, onLoading)
        }

        // Require fresh positions from the one scroll and the complete
        // original list, including its final row and duration footer.
        fun restored(issued: ParsedAppleUi, view: ParsedAppleUi, positions: Map<String, Int>) =
            complete(view, positions) && view.samePage(issued) && view.sameControls(issued) &&
                view.back == issued.back

        // A page loaded ahead is recognizable only by the single shared
        // boundary row. Never use a hidden title alone to identify a list.
        fun canReturnFrom(view: ParsedAppleUi): Boolean =
            canCheck(tracks) && tracks.rows.size in 2..50 && tracks.identities.size == tracks.rows.size &&
                tracks.identities.distinct().size == tracks.rows.size &&
                accepts(view) && !view.downloadedRoot && view.hiddenTitle &&
                view.layer == null && view.back == tracks.back && view.previous == tracks.scroll &&
                view.scroll == tracks.scroll && view.rows.size in 2..50 &&
                view.identities.size == view.rows.size && view.identities.distinct().size == view.rows.size &&
                view.identities.first() == tracks.identities.last() &&
                view.identities.drop(1).none { it in tracks.identities }

        // Only the original playlist and a verified continuation can request
        // its header again. A clipped title cannot identify the playlist.
        fun distant(view: ParsedAppleUi) =
            canCheck(tracks) && accepts(view) && !view.downloadedRoot && view.hiddenTitle &&
                view.layer == null && view.back == tracks.back && view.previous == tracks.scroll &&
                (view.scroll == null || view.scroll == tracks.scroll) &&
                view.rows.size in 2..50 && view.identities.size == view.rows.size &&
                view.identities.distinct().size == view.rows.size

        fun inspectFirst(nodes: List<UiNode>) = inspectPlaylist(tracks, nodes)

        fun matches(other: Child?) = other != null && index == other.index && artist == other.artist && starred == other.starred &&
            sequence == other.sequence && tracks.rows == other.tracks.rows && tracks.sameControls(other.tracks) &&
            tracks.back == other.tracks.back && tracks.scroll == other.tracks.scroll &&
            tracks.trackNumbers == other.tracks.trackNumbers && tracks.visibleAlbumFingerprint == other.tracks.visibleAlbumFingerprint
    }

    // Only a direct first-page child of the verified Downloaded section.
    // Keep the full source header and all displayed rows, never a control ID.
    fun openChild(index: Int, tracks: ParsedAppleUi, livePositions: Map<String, Int>, nodes: List<UiNode>): AppleSectionReturn? {
        val row = first.rows.getOrNull(index) ?: return null
        // Only this pinned first folder adds two non-breaking spaces for
        // Apple's star. Keep the original header and every other label exact.
        val starred = section == "Playlists" && index == 0 && positions.first() == 0 &&
            row.title == "Favourite Songs" && tracks.title == STARRED
        if (child != null || section !in setOf("Playlists", "Albums") || !row.browsable ||
            (!starred && tracks.title != row.title) || tracks.hiddenTitle || tracks.downloadedRoot || tracks.back == null ||
            tracks.previous != null || tracks.scroll == null || tracks.rows.size !in 2..50 ||
            tracks.rows.any { !it.playable || it.browsable } || tracks.identities.size != tracks.rows.size ||
            tracks.identities.distinct().size != tracks.rows.size || tracks.playlist != (section == "Playlists")) return null
        val header = nodes.singleOrNull { it.id == ID + "collection_header_title" &&
            it.text == tracks.title && !it.clickable && it.className == "android.widget.TextView" && it.enabled }
            ?: return null
        val artistId = if (tracks.playlist) "collection_header_artist" else "artist_name"
        val artist = nodes.singleOrNull { it.id == ID + artistId && it.parent == header.parent &&
            it.className == "android.widget.TextView" && it.enabled && it.text.isNotBlank() }?.text ?: return null
        if (header.parent?.startsWith(tracks.scroll + ".") != true) return null
        val sequence = if (tracks.playlist) {
            order(tracks, livePositions)?.takeIf { it == (1..tracks.rows.size).toList() } ?: return null
        } else {
            if (tracks.layer == null || tracks.visibleAlbumFingerprint == null || artist != row.subtitle ||
                tracks.trackNumbers != (1..tracks.rows.size).map(Int::toString)) return null
            (1..tracks.rows.size).toList()
        }
        val disc = if (tracks.playlist) null else AppleDiscHeader.capture(tracks, artist, nodes)
        return AppleSectionReturn(section, first, positions, Child(index, tracks, artist, sequence, starred, disc))
    }

    fun acceptsOrigin(kind: String?, page: Int, issued: ParsedAppleUi, live: ParsedAppleUi): Boolean =
        kind == "previous" && page == 1 &&
            issued.previous != null && issued.previous == live.previous && issued.back != null &&
            !issued.downloadedRoot && issued.rows.isNotEmpty() && issued.rows == live.rows &&
            issued.sameControls(live) && (child?.accepts(issued) ?: (issued.title == section &&
            !issued.hiddenTitle && !issued.playlist && issued.layer == null))

    fun canReturnToPlaylist(page: Int, issued: ParsedAppleUi, live: ParsedAppleUi) =
        section == "Playlists" && page in 2..10000 && child?.distant(issued) == true &&
            issued.rows == live.rows && issued.scroll == live.scroll && issued.previous == live.previous &&
            issued.back == live.back && issued.collectionSize == live.collectionSize && issued.sameControls(live)

    // A distant Songs selection can skip backward page reads. Only the
    // original Downloaded section can authorize this read. A matching title
    // in a playlist or a child album carries no such authority.
    fun canReturnToSongs(page: Int, issued: ParsedAppleUi, live: ParsedAppleUi): Boolean =
        page >= 3 && section == "Songs" && child == null && issued.title == section &&
            !issued.hiddenTitle && !issued.playlist && !issued.downloadedRoot && issued.layer == null &&
            issued.back != null && issued.back == live.back && issued.previous != null &&
            issued.previous == live.previous && issued.scroll == live.scroll && issued.rows.isNotEmpty() && issued.rows == live.rows &&
            issued.identities.size == issued.rows.size && issued.rows.all { it.playable && !it.browsable } &&
            issued.sameControls(live)

    fun matches(view: ParsedAppleUi, livePositions: Map<String, Int>): Boolean =
        first.rows == view.rows && first.sameControls(view) && first.back == view.back &&
            view.previous == null && first.scroll == view.scroll && order(view, livePositions) == positions
}
