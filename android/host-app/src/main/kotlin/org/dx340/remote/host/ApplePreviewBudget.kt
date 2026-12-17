package org.dx340.remote.host

/** Reserve enough space for every unobscured album, even on a cold phone.
 * Keep the encoding independent of cache hits so the SHA-256 stays reusable.
 * Other layouts can mix headers with much smaller thumbnails. */
internal class ApplePreviewBudget(pageBytes: Int, albumTiles: Int) {
    private var remaining = minOf(10_500, 51_000 - pageBytes)
    private val share = if (albumTiles > 0) 10_500 / albumTiles else 10_500

    // ASCII Base64 plus a conservative allowance for thumbKey, JSON fields
    // and Android's escaping of slashes in quoted strings.
    private fun cost(base64: String) = 150 + base64.length + base64.count { it == '/' }

    fun fitsImage(base64: String) = cost(base64) <= share

    fun reserve(base64: String): Boolean {
        val bytes = cost(base64)
        if (bytes > share || bytes > remaining) return false
        remaining -= bytes
        return true
    }

    val full get() = remaining < 150
}
