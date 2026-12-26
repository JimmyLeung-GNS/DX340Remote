package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayInputStream

class MusicLyricsTest {
    private val file = MusicCatalog.File(listOf("Group", "Album"),
        MusicCatalog.Entry("03. Test.flac", false, 12, 11), "r")
    @Test fun recheckRequiresBothTheUnchangedRecordingAndItsLyricsInTheSameListing() {
        val names = setOf("03. Test.lrc")
        val rows = listOf(file.entry)
        MusicCatalog.Listing(rows, names).checkLyrics(file)
        fun failure(listing: MusicCatalog.Listing) = runCatching { listing.checkLyrics(file) }.exceptionOrNull()?.message
        assertEquals("LYRICS_UNAVAILABLE", failure(MusicCatalog.Listing(rows)))
        assertEquals("STALE_LIBRARY", failure(MusicCatalog.Listing(listOf(file.entry.copy(bytes = 13)), names)))
        assertEquals("STALE_LIBRARY", failure(MusicCatalog.Listing(emptyList(), names)))
    }

    private val song = MusicLyrics.Song("e", "Test", "Band", "Album", 30000, 3, 3)
    private val lookup = MusicLyrics()
    @Test fun standaloneAppleFileNeedsOneArtistOneAlbumAndTheExactTitle() {
        fun folder(name: String) = MusicCatalog.Entry(name, true, 0, 0)
        val folder = listOf("Band", "Album")
        val binding = MusicLyrics.Binding(null, song, "key")
        val onlyLyrics = MusicCatalog.Listing(emptyList(), setOf("Test.lrc"))
        fun read(enabled: Boolean = true, albums: List<String> = listOf("Album"),
                 contents: MusicCatalog.Listing = onlyLyrics, selected: MusicLyrics.Binding = binding) =
            MusicLyrics.document(selected, enabled) { path ->
                when (path) {
                    emptyList<String>() -> MusicCatalog.Listing(listOf(folder("Band")))
                    listOf("Band") -> MusicCatalog.Listing(albums.map { folder(it) })
                    folder -> contents
                    else -> error("unexpected path")
                }
            }
        val doc = requireNotNull(read())
        assertEquals(MusicLyrics.Document(folder, "Test.lrc", null), doc)
        doc.recheck(song, onlyLyrics)
        assertNull(read(enabled = false))
        assertNull(read(albums = listOf("Album", "Band - 2024 - Album")))
        assertNull(read(selected = binding.copy(song = song.copy(artist = "Other"))))
        assertNull(read(selected = binding.copy(song = song.copy(album = ""))))
        assertNull(read(selected = binding.copy(song = song.copy(title = "../Test"))))
        assertNull(read(contents = MusicCatalog.Listing(emptyList(), setOf("01. Test.lrc"))))
        val competing = MusicCatalog.Listing(listOf(file.entry), setOf("Test.lrc"))
        assertNull(read(contents = competing))
        assertTrue(runCatching { doc.recheck(song, competing) }.isFailure)
        assertTrue(runCatching { doc.recheck(song, MusicCatalog.Listing(emptyList())) }.isFailure)
        val sibling = MusicCatalog.Listing(listOf(file.entry), setOf("Test.lrc", "03. Test.lrc"))
        for (enabled in listOf(false, true)) {
            assertEquals("03. Test.lrc", read(enabled, contents = sibling)?.name)
        }
    }
    private val old = song.copy(title = "Other", item = 2)
    private fun start() = lookup.dispatched(file, "e", old, 100)
    @Test fun exactNeighborOnly() {
        assertEquals("03. Test.lrc", MusicLyrics.sidecar(file))
        assertEquals("音.lrc", MusicLyrics.sidecar(file.copy(entry=file.entry.copy(name="音.WAV"))))
        for (name in listOf("../x.flac", ".hidden.wav", "x.txt", "a/b.wav", "a\\b.wav"))
            assertNull(MusicLyrics.sidecar(file.copy(entry=file.entry.copy(name=name))))
        assertNull(MusicLyrics.sidecar(file.copy(parent=listOf(".."))))
        assertNull(MusicLyrics.sidecar(file.copy(entry=file.entry.copy(directory=true))))
    }
    @Test fun bindsOnlyAfterTheExpectedSongPlaysAndSurvivesPause() {
        start()
        assertNull(lookup.current(old, true, 200))
        assertNull(lookup.current(song, false, 400))
        val match = lookup.current(song,true,401)!!
        assertTrue(match.key.matches(Regex("[0-9a-f]{64}")))
        assertSame(file, match.file)
        assertSame(match, lookup.current(song,false,20000))
        assertNull(lookup.current(song.copy(artist="Other"),true,20001))
        assertNull(lookup.current(song,true,20002))
    }
    @Test fun mismatchOrSlowTransitionCannotAttachLater() {
        for (changed in listOf(song.copy(epoch="next"),song.copy(title="Unrelated"))) {
            start()
            assertNull(lookup.current(changed,true,202))
            assertNull(lookup.current(song,true,203))
        }
        start()
        assertNull(lookup.current(song,true,10101))
        lookup.dispatched(file,"e",song,1)
        assertNull(lookup.current(song,true,2))
    }
    @Test fun newSelectionAndStorageChangeRetireKeys() {
        start()
        val first = lookup.current(song,true,200)!!
        start()
        assertNotEquals(first.key,lookup.current(song,true,200)!!.key)
        lookup.clear()
        assertNull(lookup.current(song,true,201))
    }
    @Test fun recognizesDiscAndTrackPrefixesWithoutFuzzyMatching() {
        for (name in listOf("Test.flac", "03. Test.wav", "03 - Test.flac", "01-03-Test.flac",
                "02_03_Test.wav", "3 Test.WAV", "tEst.flac")) {
            assertTrue(name, MusicLyrics.matchesTitle(name, "Test"))
        }
        assertTrue(MusicLyrics.matchesTitle("01. 01. Name.wav", "01. Name"))
        assertTrue(MusicLyrics.matchesTitle("01. É.flac", "E\u0301"))
        for (name in listOf("01. Test live.wav", "01_02-Test.wav", "01. 02. Test.flac", "Testing.flac"))
            assertFalse(name, MusicLyrics.matchesTitle(name, "Test"))
    }
    @Test fun queueChangesAloneDoNotProveASecondRecordingOfTheSameTitle() {
        lookup.dispatched(file, "e", song, 0)
        assertNull(lookup.current(song.copy(item = 4), true, 1))
        assertNull(lookup.current(song.copy(number = 4), true, 2))
        assertNotNull(lookup.current(song.copy(album = "Another"), true, 3))
    }
    @Test fun localLookupCannotUseAnotherSessionSourceOrClockKey() {
        val key = MusicLyrics.lookupKey("mango", song)
        assertTrue(key!!.matches(Regex("[0-9a-f]{64}")))
        assertNotEquals(key, LyricClockSample.key("mango", "e", "Test", "Band", "Album", 30000, 3, 3))
        assertNotEquals(key, MusicLyrics.lookupKey("apple", song))
        for (other in listOf(song.copy(title = "Next"), song.copy(item = 4), song.copy(number = 4),
            song.copy(artist = "Another"), song.copy(album = "Other"), song.copy(duration = 29999), song.copy(epoch = "new")))
            assertNotEquals(key, MusicLyrics.lookupKey("mango", other))
        for (bad in listOf(song.copy(title = ".."), song.copy(artist = ""), song.copy(album = " ../Music"),
            song.copy(artist = "a/b"), song.copy(duration = 0), song.copy(epoch = "")))
            assertNull(MusicLyrics.lookupKey("mango", bad))
    }
    @Test fun scopedLookupRequiresExactlyOneAlbumAndAudioFile() {
        fun find(artists: List<String> = listOf("Band"), albums: List<String> = listOf("Band - 2024 - Album"),
                 files: List<String> = listOf("01-03-Test.wav"), sidecars: Set<String> = setOf("01-03-Test.lrc")) =
            MusicLyrics.find(song) { path ->
                val names = when (path.size) {
                    0 -> artists
                    1 -> { assertEquals("Band", path.first()); albums }
                    2 -> { assertEquals(albums.single(), path.last()); files }
                    else -> error("Unbounded search")
                }
                MusicCatalog.Listing(names.map { MusicCatalog.Entry(it, path.size < 2, 11, 21) }, sidecars)
            }
        assertEquals(listOf("Band", "Band - 2024 - Album", "01-03-Test.wav"), find()!!.path)
        assertNotNull(find(albums = listOf("album")))
        assertNull(find(artists = listOf("Band", "bAND")))
        assertNull(find(artists = listOf("Other")))
        assertNull(find(albums = listOf("Album", "Band - 2026 - Album")))
        assertNull(find(albums = listOf("Another - 2024 - Album")))
        assertNull(find(albums = listOf("Album (Live)")))
        assertNull(find(files = listOf("01-03-Test.wav", "03. Test.flac")))
        assertNull(find(files = listOf("01-03-Test.wav", "Test.m4a")))
        assertNull(find(files = listOf("01-03-Test.wav", "01-03-Test.flac")))
        assertNull(find(files = listOf("01-03-Test.m4a")))
        assertNull(find(sidecars = setOf("Test.lrc")))
        assertNull(find(sidecars = emptySet()))
        assertNull(MusicLyrics.find(song.copy(album = "")) { error("Missing album cannot start a search") })
    }
    @Test fun nextSongCanUseTheSameConfirmedFolderWithoutTrustingAnAlbumName() {
        val original = file.copy(revision = "e")
        val next = song.copy(title = "Second", item = 4, number = 4)
        val entry = file.entry.copy(name = "04. Second.wav")
        val contents = MusicCatalog.Listing(listOf(file.entry, entry), setOf("04. Second.lrc"))
        lookup.dispatched(original, "e", old, 0)
        val first = lookup.request("mango", song, true, 100)!!
        assertSame(original, MusicLyrics.resolve(first) { error("Direct file") })
        val following = lookup.request("mango", next, true, 12000)!!
        assertNotEquals(first.key, following.key)
        assertNotEquals(MusicLyrics.lookupKey("mango", next), following.key)
        assertEquals(following, lookup.request("mango", next, false, 14000))
        assertEquals(entry, MusicLyrics.resolve(following) {
            assertEquals(original.parent, it)
            contents
        }!!.entry)
        for (bad in listOf(listOf(entry), listOf(original.entry.copy(modified = 50), entry),
            listOf(original.entry, entry, entry.copy(name = "05. Second.wav")))) {
            assertNull(MusicLyrics.resolve(following) { MusicCatalog.Listing(bad, setOf("04. Second.lrc")) })
        }
        lookup.clear()
        assertNull(lookup.request("mango", next, true, 15000)?.albumAnchor)
    }

    @Test fun nextSongWithDroppedPunctuationUsesOnlyTheConfirmedFolder() {
        val original = file.copy(revision = song.epoch)
        lookup.dispatched(original, song.epoch, old, 0)
        assertSame(original, lookup.request("com.ibasso.music", song, true, 100)?.file)
        for ((title, name) in listOf("Part: Two" to "Part Two", "Set</Two" to "SetTwo", "Echo?" to "Echo？")) {
            val next = song.copy(title = title, item = 4, number = 4)
            val following = lookup.request("com.ibasso.music", next, true, 12_000)!!
            assertSame(original, following.albumAnchor)
            val candidate = file.entry.copy(name = "04. $name.wav")
            fun doc(vararg entries: MusicCatalog.Entry) = MusicLyrics.document(following, false) {
                assertEquals(original.parent, it)
                MusicCatalog.Listing(entries.toList(), setOf("04. $name.lrc"))
            }
            val found = checkNotNull(doc(original.entry, candidate))
            assertEquals("04. $name.lrc", found.name)
            fun recheck(vararg entries: MusicCatalog.Entry) = runCatching {
                found.recheck(next, MusicCatalog.Listing(entries.toList(), setOf("04. $name.lrc")))
            }.exceptionOrNull()?.message
            assertNull(recheck(original.entry, candidate))
            assertEquals("STALE_LIBRARY", recheck(original.entry.copy(modified = 42), candidate))
            assertEquals("LYRICS_UNAVAILABLE", recheck(original.entry, candidate, candidate.copy(name = "$name.m4a")))
            assertNull(doc(candidate))
            assertNull(doc(original.entry.copy(bytes = 42), candidate))
            assertNull(doc(original.entry, candidate, candidate.copy(name = "$name.m4a")))
            if ('/' !in title) assertNull(doc(original.entry, candidate, candidate.copy(name = "$title.flac")))
            assertNull(doc(original.entry, candidate.copy(name = "04. $name live.wav")))
        }
    }

    @Test fun exactAlbumWithChangedFilenameCannotExpandAppleLookup() {
        val next = song.copy(title = "Part: Two")
        val entry = file.entry.copy(name = "04. Part Two.wav")
        fun read(apple: Boolean): MusicLyrics.Document? {
            val source = if (apple) "com.apple.android.music" else "com.ibasso.music"
            val binding = MusicLyrics.Binding(null, next, MusicLyrics.lookupKey(source, next)!!)
            return MusicLyrics.document(binding, apple) { path ->
                when (path.size) {
                    0 -> MusicCatalog.Listing(listOf(MusicCatalog.Entry(song.artist, true, 0, 0)))
                    1 -> MusicCatalog.Listing(listOf(MusicCatalog.Entry(song.album, true, 0, 0)))
                    else -> MusicCatalog.Listing(listOf(entry), setOf("04. Part Two.lrc"))
                }
            }
        }
        assertEquals(entry, read(false)?.recording?.entry)
        assertNull(read(true))
    }

    @Test fun noFolderReuseAcrossAnAlbumArtistSessionOrUnknownOrdinal() {
        val next = song.copy(title = "Second", item = 4, number = 4)
        for (other in listOf(next.copy(artist = "Different"), next.copy(album = "Another"),
                next.copy(epoch = "f"), next.copy(item = -1, number = 0),
                next.copy(title = song.title), next.copy(number = 3, item = 3))) {
            start()
            lookup.request("mango", song, true, 200)
            assertNull(lookup.request("mango", other, true, 300)?.albumAnchor)
        }
    }

    @Test fun strictBoundedUtf8() {
        fun text(bytes: ByteArray, length: Long=bytes.size.toLong()) =
            runCatching { MusicLyrics.decode(ByteArrayInputStream(bytes),length) }.getOrNull()
        assertEquals("[00:01]例\n[00:01]Test",text("\uFEFF[00:01]例\n[00:01]Test".toByteArray()))
        for (bad in listOf(""," ","ab\u0000", "x".repeat(769), "x\n".repeat(602),"z".repeat(18001)))
            assertNull(text(bad.toByteArray()))
        val longSong = ("[00:01]" + "a".repeat(90) + "\n").repeat(350)
        assertEquals(longSong, text(longSong.toByteArray()))
        assertNull(text(byteArrayOf(1), MusicLyrics.MAX_BYTES + 1L))
        assertNull(text(byteArrayOf(-1,-1)))
        assertNull(text("two".toByteArray(),2))
        assertNull(text("two".toByteArray(),4))
    }
}
