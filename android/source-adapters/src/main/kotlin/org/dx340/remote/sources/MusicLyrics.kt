package org.dx340.remote.sources

import java.io.InputStream
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.text.Normalizer
import java.util.Locale
import java.util.UUID

/** A direct Music selection is a candidate, never proof of the playing song.
 * Only a changed, matching Mango session can expose its sibling LRC. */
internal class MusicLyrics {
    data class Song(val epoch: String, val title: String, val artist: String, val album: String,
                    val duration: Long, val item: Long, val number: Long)
    data class Binding(val file: MusicCatalog.File?, val song: Song, val key: String,
                       val albumAnchor: MusicCatalog.File? = null)
    data class Document(val parent: List<String>, val name: String, val recording: MusicCatalog.File?,
                        val checkFolder: Boolean = false, val anchor: MusicCatalog.File? = null) {
        fun recheck(song: Song, contents: MusicCatalog.Listing) {
            if (recording == null) {
                if (standalone(song, parent, contents) != this) error("LYRICS_UNAVAILABLE")
                return
            }
            contents.checkLyrics(recording)
            if (anchor != null && !anchor.matches(contents.rows.singleOrNull { it.name == anchor.entry.name }))
                error("STALE_LIBRARY")
            if (checkFolder && inFolder(song, parent, contents, MangoLyricMatch.Names(song.title)) != recording)
                error("LYRICS_UNAVAILABLE")
        }
    }
    private data class Candidate(val file: MusicCatalog.File, val epoch: String, val previous: Song?,
                                 val deadline: Long)
    private var candidate: Candidate? = null
    private var bound: Binding? = null
    private var origin: Binding? = null

    fun clear() { candidate = null; bound = null; origin = null }
    fun dispatched(file: MusicCatalog.File, epoch: String, previous: Song?, now: Long) {
        clear()
        if (sidecar(file) != null) candidate = Candidate(file, epoch, previous, now + 10000)
    }

    fun current(song: Song?, playing: Boolean, now: Long): Binding? {
        bound?.let {
            if (song == it.song) return it
            bound = null
        }
        origin?.let {
            if (song == null || song.epoch != it.song.epoch || song.artist != it.song.artist ||
                song.album != it.song.album || song.artist.isBlank() || song.album.isBlank()) origin = null
        }
        val selection = candidate ?: return null
        if (now > selection.deadline || (song != null && song.epoch != selection.epoch)) {
            clear()
            return null
        }
        if (!playing || song == null || song == selection.previous || song.title.isBlank() || song.duration <= 0) return null
        val name = selection.file.entry.name
        val title = song.title.trim()
        if (!matchesTitle(name, title)) {
            // The old title can briefly remain while Mango updates its queue.
            if (title != selection.previous?.title) clear()
            return null
        }
        // Queue IDs often change before the title. Never bind a second
        // recording of the same title on the strength of the queue alone.
        if (selection.previous?.let {
                it.title == song.title && it.artist == song.artist && it.album == song.album &&
                    it.duration == song.duration
            } == true) return null
        candidate = null
        return Binding(selection.file, song, MessageDigest.getInstance("SHA-256")
            .digest(UUID.randomUUID().toString().toByteArray()).joinToString("") { "%02x".format(it) })
            .also { bound = it; origin = it }
    }

    /** Keep the album folder only during the same Mango session. This
     * also handles concert releases whose album tag differs from the folder.
     * A new recording needs its own title match and a fresh directory read. */
    fun request(source: String, song: Song, playing: Boolean, now: Long): Binding? {
        current(song, playing, now)?.let { return it }
        val key = lookupKey(source, song) ?: return null
        val first = origin
        if (first != null && first.file != null && first.file.parent.isNotEmpty() &&
            first.song.title != song.title && first.song.artist.isNotBlank() && first.song.album.isNotBlank() &&
            ((first.song.item >= 0 && song.item >= 0 && song.item != first.song.item) ||
                (first.song.number > 0 && song.number > 0 && song.number != first.song.number))) {
            // Eligibility was checked against the actual package above.
            // The album token scopes the digest only. Appending it to the
            // package during validation used to reject Mango medley titles.
            val scoped = fileKey(source + ":" + first.key, song)
            return Binding(null, song, scoped, first.file)
        }
        return Binding(null, song, key)
    }

    companion object {
        private val trackPrefix = Regex("""^(?:\d{2}([_-])\d{2}\1|\d{1,3}(?:[.-]\s*|\s+-\s+|\s+))""")
        private val dated = Regex("""^\d{4} - (.+)$""")
        private fun normalized(name: String) =
            Normalizer.normalize(name.trim(), Normalizer.Form.NFC).lowercase(Locale.ROOT)

        fun sameTag(actual: String?, expected: String) =
            !actual.isNullOrBlank() && normalized(actual) == normalized(expected)

        fun matchesTitle(name: String, title: String): Boolean {
            val expected = normalized(title)
            val stem = name.substringBeforeLast('.')
            return expected.isNotEmpty() && (expected == normalized(name) || expected == normalized(stem) ||
                expected == normalized(stem.replaceFirst(trackPrefix, "")))
        }

        // A separate, recording-scoped read. The phone cannot supply a path,
        // a filename, or even a search term. No clock or panel key works here.
        fun lookupKey(source: String, song: Song): String? {
            // A missing album can still offer the explicit version picker.
            // It can never authorize an inferred folder or a title-only match.
            if (song.album.isNotBlank() && !MusicCatalog.validName(song.album)) return null
            if (!eligible(song)) {
                // A slash in Mango's *metadata* can never be a provider path.
                // Keep the original title in the key and require tag verification.
                if (source != "com.ibasso.music" || song.album.isBlank()) return null
                val stem = MangoLyricMatch.filenameTitle(song.title) ?: return null
                if (!eligible(song.copy(title = stem))) return null
            }
            return fileKey(source, song)
        }

        private fun fileKey(scope: String, song: Song) = LyricClockSample.key(
            "music-lrc:$scope", song.epoch, song.title, song.artist, song.album, song.duration, song.item, song.number)

        private fun eligible(song: Song) = song.duration in 1..86_400_000L && song.epoch.isNotBlank() &&
            MusicCatalog.validName(song.title) && MusicCatalog.validName(song.artist)

        // Resolve provider names rather than constructing paths from tags.
        fun artistDirectory(song: Song, listing: (List<String>) -> MusicCatalog.Listing): String? {
            if (!eligible(song)) return null
            val artist = normalized(song.artist)
            return listing(emptyList()).rows.singleOrNull {
                it.directory && normalized(it.name) == artist
            }?.name
        }

        fun matchesAlbum(folder: String, song: Song): Boolean {
            val artist = normalized(song.artist)
            val album = normalized(song.album)
            val name = normalized(folder)
            return name == album || name.startsWith("$artist - ") &&
                dated.matchEntire(name.removePrefix("$artist - "))?.groupValues?.get(1) == album
        }

        /** Only Music/Artist/Album, with the optional Artist - YYYY - prefix.
         * Stop at any ambiguity, even if only one copy has lyrics. */
        private fun album(song: Song, listing: (List<String>) -> MusicCatalog.Listing): List<String>? {
            if (!MusicCatalog.validName(song.album)) return null
            val parent = artistDirectory(song, listing) ?: return null
            val folder = listing(listOf(parent)).rows.singleOrNull {
                it.directory && matchesAlbum(it.name, song)
            }?.name ?: return null
            return listOf(parent, folder)
        }

        fun find(song: Song, listing: (List<String>) -> MusicCatalog.Listing): MusicCatalog.File? {
            val names = MangoLyricMatch.Names(song.title)
            val path = album(song.copy(title = names.lookupTitle), listing) ?: return null
            return inFolder(song, path, listing(path), names)
        }

        // Apple recordings need not have an audio copy in shared Music. Only
        // accept an exact, provider-listed title.lrc under the one matching
        // artist and album. A competing recording always rules out this path.
        private fun standalone(song: Song, path: List<String>, contents: MusicCatalog.Listing): Document? {
            if (contents.rows.any { !it.directory && matchesTitle(it.name, song.title) }) return null
            val name = song.title + ".lrc"
            if (!MusicCatalog.validName(name) || !contents.hasDocument(name)) return null
            return Document(path, name, null)
        }

        fun document(binding: Binding, allowStandalone: Boolean,
                     listing: (List<String>) -> MusicCatalog.Listing): Document? {
            val file = if (allowStandalone && binding.file == null && binding.albumAnchor == null) {
                val path = album(binding.song, listing) ?: return null
                val contents = listing(path)
                inFolder(binding.song, path, contents) ?: return standalone(binding.song, path, contents)
            } else resolve(binding, listing) ?: return null
            val checkFolder = !allowStandalone && binding.file == null && MangoLyricMatch.Names(binding.song.title).hasVariants
            return Document(file.parent, sidecar(file) ?: return null, file, checkFolder, binding.albumAnchor)
        }

        fun resolve(binding: Binding, listing: (List<String>) -> MusicCatalog.Listing): MusicCatalog.File? {
            binding.file?.let { return it }
            val anchor = binding.albumAnchor ?: return find(binding.song, listing)
            if (anchor.revision != binding.song.epoch || sidecar(anchor) == null) return null
            val contents = listing(anchor.parent)
            if (!anchor.matches(contents.rows.singleOrNull { it.name == anchor.entry.name })) return null
            val names = MangoLyricMatch.Names(binding.song.title)
            return inFolder(binding.song, anchor.parent, contents, names)?.takeUnless { it.entry == anchor.entry }
        }

        private fun inFolder(song: Song, path: List<String>, contents: MusicCatalog.Listing,
                             names: MangoLyricMatch.Names? = null): MusicCatalog.File? {
            val file = contents.rows.singleOrNull {
                !it.directory && (names?.accepts(it.name) ?: matchesTitle(it.name, song.title))
            }?.takeIf(contents::hasLyrics) ?: return null
            return MusicCatalog.File(path, file, song.epoch)
        }

        // Keep a separate limit from Apple’s on-screen excerpt. Encoded
        // replies are checked again against the BLE envelope budget.
        const val MAX_BYTES = 40960
        fun sidecar(file: MusicCatalog.File): String? {
            if (!file.entry.playable || !MusicCatalog.validName(file.entry.name) ||
                file.parent.size > MusicCatalog.MAX_DEPTH || !file.parent.all(MusicCatalog::validName)) return null
            return (file.entry.name.substringBeforeLast('.') + ".lrc").takeIf(MusicCatalog::validName)
        }
        fun decode(input: InputStream, length: Long): String? {
            if (length !in 1..MAX_BYTES.toLong()) return null
            val bytes = ByteArray(length.toInt())
            val data = java.io.DataInputStream(input)
            data.readFully(bytes)
            if (data.read() != -1) return null
            val text = Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString().removePrefix("\uFEFF")
            if (text.isBlank() || text.any { it.isISOControl() && it !in "\r\n\t" }) return null
            if (text.lineSequence().any { it.length > 768 } || text.lineSequence().count() > 601) return null
            return text
        }
    }
}
