package org.dx340.remote.sources

import org.dx340.remote.protocol.AuthorizationSession
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** Only a deliberate lookup may inspect more than the current album. One
 * controller sees ephemeral choices, never a document ID or an audio URI. */
internal class MusicLyricVersions {
    data class Matches(val files: List<MusicCatalog.File>, val limited: Boolean)
    // The active connection owns the lease and its ledger. A choice must
    // not keep the controller or its past replies alive after disconnect.
    private class Offers(val binding: MusicLyrics.Binding, val deadline: Long) {
        val files = mutableMapOf<String, MusicCatalog.File>()
    }
    private val active = java.util.WeakHashMap<AuthorizationSession.Lease, Offers>()
    fun clear() = active.clear()
    fun clear(owner: AuthorizationSession.Lease) { active.remove(owner) }
    fun observe(key: String?) {
        active.values.removeAll { it.binding.key != key }
    }

    fun offer(owner: AuthorizationSession.Lease, binding: MusicLyrics.Binding, now: Long, matches: Matches): JSONObject {
        val next = Offers(binding, now + 300_000)
        val list = JSONArray()
        var bytes = 256
        for (file in matches.files.take(MAX_MATCHES)) {
            val id = UUID.randomUUID().toString().replace("-", "")
            val row = JSONObject().put("id", id).put("album", file.parent.getOrElse(1) { file.parent.first() })
                .put("disc", file.parent.getOrNull(2).orEmpty()).put("name", file.entry.name)
            bytes += row.toString().toByteArray().size + 1
            if (bytes > 32_768) break
            next.files[id] = file
            list.put(row)
        }
        active[owner] = next
        return JSONObject().put("key", binding.key).put("format", "music-versions")
            .put("limited", matches.limited || list.length() < matches.files.size).put("items", list)
    }

    fun selected(owner: AuthorizationSession.Lease, binding: MusicLyrics.Binding, id: String, now: Long): MusicCatalog.File? {
        val current = active[owner] ?: return null
        if (now >= current.deadline) {
            clear(owner)
            return null
        }
        if (current.binding != binding) return null
        return current.files[id]
    }

    companion object {
        const val MAX_ALBUMS = 32
        const val MAX_MATCHES = 24
        private const val MAX_ENTRIES = 4096
        private val idPattern = Regex("[0-9a-f]{32}")
        fun validRequest(value: String) = value == "list" || idPattern.matches(value)

        // Only the manual list uses this ranking. A concert folder may add
        // a year, the artist or "Tour" to the album shown by the player.
        // Never relax the automatic lookup or the exact artist/title checks.
        private class AlbumOrder(val song: MusicLyrics.Song) {
            private fun terms(name: String) = words.findAll(
                java.text.Normalizer.normalize(name, java.text.Normalizer.Form.NFKC).lowercase(java.util.Locale.ROOT)
            ).map { it.value }.toSet()
            private val artist = terms(song.artist)
            private val wanted = terms(song.album) - artist
            private val scores = mutableMapOf<String, Int>()
            fun rank(path: List<String>): Int {
                val name = path.getOrNull(1) ?: return 0
                return scores.getOrPut(name) {
                    if (MusicLyrics.matchesAlbum(name, song)) return@getOrPut Int.MAX_VALUE
                    if (wanted.isEmpty()) return@getOrPut 0
                    val found = terms(name) - artist
                    val hits = wanted.count { it in found }
                    if (hits < minOf(2, wanted.size)) 0 else hits * 1024 - found.size
                }
            }
        }
        private val words = Regex("""[\p{L}\p{M}\p{N}]+""")

        // Read the likeliest album and its discs before the directory limit.
        // At equal priority, scan albums before discs. Never inspect another
        // artist, a lyric body or an audio file while preparing the choices.
        fun find(song: MusicLyrics.Song, listing: (List<String>) -> MusicCatalog.Listing): Matches =
            find(song, { false }, listing = listing)

        // A bounded search can still offer verified choices. A time limit is
        // never interpreted as a complete search or an automatic selection.
        fun find(song: MusicLyrics.Song, outOfTime: () -> Boolean, mango: Boolean = false,
                 listing: (List<String>) -> MusicCatalog.Listing): Matches {
            val names = if (mango) MangoLyricMatch.Names(song.title) else null
            val lookup = if (names == null) song else song.copy(title = names.lookupTitle)
            val artist = MusicLyrics.artistDirectory(lookup, listing) ?: return Matches(emptyList(), false)
            val order = AlbumOrder(song)
            val folders = java.util.PriorityQueue(compareByDescending<List<String>> { order.rank(it) }
                .thenBy { it.size }.thenBy { it.getOrNull(1) }.thenBy { it.getOrNull(2) })
            folders.add(listOf(artist))
            val files = mutableListOf<MusicCatalog.File>()
            fun result(limited: Boolean) = Matches(files.sortedWith(compareByDescending<MusicCatalog.File> {
                order.rank(it.parent)
            }.thenByDescending { it.parent.getOrNull(1) }.thenBy { it.parent.getOrNull(2) }
                .thenBy { it.entry.name }), limited)
            var examined = 0
            var directories = 0
            var limited = false
            while (folders.isNotEmpty()) {
                if (outOfTime()) return result(true)
                val parent = folders.remove()
                if (parent.size > 1 && ++directories > MAX_ALBUMS) return result(true)
                val page = listing(parent)
                for (entry in page.rows) {
                    if (++examined > MAX_ENTRIES) return result(true)
                    if (entry.directory) {
                        if (parent.size >= 3) limited = true else folders.add(parent + entry.name)
                    } else if (page.hasLyrics(entry) &&
                        (names?.accepts(entry.name) ?: MusicLyrics.matchesTitle(entry.name, song.title))) {
                        if (files.size == MAX_MATCHES) return result(true)
                        files += MusicCatalog.File(parent, entry, song.epoch)
                    }
                }
            }
            return result(limited)
        }
    }
}
