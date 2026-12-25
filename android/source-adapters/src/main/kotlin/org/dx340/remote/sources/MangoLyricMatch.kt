package org.dx340.remote.sources

/** A concert folder can be named differently from the album in its audio tags.
 * Only a complete, bounded search for one current Mango recording may bridge that gap.
 * No folder ranking, closest duration or manual version choice is used as evidence. */
internal object MangoLyricMatch {
    data class Tags(val title: String?, val artist: String?, val album: String?, val durationMs: Long?)

    private const val MAX_ENTRIES = 4096
    private val header = Regex("""\[(ti|title|ar|artist|al|album)\s*:\s*([^]]*)]""", RegexOption.IGNORE_CASE)

    /** Folder names can be correct even when a sibling is from a different show.
     * Missing optional tags in older files are not a contradiction. */
    fun consistent(song: MusicLyrics.Song, tags: Tags): Boolean {
        fun agrees(value: String?, expected: String) =
            value.isNullOrBlank() || expected.isBlank() || MusicLyrics.sameTag(value, expected)
        return agrees(tags.title, song.title) && agrees(tags.artist, song.artist) &&
            agrees(tags.album, song.album) &&
            (tags.durationMs == null || tags.durationMs in (song.duration - 1)..(song.duration + 1))
    }

    /** Never return a conflicting LRC automatically, even for a matching audio file. */
    fun consistentHeaders(song: MusicLyrics.Song, text: String): Boolean = text.lineSequence().all { line ->
        val match = header.matchEntire(line.trim()) ?: return@all true
        val expected = when (match.groupValues[1].lowercase()) {
            "ti", "title" -> song.title
            "ar", "artist" -> song.artist
            else -> song.album
        }
        val value = match.groupValues[2]
        expected.isBlank() || value.isBlank() || MusicLyrics.sameTag(value, expected)
    }

    // Some transfers omit characters forbidden in Windows filenames. This
    // alternate stem is only a candidate filter. Never use it as a path, a
    // recording identifier or as evidence in place of the original tags.
    fun filenameTitle(title: String): String? {
        if (title.length !in 1..255 || title.startsWith('/') || title.endsWith('/') ||
            title.contains("..") || title.contains('\\') || title.contains("//")) return null
        return title.filterNot { it in ":<>/?*|\"" }.trim().takeIf(MusicCatalog::validName)
    }

    fun find(binding: MusicLyrics.Binding, expired: () -> Boolean,
             listing: (List<String>) -> MusicCatalog.Listing,
             metadata: (MusicCatalog.File) -> Tags?): MusicLyrics.Document? {
        val song = binding.song
        if (binding.file != null || binding.albumAnchor != null || !MusicCatalog.validName(song.album) ||
            MusicLyrics.lookupKey("com.ibasso.music", song) != binding.key || expired()) return null
        val stem = filenameTitle(song.title) ?: song.title
        val artist = MusicLyrics.artistDirectory(song.copy(title = stem), listing) ?: return null
        val pending = ArrayDeque<List<String>>()
        pending.add(listOf(artist))
        var directories = 0
        var examined = 0
        var candidates = 0
        var match: MusicCatalog.File? = null
        while (pending.isNotEmpty()) {
            if (expired()) return null
            val path = pending.removeFirst()
            val page = listing(path)
            for (entry in page.rows) {
                if (++examined > MAX_ENTRIES) return null
                if (entry.directory) {
                    // Preserve the ordinary album lookup's rejection of duplicate
                    // folders, conflicting files and a missing exact sidecar.
                    if (path.size == 1 && MusicLyrics.matchesAlbum(entry.name, song)) return null
                    if (++directories > MusicLyricVersions.MAX_ALBUMS || path.size >= MusicCatalog.MAX_DEPTH) return null
                    pending.add(path + entry.name)
                    continue
                }
                if (!MusicLyrics.matchesTitle(entry.name, song.title) &&
                    (stem == song.title || !MusicLyrics.matchesTitle(entry.name, stem))) continue
                // Even a recording without lyrics can make the result ambiguous.
                if (!entry.canCheckDuration || ++candidates > MusicLyricVersions.MAX_MATCHES || expired()) return null
                val file = MusicCatalog.File(path, entry, song.epoch)
                val tags = metadata(file) ?: return null
                val duration = tags.durationMs?.takeIf { it in 1..86_400_000L } ?: return null
                // Mango and the platform extractor can round the last sample differently.
                if (duration !in (song.duration - 1)..(song.duration + 1)) continue
                if (match != null || !entry.playable || !page.hasLyrics(entry) ||
                    !MusicLyrics.sameTag(tags.title, song.title) ||
                    !MusicLyrics.sameTag(tags.artist, song.artist) ||
                    !MusicLyrics.sameTag(tags.album, song.album)) return null
                match = file
            }
        }
        val file = match ?: return null
        if (expired()) return null
        return MusicLyrics.Document(file.parent, MusicLyrics.sidecar(file) ?: return null, file)
    }
}
