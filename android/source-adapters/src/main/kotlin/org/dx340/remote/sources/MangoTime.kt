package org.dx340.remote.sources

/** Only Mango's own visible elapsed label can produce a live reading. */
data class MangoTime(val key: String, val title: String, val artist: String, val album: String, val duration: Long) {
    private fun parse(label: String?): Long? {
        val parts = label?.trim()?.takeIf { TIME.matches(it) }?.split(':') ?: return null
        val seconds = parts.last().toLong()
        val minutes = parts[parts.lastIndex - 1].toLong()
        val hours = if (parts.size == 3) parts.first().toLong() else 0L
        if (seconds >= 60 || (parts.size == 3 && minutes >= 60)) return null
        return (hours * 3600 + minutes * 60 + seconds) * 1000
    }

    fun read(elapsed: String?, total: String?, name: String?, performer: String?, release: String?): Long? {
        if (duration !in 1..86_400_000L || !MusicLyrics.sameTag(name, title)) return null
        if (performer.isNullOrBlank() && release.isNullOrBlank()) return null
        if (!performer.isNullOrBlank() && !MusicLyrics.sameTag(performer, artist)) return null
        if (!release.isNullOrBlank() && !MusicLyrics.sameTag(release, album)) return null
        val length = parse(total) ?: return null
        if (kotlin.math.abs(length - duration) >= 1_000) return null
        return parse(elapsed)?.takeIf { it <= length && it <= duration }
    }

    private companion object {
        val TIME = Regex("""(?:[0-9]{1,2}:)?[0-9]{1,4}:[0-9]{2}""")
    }
}
