package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class MusicCatalogTest {
    private val catalog = MusicCatalog()
    private val epoch = "session"
    private val song = MusicCatalog.Entry("03. Track.flac", false, 8256, 991)
    private fun root(entries: List<MusicCatalog.Entry>, page: Int = 0): org.json.JSONObject {
        val folder = catalog.directory(epoch, MusicCatalog.ROOT, page, if (page > 0) epoch else null)
        return catalog.render(epoch, folder, MusicCatalog.ROOT, page, MusicCatalog.Listing(entries))
    }
    @Test fun matchingLrcIsOnlyAHintAndCannotShiftSongPositionsOrProduceAPlayableHandle() {
        val entries = listOf(song, song.copy(name = "04. Next.wav"), song.copy(name = "05. Track.m4a"))
        val folder = catalog.directory(epoch, MusicCatalog.ROOT, 0, null)
        val before = MusicCatalog.Listing(entries)
        val listing = MusicCatalog.Listing(entries, setOf("03. Track.lrc", "Next.lrc", "05. Track.lrc"))
        assertEquals(before.identity, listing.identity)
        val result = catalog.render(epoch, folder, MusicCatalog.ROOT, 0, listing)
        val rows = result.getJSONArray("items")
        assertEquals(3, rows.length())
        assertTrue(rows.getJSONObject(0).getBoolean("musicLyricsFile"))
        assertFalse(rows.getJSONObject(1).has("musicLyricsFile"))
        assertFalse(rows.getJSONObject(2).has("musicLyricsFile"))
        assertFalse(result.toString().contains(".lrc"))
    }

    @Test fun directoryBeforeFilesAndOnlyKnownMediaWithNoPathInTokens() {
        val response = root(listOf(song, song.copy(name = "Cover.JPG"), song.copy(name = "Folder", directory = true),
            song.copy(name = "03. Track.m4a"), song.copy(name = ".trash"), song.copy(name = "../Other.flac"),
            song.copy(name = "A.WAV", bytes = 0)))
        val rows = response.getJSONArray("items")
        assertEquals(4, rows.length())
        val album = rows.getJSONObject(0)
        assertTrue(album.getBoolean("browsable"))
        assertFalse(album.getBoolean("playable"))
        val id = album.getString("id")
        assertTrue(id.startsWith(MusicCatalog.DIRECTORY))
        assertFalse(id.contains("Folder"))
        assertEquals(listOf("Folder"), catalog.directory(epoch, id, 0, epoch))
        assertTrue(rows.getJSONObject(1).getBoolean("playable"))
        assertFalse(rows.getJSONObject(2).getBoolean("playable"))
        assertFalse(rows.getJSONObject(3).getBoolean("playable"))
        assertFalse(response.toString().contains("primary:"))
        assertThrows(IllegalStateException::class.java) { catalog.directory(epoch, "music:folder:../", 0, epoch) }
        assertThrows(IllegalStateException::class.java) { catalog.file(epoch, id, epoch) }
    }
    @Test fun revalidateFileAndRejectStaleSelectionEvenAcrossReturnToFolder() {
        val id = root(listOf(song)).getJSONArray("items").getJSONObject(0).getString("id")
        val file = catalog.file(epoch, id, epoch)
        assertEquals(listOf(song.name), file.path)
        assertTrue(file.matches(song))
        for (replacement in listOf(null, song.copy(bytes = 3), song.copy(modified = 1),
                song.copy(name = "04. Track.flac"), song.copy(directory = true))) {
            assertFalse(file.matches(replacement))
        }
        root(listOf(song.copy(bytes = 99)))
        root(listOf(song))
        assertThrows(IllegalStateException::class.java) { catalog.file(epoch, id, epoch) }
        val fresh = root(listOf(song)).getJSONArray("items").getJSONObject(0).getString("id")
        assertThrows(IllegalArgumentException::class.java) { catalog.file("new", fresh, epoch) }
        catalog.clear()
        assertThrows(IllegalArgumentException::class.java) { catalog.file(epoch, fresh, epoch) }
    }
    @Test fun continuationRecognizesReplacedRowsEvenWithSameCountAndFreshFileHandles() {
        val songs = (1..44).map { song.copy(name = "$it.wav") }
        fun identity(entries: List<MusicCatalog.Entry>, page: Int = 0) = root(entries, page).getString("collectionId")
        val first = identity(songs)
        assertEquals(first, identity(songs.reversed(), 1))
        assertEquals(first, identity(songs + song.copy(name = "Cover.jpg")))
        for (replacement in listOf(song, songs[0].copy(bytes = 55), songs[0].copy(modified = 123),
                songs[0].copy(directory = true))) {
            assertNotEquals(first, identity(listOf(replacement) + songs.drop(1), 1))
        }
    }
    @Test fun paginationDoesNotLoseCountOrIssueAnExtraEmptyPage() {
        val songs = (1..50).map { song.copy(name = "$it.wav") }
        assertEquals(1, root(songs).getInt("nextPage"))
        val second = root(songs, 1)
        assertEquals(50, second.getInt("total"))
        assertTrue(second.isNull("nextPage"))
        assertThrows(IllegalArgumentException::class.java) { root(songs, 2) }
        assertThrows(IllegalArgumentException::class.java) { root(listOf(song, song)) }
        assertThrows(IllegalArgumentException::class.java) { catalog.directory(epoch, MusicCatalog.ROOT, 1, "stale") }
    }
    private val page = ParsedMangoUi("Internal Storage", "internal",
        listOf(UiRow("1", "Music", playable = false, browsable = true)), null, null, null, "root")
    @Test fun exactBreadcrumbAndUniqueFilenameRequiredAtEachStep() {
        val walker = MangoMusicPath(listOf("Band", song.name))
        assertEquals(MangoMusicPath.Kind.FOLDER, walker.next(page).kind)
        val band = page.copy(title = "Internal Storage / Music", rows = listOf(UiRow("2", "Band", playable = false, browsable = true)))
        assertEquals(MangoMusicPath.Kind.FOLDER, walker.next(band).kind)
        val album = band.copy(title = band.title + " / Band", rows = listOf(UiRow("3", song.name, playable = true, browsable = false)))
        assertThrows(IllegalArgumentException::class.java) { walker.next(album.copy(storage = "sd")) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(album.copy(title = "Other / Band")) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(album.copy(rows = album.rows + album.rows)) }
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PLAY, "3", song.name), walker.next(album))
        assertThrows(IllegalArgumentException::class.java) { walker.next(album) }
    }
    @Test fun fastPathRequiresCurrentMusicBreadcrumbAndStillChecksFile() {
        val walker = MangoMusicPath(listOf("Band", song.name))
        val album = page.copy(title = "Internal Storage / Music / Band",
            rows = listOf(UiRow("4", song.name, playable = true, browsable = false)))
        assertFalse(walker.startAtVisibleFolder(album.copy(storage = "sd")))
        assertFalse(walker.startAtVisibleFolder(album.copy(title = "Internal Storage / Band")))
        assertFalse(walker.startAtVisibleFolder(album.copy(title = album.title + " Two")))
        assertTrue(walker.startAtVisibleFolder(album))
        assertFalse(walker.startAtVisibleFolder(album))
        assertThrows(IllegalArgumentException::class.java) { walker.next(album.copy(rows = album.rows + album.rows)) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(album.copy(title = "Internal Storage / Music / Other")) }
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PLAY, "4", song.name), walker.next(album))
    }
    @Test fun siblingAlbumStartsAtTheCommonArtistThenChecksEveryComponent() {
        val walker = MangoMusicPath(listOf("Band", "Two", song.name))
        val artist = page.copy(title = "Internal Storage / Music / Band",
            rows = listOf(UiRow("2", "Two", playable = false, browsable = true)))
        val album = artist.copy(title = artist.title + " / One", back = "up1",
            rows = listOf(UiRow("6", song.name, playable = true, browsable = false)))
        assertTrue(walker.startAtVisibleFolder(album))
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PARENT, "up1", "Band"), walker.next(album))
        assertThrows(IllegalArgumentException::class.java) { walker.next(album) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(page) }
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.FOLDER, "2", "Two"), walker.next(artist))
        assertThrows(IllegalArgumentException::class.java) { walker.next(album) }
        assertEquals(MangoMusicPath.Kind.PLAY, walker.next(album.copy(title = artist.title + " / Two")).kind)
    }
    @Test fun moveUpToMusicWithoutAssumingAPrefixOrClickingAnotherFile() {
        val walker = MangoMusicPath(listOf("Ban", "Other", song.name))
        val artist = page.copy(title = "Internal Storage / Music / Band", back = "up2")
        val album = artist.copy(title = artist.title + " / Other", back = "up1")
        assertFalse(walker.startAtVisibleFolder(album.copy(title = "Internal Storage / Musicals / Band")))
        assertFalse(walker.startAtVisibleFolder(album.copy(title = "Internal Storage / Music / ..")))
        assertTrue(walker.startAtVisibleFolder(album))
        assertEquals("Band", walker.next(album).name)
        assertThrows(IllegalArgumentException::class.java) { walker.next(artist.copy(back = null)) }
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PARENT, "up2", "Music"), walker.next(artist))
        assertThrows(IllegalArgumentException::class.java) { walker.next(artist) }
        val music = page.copy(title = "Internal Storage / Music",
            rows = listOf(UiRow("7", "Ban", playable = false, browsable = true)))
        assertEquals("Ban", walker.next(music).name)
    }
    @Test fun fromAnOpenAncestorNeverClicksAnIdenticallyNamedFileInThatFolder() {
        val walker = MangoMusicPath(listOf("Band", song.name))
        val music = page.copy(title = "Internal Storage / Music",
            rows = listOf(UiRow("1", song.name, playable = true, browsable = false),
                UiRow("2", "Band", playable = false, browsable = true)))
        assertTrue(walker.startAtVisibleFolder(music))
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.FOLDER, "2", "Band"), walker.next(music))
    }
    private val restored = page.copy(
        title = "Internal Storage / Music / Band / Concert", root = "storage", back = "parent",
        rows = listOf(UiRow("9", "28. Last.flac", playable = true, browsable = false)),
        previous = "scroll-up", fingerprint = "restored")

    @Test fun launchIntoAnAlbumKeepsItsScrollPositionAndChecksTheExactRow() {
        val walker = MangoMusicPath(listOf("Band", "Concert", "28. Last.flac"))
        // nav126a observed the same Music breadcrumb for 472 ms before the reset.
        assertFalse(walker.resumeAfterLaunch(restored, "internal", 0))
        assertTrue(walker.resumeAfterLaunch(restored, "internal", 472))
        assertFalse(walker.resumeAfterLaunch(restored, "internal", 550))
        assertThrows(IllegalArgumentException::class.java) { walker.next(restored.copy(storage = "sd")) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(restored.copy(title = "Internal Storage / Music / Another")) }
        assertThrows(IllegalArgumentException::class.java) { walker.next(restored.copy(rows = restored.rows + restored.rows)) }
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PLAY, "9", "28. Last.flac"), walker.next(restored))
        assertThrows(IllegalArgumentException::class.java) { walker.next(restored) }
    }

    @Test fun resumedSiblingMustGoUpBeforeAcceptingTheSameFileName() {
        val walker = MangoMusicPath(listOf("Band", "Other", "28. Last.flac"))
        assertFalse(walker.resumeAfterLaunch(restored.copy(back = null), "internal", 500))
        assertTrue(walker.resumeAfterLaunch(restored, "internal", 500))
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.PARENT, "parent", "Band"), walker.next(restored))
        assertThrows(IllegalArgumentException::class.java) { walker.next(restored) }
    }

    @Test fun onlyASettledInternalMusicFolderCanReplaceTheStorageReset() {
        val walker = MangoMusicPath(listOf("Band", "Concert", "28. Last.flac"))
        assertFalse(walker.resumeAfterLaunch(restored, "internal", 299))
        assertFalse(walker.resumeAfterLaunch(restored, "sd", 500))
        assertFalse(walker.resumeAfterLaunch(restored.copy(storage = "sd"), "internal", 500))
        assertFalse(walker.resumeAfterLaunch(restored.copy(root = null), "internal", 500))
        assertFalse(walker.resumeAfterLaunch(restored.copy(title = "Internal Storage / Musicals / Band / Concert"), "internal", 500))
        assertFalse(walker.resumeAfterLaunch(restored.copy(title = "Internal Storage / Music / .."), "internal", 500))
        assertFalse(walker.resumeAfterLaunch(page, "internal", 500))
        assertEquals(MangoMusicPath.Step(MangoMusicPath.Kind.FOLDER, "1", "Music"), walker.next(page))
        assertFalse(walker.resumeAfterLaunch(restored, "internal", 500))
    }

    @Test fun retainedOffsetRewindsThenScansWithoutLooping() {
        val walker = MangoMusicPath(listOf(song.name))
        val partial = page.copy(rows = emptyList(), previous = "a", scroll = "b")
        assertEquals(MangoMusicPath.Kind.PREVIOUS, walker.next(partial).kind)
        assertEquals(MangoMusicPath.Kind.NEXT, walker.next(partial.copy(previous = null)).kind)
        assertThrows(IllegalArgumentException::class.java) { walker.next(partial) }
        assertThrows(IllegalArgumentException::class.java) { MangoMusicPath(listOf("..", song.name)) }
        assertThrows(IllegalArgumentException::class.java) { MangoMusicPath(listOf("File.mp3")) }
    }
}
