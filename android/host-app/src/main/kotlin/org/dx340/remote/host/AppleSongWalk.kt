package org.dx340.remote.host

import org.dx340.remote.sources.LibraryViewport
import org.dx340.remote.sources.ParsedAppleUi

/** Only for walking forward through an already displayed prefix of Downloaded Songs.
 * The phone checks each intermediate page against its own ordered list. Intermediate
 * pages carry no control IDs. The final page still needs an independent Play request. */
internal object AppleSongWalk {
    const val PREFIX = "ui:songs-toward:"
    const val DEADLINE_MS = 7800L
    private const val MAX_POSITION = 999_999

    fun target(parent: String): Int? {
        if (!parent.startsWith(PREFIX)) return null
        val n = parent.substring(PREFIX.length).toIntOrNull() ?: return null
        return n.takeIf { it in 0..MAX_POSITION && parent == PREFIX + it }
    }

    data class Row(val position: Int, val key: String)

    fun rows(view: ParsedAppleUi, positions: Map<String, Int>, page: Int): List<Row>? {
        if (page !in 0..10000 || view.title != "Songs" || view.downloadedRoot || view.playlist ||
            view.hiddenTitle || view.layer != null || view.scroll == null || view.back == null ||
            (page == 0 && view.previous != null) || (page > 0 && view.previous != view.scroll) ||
            view.rows.size !in 2..50 || view.identities.size != view.rows.size) return null
        var prior = -1
        return view.rows.mapIndexed { index, row ->
            if (!row.playable || row.browsable || row.title.isBlank()) return null
            val position = row.index ?: positions[row.path] ?: return null
            if (position !in 0..MAX_POSITION || position <= prior) return null
            prior = position
            Row(position, LibraryViewport.key(row, view.identities[index]))
        }
    }

    // Advancing the list can repeat boundary rows. Each repeated position
    // must keep its identity. The phone also verifies that no row was skipped.
    fun advanced(before: List<Row>, after: List<Row>, target: Int): Boolean {
        if (before.isEmpty() || after.isEmpty() || target <= before.last().position ||
            after.first().position < before.first().position || after.first().position > target ||
            after.last().position <= before.last().position ||
            (after.last().position >= target && after.none { it.position == target })) return false
        return before.dropWhile { it.position < after.first().position } ==
            after.takeWhile { it.position <= before.last().position }
    }

    // Require two complete, equal views at least 450 ms apart. The last read
    // duration helps schedule the next sample, never decides whether it passes.
    class Settling {
        private var view: ParsedAppleUi? = null
        private var offsets: Map<String, Int> = emptyMap()
        private var since = 0L

        fun reset() {
            view = null
            offsets = emptyMap()
        }

        fun ready(current: ParsedAppleUi, positions: Map<String, Int>, now: Long): Boolean {
            if (view != current || offsets != positions || now < since) {
                view = current
                offsets = positions
                since = now
                return false
            }
            return now - since >= 450L
        }

        fun delayMs(now: Long, readMs: Long): Long = if (view == null) 150L
            else (450L - (now - since).coerceAtLeast(0L) - readMs.coerceIn(0L, 250L)).coerceAtLeast(20L)
    }

    fun more(page: Int, steps: Int, lastPosition: Int, target: Int, elapsedMs: Long) =
        steps in 1..2 && page in 1..9999 && lastPosition < target && elapsedMs in 0 until 3600L
}
