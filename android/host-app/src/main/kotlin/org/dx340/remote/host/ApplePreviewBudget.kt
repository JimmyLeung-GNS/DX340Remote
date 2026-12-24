package org.dx340.remote.host

import org.dx340.remote.protocol.ReplyBudget

/** Share space across every planned crop, including the last song.
 * Cache hints must not change the encoding and invalidate their own hashes. */
internal class ApplePreviewBudget(pageBytes: Int, tiles: Int, header: Boolean = false) {
    companion object {
        // Reserve the same 7.8 seconds for a possible wake, the bounded
        // screenshot and Bluetooth reply on both controller budgets. Only
        // a negotiated section request has the longer observation window.
        fun skipAfterNavigation(elapsedMs: Long, returning: Boolean, gridReturn: Boolean, search: Boolean): Boolean {
            if (search && elapsedMs >= 5900L) return true
            if (!returning) return false
            val limit = ReplyBudget.milliseconds("BROWSE", gridReturn = gridReturn && !search) - 7800L
            return elapsedMs >= limit
        }
    }

    // Tiny Android JPEGs can still take over 1,200 bytes after Base64,
    // JSON escaping and fields. A flat 10,500 / 10 rejected every image.
    // Only dense pages grow, up to 15,000 bytes inside the same page cap.
    private val count = tiles.coerceIn(1, 10)
    private val extra = if (header) (7 - count).coerceIn(0, 2) else 0
    private val allowance = maxOf(10_500, 1_500 * count)
    private var remaining = minOf(allowance, 51_000 - pageBytes)
    private val share = allowance / (count + extra)
    private val headerShare = share * (1 + extra)

    // ASCII Base64 plus a conservative allowance for thumbKey, JSON fields
    // and Android's escaping of slashes in quoted strings.
    private fun cost(base64: String) = 150 + base64.length + base64.count { it == '/' }

    fun fitsImage(base64: String, header: Boolean = false) =
        cost(base64) <= (if (header) headerShare else share)

    fun reserve(base64: String, header: Boolean = false): Boolean {
        val bytes = cost(base64)
        if (bytes > (if (header) headerShare else share) || bytes > remaining) return false
        remaining -= bytes
        return true
    }

    val full get() = remaining < 150
}
