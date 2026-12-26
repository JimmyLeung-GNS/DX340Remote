package org.dx340.remote.sources

import org.dx340.remote.protocol.AuthorizationSession
import org.junit.Assert.*
import org.junit.Test

class MusicLyricVersionsTest {
    private val song = MusicLyrics.Song("session", "Test", "Band", "Live", 25000, 7, 4)
    private val binding = MusicLyrics.Binding(null, song, "a".repeat(64))
    private val controller = AuthorizationSession().authorize("phone")
    private val versions = MusicLyricVersions()
    private fun folders(vararg names: String) = MusicCatalog.Listing(names.map { MusicCatalog.Entry(it, true, 0, 0) })
    private fun tracks(vararg names: String) = MusicCatalog.Listing(
        names.map { MusicCatalog.Entry(it, false, 20, 8) },
        names.map { it.substringBeforeLast('.') + ".lrc" }.toSet())
    private fun listing(path: List<String>) = when (path) {
        emptyList<String>() -> folders("Band", "Other")
        listOf("Band") -> folders("Band - 2026 - Festival", "Band - 2025 - Live", "Hidden")
        listOf("Band", "Band - 2026 - Festival") -> folders("Disc 1")
        listOf("Band", "Band - 2025 - Live") -> tracks("04. Test.flac", "Test (Reprise).wav", "Test.m4a")
        listOf("Band", "Band - 2026 - Festival", "Disc 1") -> tracks("09. Test.wav")
        listOf("Band", "Hidden") -> MusicCatalog.Listing(listOf(MusicCatalog.Entry("Test.flac",false,20,8)))
        else -> error("unexpected directory")
    }

    @Test fun separateArtistLookupListsOnlySameTitleWithASiblingAndDoesNotGuess() {
        val choices = MusicLyricVersions.find(song, ::listing)
        assertFalse(choices.limited)
        assertEquals(listOf("04. Test.flac", "09. Test.wav"), choices.files.map { it.entry.name })
        val page = versions.offer(controller, binding, 100, choices)
        assertEquals("music-versions", page.getString("format"))
        assertFalse(page.has("text"))
        val items = page.getJSONArray("items")
        assertEquals(2, items.length())
        assertEquals("Disc 1", items.getJSONObject(1).getString("disc"))
        for (i in 0..1) {
            val entry = items.getJSONObject(i)
            assertEquals(setOf("id", "album", "disc", "name"),entry.keySet())
            assertEquals(choices.files[i], versions.selected(controller, binding, entry.getString("id"), 500))
        }
        assertFalse(page.toString().contains("primary:"))
        assertFalse(page.toString().contains(".lrc"))
    }

    @Test fun onlyMangoOffersAFileWithMissingOrSubstitutedPunctuation() {
        for ((title, spelling) in listOf("One</Two" to "OneTwo", "One: Two" to "One Two",
            "One?" to "One？", "One?" to "One", "Part \"A\"" to "Part ”A”")) {
            val track = song.copy(title = title)
            fun read(mango: Boolean) = MusicLyricVersions.find(track, { false }, mango) { path ->
                when (path) {
                    emptyList<String>() -> folders("Band", "Other")
                    listOf("Band") -> folders("Tour")
                    listOf("Band", "Tour") -> tracks("04. $spelling.wav", "04. $spelling (Reprise).flac")
                    else -> error("must not leave the artist")
                }
            }
            val matches = read(true)
            assertFalse(matches.limited)
            assertEquals("04. $spelling.wav", matches.files.single().entry.name)
            assertTrue(read(false).files.isEmpty())
        }
        for (unsafe in listOf("/root", "../Test", "a/../b", "a\\b", "Test//Two", "Test/")) {
            assertTrue(MusicLyricVersions.find(song.copy(title = unsafe), { false }, true) {
                error("invalid title")
            }.files.isEmpty())
        }
    }

    @Test fun longMultibyteLabelsStayWithinOneReplyAndDoNotOfferHiddenHandles() {
        val long = "漢".repeat(255)
        val cards = List(24) { MusicCatalog.File(listOf("Band", long, long),
            MusicCatalog.Entry("漢".repeat(250) + ".flac",false,10,12), "session") }
        val page = versions.offer(controller, binding, 100, MusicLyricVersions.Matches(cards,false))
        assertTrue(page.getBoolean("limited"))
        assertTrue(page.getJSONArray("items").length() in 1..23)
        assertTrue(page.toString().toByteArray().size <= 32_768)
    }

    @Test fun offersAreIndependentAndCannotCrossConnections() {
        val peer = AuthorizationSession().authorize("tablet")
        val matches = MusicLyricVersions.find(song, ::listing)
        fun offer(owner: AuthorizationSession.Lease) = versions.offer(owner, binding, 100, matches)
            .getJSONArray("items").getJSONObject(0).getString("id")
        val a = offer(controller)
        val b = offer(peer)
        assertNull(versions.selected(peer, binding, a, 101))
        assertNull(versions.selected(controller, binding, b, 101))
        assertNotNull(versions.selected(controller, binding, a, 101))
        versions.clear(controller)
        assertNull(versions.selected(controller, binding, a, 101))
        assertNotNull(versions.selected(peer, binding, b, 101))
        versions.observe("changed")
        assertNull(versions.selected(peer, binding, b, 101))
    }

    @Test fun sameControllerAfterReconnectAndOldSongChoicesAreRejected() {
        fun offer() = versions.offer(controller, binding, 100, MusicLyricVersions.find(song, ::listing))
            .getJSONArray("items").getJSONObject(0).getString("id")
        val first = offer()
        assertTrue(MusicLyricVersions.validRequest(first))
        assertTrue(MusicLyricVersions.validRequest("list"))
        for (bad in listOf("choose", "", "03. Test", "../a.lrc", "a".repeat(33), "F".repeat(32)))
            assertFalse(MusicLyricVersions.validRequest(bad))
        assertNull(versions.selected(AuthorizationSession().authorize("phone"), binding, first, 101))
        assertNull(versions.selected(controller, binding.copy(song = song.copy(item = 9)), first, 101))
        assertNull(versions.selected(controller, binding, "b".repeat(32), 101))
        assertNotNull(versions.selected(controller, binding, first, 300099))
        assertNull(versions.selected(controller, binding, first, 300100))
        val second = offer()
        assertNotEquals(second, first)
        assertNull(versions.selected(controller, binding, first, 105))
        versions.observe(binding.key)
        assertNotNull(versions.selected(controller, binding, second, 105))
        versions.observe("b".repeat(64))
        versions.observe(binding.key)
        assertNull(versions.selected(controller, binding, second, 106))
        val last = offer()
        versions.clear()
        assertNull(versions.selected(controller, binding, last, 107))
    }

    @Test fun tooManyVersionsOrDirectoriesAreBoundedAndClearlyMarked() {
        var reads = 0
        val many = MusicLyricVersions.find(song) { p ->
            reads++
            when (p.size) {
                0 -> folders("Band")
                1 -> folders(*Array(70) { "Album $it" })
                else -> tracks("Test.flac")
            }
        }
        assertTrue(many.limited)
        assertEquals(24, many.files.size)
        assertTrue(reads <= 34)
        reads = 0
        val empty = MusicLyricVersions.find(song) { p ->
            reads++
            when(p.size) {
                0 -> folders("Band")
                1 -> folders(*Array(100) { "Album $it" })
                else -> tracks("Different.wav")
            }
        }
        assertEquals(34, reads)
        assertTrue(empty.limited)
        assertTrue(empty.files.isEmpty())
        val deep = MusicLyricVersions.find(song) { p ->
            when(p.size) {
                0 -> folders("Band")
                1 -> folders("Disc")
                2 -> folders("Sub")
                3 -> folders("Below")
                else -> error("depth")
            }
        }
        assertTrue(deep.limited)
        val huge = MusicLyricVersions.find(song) { p ->
            when(p.size) {
                0 -> folders("Band")
                1 -> folders("Test")
                2 -> tracks(*Array(4100) { "Other $it.flac" })
                else -> error("unexpected")
            }
        }
        assertTrue(huge.limited)
    }

    @Test fun likelyConcertAndItsDiscAreVisitedBeforeTheFolderAndFileLimits() {
        val live = song.copy(album = "Band North Star Winter ２024")
        val likely = "Band - 2024 - North Star TOUR Winter 2024"
        val exact = "Band North Star Winter ２024"
        val visits = mutableListOf<String>()
        fun scan(path: List<String>): MusicCatalog.Listing {
            if (path.isEmpty()) return folders("Band")
            if (path.size == 1) return folders(*Array(70) { "A $it" }, likely, exact, "Band - 2026 - North Star")
            visits += path.last()
            if (path.last() == likely) return folders("Disc 2")
            return tracks("01. Test.flac")
        }
        val choices = MusicLyricVersions.find(live, ::scan)
        assertTrue(choices.limited)
        assertEquals(24, choices.files.size)
        assertEquals(listOf(exact, likely, "Disc 2"), visits.take(3))
        assertEquals(listOf(exact, likely, "Band - 2026 - North Star"), choices.files.take(3).map { it.parent[1] })
        assertEquals("Disc 2", choices.files[1].parent[2])
        assertTrue(visits.size <= 32)
        // Similar words alone never pick a recording on the user's behalf.
        assertNull(MusicLyrics.find(live) { path ->
            when (path.size) {
                0 -> folders("Band")
                1 -> folders(likely)
                else -> error("must not inspect a near match automatically")
            }
        })
    }

    @Test fun slowStorageReturnsVerifiedChoicesAndFlagsAnIncompleteSearch() {
        val visits = mutableListOf<List<String>>()
        val partial = MusicLyricVersions.find(song, { visits.size >= 3 }) { path ->
            visits += path
            listing(path)
        }
        assertEquals(listOf("Band", "Band - 2025 - Live"), visits.last())
        assertEquals(3, visits.size)
        assertTrue(partial.limited)
        assertEquals("04. Test.flac", partial.files.single().entry.name)
        val page = versions.offer(controller, binding, 100, partial)
        assertTrue(page.getBoolean("limited"))
        val item = page.getJSONArray("items").getJSONObject(0)
        assertEquals(partial.files.single(), versions.selected(controller, binding, item.getString("id"), 101))
    }

    @Test fun searchDeadlineBeforeAlbumsDoesNotPretendThereWereNoMatchingRecordings() {
        val partial = MusicLyricVersions.find(song, { true }) { path ->
            assertTrue(path.isEmpty())
            listing(path)
        }
        assertTrue(partial.limited)
        assertTrue(partial.files.isEmpty())
    }

    @Test fun lastCompletedFolderDoesNotMarkACompleteSearchAsPartial() {
        var finished = false
        val all = MusicLyricVersions.find(song, { finished }) { path ->
            if (path.lastOrNull() == "Disc 1") finished = true
            listing(path)
        }
        assertTrue(finished)
        assertFalse(all.limited)
        assertEquals(2, all.files.size)
    }

    @Test fun missingAlbumAllowsUserChoiceButNeverAnAutomaticMatch() {
        val noAlbum = song.copy(album = "")
        assertNotNull(MusicLyrics.lookupKey("mango", noAlbum))
        assertNotNull(MusicLyrics.lookupKey("apple", noAlbum))
        assertNull(MusicLyrics.find(noAlbum) { error("automatic scan") })
        assertEquals(2, MusicLyricVersions.find(noAlbum, ::listing).files.size)
        assertNull(MusicLyrics.lookupKey("mango", noAlbum.copy(artist = "")))
        assertTrue(MusicLyricVersions.find(noAlbum.copy(duration = 0)) { error("invalid duration") }.files.isEmpty())
    }

    @Test fun noArtistGuessingOrUnboundedQueries() {
        for (artist in listOf("", "..", "a/b", "a\\b", ".hidden"))
            assertTrue(MusicLyricVersions.find(song.copy(artist=artist)) { error("invalid artist") }.files.isEmpty())
        for (dirs in listOf(folders("BAND","band"), folders("Another artist"))) {
            val result = MusicLyricVersions.find(song) { p -> assertTrue(p.isEmpty()); dirs }
            assertTrue(result.files.isEmpty())
            assertFalse(result.limited)
        }
    }
}
