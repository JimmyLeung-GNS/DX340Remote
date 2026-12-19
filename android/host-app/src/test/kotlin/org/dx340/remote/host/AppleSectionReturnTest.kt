package org.dx340.remote.host

import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiRow
import org.dx340.remote.sources.UiNode
import org.junit.Assert.*
import org.junit.Test

class AppleSectionReturnTest {
    private val positions = mapOf("1.0" to 2, "1.1" to 3, "1.2" to 4)
    private val first = ParsedAppleUi("Songs", List(3) { i ->
        UiRow("1.$i", "Song $i", "Artist", playable = true, browsable = false)
    }, "back", "list", false, "fingerprint", listOf("one", "two", "three"))
    private val proof = AppleSectionReturn.capture("Songs", first, positions)!!
    private val next = first.copy(previous = "list", fingerprint = "second")

    @Test fun onlyBackwardReadToAPreviouslyIdentifiedSection() {
        for (kind in listOf(null, "scroll", "browse", "play", "back", "previous")) {
            for (page in -1..3) {
                assertEquals(kind == "previous" && page == 1, proof.acceptsOrigin(kind, page, next, next))
            }
        }
        assertFalse(proof.acceptsOrigin("previous", 1, first, first))
        assertTrue(proof.matches(first, positions))
    }

    @Test fun distantSongsRequireTheSameVisibleDownloadedListBeforeReturning() {
        val issued = next.copy(identities = listOf("four", "five", "six"))
        assertTrue(proof.canReturnToSongs(3, issued, issued))
        assertTrue(proof.canReturnToSongs(28, issued, issued))
        for (page in -1..2) assertFalse(proof.canReturnToSongs(page, issued, issued))
        for (bad in listOf(
            issued.copy(title = "Album"), issued.copy(playlist = true), issued.copy(hiddenTitle = true),
            issued.copy(downloadedRoot = true), issued.copy(previous = null), issued.copy(back = null),
            issued.copy(layer = "0.1"), issued.copy(identities = issued.identities.reversed()),
            issued.copy(rows = issued.rows.reversed()), issued.copy(fingerprint = "replaced"),
            issued.copy(rows = issued.rows.map { it.copy(playable = false) }),
            issued.copy(rows = emptyList()), issued.copy(identities = emptyList())
        )) assertFalse(bad.toString(), proof.canReturnToSongs(6, issued, bad))
        assertFalse(folders().canReturnToSongs(4, issued, issued))
        assertFalse(proof.canReturnToSongs(4, issued, issued.copy(scroll = null)))
        // The last page has Previous but can have no forward control.
        val end = issued.copy(scroll = null)
        assertTrue(proof.canReturnToSongs(4, end, end))
    }

    @Test fun noGuessesAtPositionsOrActionKinds() {
        val invalid = listOf(emptyMap(), positions - "1.0", positions + ("1.1" to 2),
            positions + ("1.2" to 1), positions + ("1.0" to -1))
        for (values in invalid) {
            assertNull(AppleSectionReturn.capture("Songs", first, values))
            assertFalse(proof.matches(first, values))
        }
        assertFalse(proof.matches(first, positions.mapValues { it.value + 1 }))
        for (title in listOf("Albums", "Library", "Playlist", "Artist", null))
            assertNull(AppleSectionReturn.capture(title, first, positions))
        for (bad in listOf(first.copy(hiddenTitle = true), first.copy(playlist = true), next,
            first.copy(back = null), first.copy(scroll = null), first.copy(downloadedRoot = true),
            first.copy(identities = listOf("one", "one", "three")), first.copy(layer = "0.1"),
            first.copy(rows = first.rows.map { it.copy(playable = false) }),
            first.copy(rows = first.rows.map { it.copy(browsable = true) })))
            assertNull(AppleSectionReturn.capture("Songs", bad, positions))
    }

    @Test fun bothEndsMustAgreeIncludingAllUntappedRows() {
        for (change in listOf<(ParsedAppleUi) -> ParsedAppleUi>(
            { it.copy(title = "Other") }, { it.copy(fingerprint = "different") },
            { it.copy(hiddenTitle = true) }, { it.copy(identities = it.identities.reversed()) },
            { it.copy(rows = it.rows.reversed()) },
            { it.copy(rows = it.rows.dropLast(1) + it.rows.last().copy(subtitle = "Other artist")) },
            { it.copy(rows = it.rows.dropLast(1) + it.rows.last().copy(playable = false)) }
        )) {
            assertFalse(proof.matches(change(first), positions))
            assertFalse(proof.acceptsOrigin("previous", 1, next, change(next)))
        }
    }

    private fun folders(title: String = "Playlists"): AppleSectionReturn {
        val view = first.copy(title = title, rows = first.rows.mapIndexed { i, row ->
            row.copy(title = "Folder $i", playable = false, browsable = true, index = i)
        })
        return AppleSectionReturn.capture(title, view, emptyMap())!!
    }

    private val header = listOf(
        UiNode("1.3.0", "1.3", id = "com.apple.android.music:id/collection_header_title",
            text = "Folder 1", className = "android.widget.TextView"),
        UiNode("1.3.1", "1.3", id = "com.apple.android.music:id/collection_header_artist",
            text = "Owner", className = "android.widget.TextView", clickable = true)
    )
    private val tracks = first.copy(title = "Folder 1", playlist = true, scroll = "1")
    private val offsets = positions.mapValues { it.value - 1 }

    @Test fun distantPlaylistRequiresTheSameLiveTracksAndAnIdentifiedParent() {
        val child = folders().openChild(1, tracks, offsets, header)!!
        val later = tracks.copy(previous = "1", hiddenTitle = true, fingerprint = "later",
            identities = listOf("a", "b", "c"),
            rows = tracks.rows.mapIndexed { i, row -> row.copy(title = "Later $i") })
        for (i in listOf(-1, 0, 1, 2, 3, 8, 10000, 10001))
            assertEquals(i in 2..10000, child.canReturnToPlaylist(i, later, later))
        assertTrue(child.canReturnToPlaylist(4, later.copy(scroll = null), later.copy(scroll = null)))
        assertFalse(proof.canReturnToPlaylist(6, next, next))
        assertFalse(folders().canReturnToPlaylist(6, later, later))
        assertFalse(child.canReturnToPlaylist(5, tracks, tracks))
        for (bad in listOf(
            later.copy(title = "Other"), later.copy(playlist = false), later.copy(downloadedRoot = true),
            later.copy(collectionSize = 7), later.copy(hiddenTitle = false), later.copy(layer = "other"),
            later.copy(previous = null), later.copy(previous = "other"), later.copy(scroll = "other"),
            later.copy(back = null), later.copy(back = "other"), later.copy(identities = emptyList()),
            later.copy(identities = listOf("a", "b", "b")), later.copy(rows = emptyList(), identities = emptyList()),
            later.copy(rows = later.rows.map { it.copy(playable = false) }),
            later.copy(rows = later.rows.map { it.copy(browsable = true) })
        )) {
            assertFalse(child.canReturnToPlaylist(8, bad, bad))
            assertFalse(child.canReturnToPlaylist(8, later, bad))
        }
        for (changed in listOf(later.copy(fingerprint = "changed"), later.copy(identities = later.identities.reversed()),
            later.copy(rows = later.rows.reversed()), later.copy(scroll = null),
            later.copy(rows = later.rows.dropLast(1) + later.rows.last().copy(subtitle = "Other"))))
            assertFalse(child.canReturnToPlaylist(3, later, changed))
    }

    @Test fun onlyAFreshMatchingFolderWithAVisibleHeaderCanRestoreAChild() {
        val root = folders()
        fun open(rows: ParsedAppleUi = tracks, nodes: List<UiNode> = header) =
            root.openChild(1, rows, offsets, nodes)
        val child = open()!!
        val later = tracks.copy(previous = "1", hiddenTitle = true, fingerprint = "scrolled")
        assertTrue(child.acceptsOrigin("previous", 1, later, later))
        assertFalse(child.acceptsOrigin("play", 1, later, later))
        assertFalse(child.acceptsOrigin("previous", 1, later, later.copy(rows = later.rows.reversed())))
        assertFalse(child.acceptsOrigin("previous", 1, later.copy(title = "Other"), later.copy(title = "Other")))
        assertTrue(child.child!!.matches(open()!!.child))
        assertFalse(child.child!!.matches(null))
        assertFalse(child.child!!.matches(open(nodes = header.take(1) + header.last().copy(text = "Another owner"))?.child))
        assertFalse(child.child!!.matches(open(tracks.copy(rows = tracks.rows.reversed()))?.child))
        assertFalse(child.child!!.matches(open(tracks.copy(fingerprint = "other"))?.child))
        assertNull(child.openChild(1, tracks, offsets, header))
        assertNull(root.openChild(2, tracks, offsets, header))
        assertNull(root.openChild(1, tracks, positions, header))
        assertNull(folders("Artists").openChild(1, tracks, offsets, header))
        assertNull(open(later))
        assertNull(open(nodes = header.take(1)))
        assertNull(open(nodes = header + header.last()))
        assertNull(open(nodes = header.take(1) + header.last().copy(parent = "1.4")))
        assertNull(open(nodes = header.take(1) + header.last().copy(text = " ")))
        assertNull(open(nodes = listOf(header.first().copy(clickable = true), header.last())))
        for (bad in listOf(tracks.copy(scroll = "2"), tracks.copy(playlist = false),
            tracks.copy(hiddenTitle = true), tracks.copy(identities = listOf("one", "two", "two")),
            tracks.copy(rows = tracks.rows.map { it.copy(browsable = true) })))
            assertNull(open(bad))
    }

    @Test fun onlyThePinnedFavouritesFolderUsesTheObservedStarPadding() {
        val name = "Favourite Songs"
        val marked = name + "\u00a0\u00a0"
        fun open(index: Int = 0, title: String = name, child: String = marked, start: Int = 0): AppleSectionReturn? {
            val list = first.copy(title = "Playlists", rows = first.rows.mapIndexed { i, row ->
                row.copy(title = if (i == index) title else "Folder $i", playable = false, browsable = true, index = start + i)
            })
            val origin = AppleSectionReturn.capture("Playlists", list, emptyMap())!!
            return origin.openChild(index, tracks.copy(title = child), offsets,
                listOf(header.first().copy(text = child), header.last()))
        }
        val result = open()!!.child!!
        assertFalse(result.matches(open(child = name)?.child))
        assertNull(open(1))
        assertNull(open(start = 1))
        assertNull(open(child = name + "  "))
        assertNull(open(child = name + "\u00a0"))
        assertNull(open(title = "Mix", child = "Mix\u00a0\u00a0"))
        assertNull(open(title = "Favourite songs"))
    }

    @Test fun albumRequiresArtistAndFullTrackNumbers() {
        val root = folders("Albums")
        val album = tracks.copy(playlist = false, layer = "0.1", trackNumbers = listOf("1", "2", "3"),
            visibleAlbumFingerprint = "album", collectionSize = 18)
        fun open(view: ParsedAppleUi, artist: String = "Artist") =
            root.openChild(1, view, emptyMap(), header.take(1) +
                header.last().copy(id = "com.apple.android.music:id/artist_name", text = artist))
        val child = open(album)!!.child!!
        assertTrue(child.matches(open(album)?.child))
        assertFalse(child.matches(open(album.copy(visibleAlbumFingerprint = "other"))?.child))
        assertNull(open(album, "Other"))
        assertNull(open(album.copy(layer = null)))
        assertNull(open(album.copy(visibleAlbumFingerprint = null)))
        assertNull(open(album.copy(trackNumbers = listOf("1", null, "3"))))
        assertNull(open(album.copy(trackNumbers = listOf("1", "3", "2"))))
        assertNull(open(album.copy(trackNumbers = listOf("1", "2"))))
    }

    @Test fun onlyTopLevelFoldersOrDownloadedSongsCanBeRestored() {
        for (title in listOf("Playlists", "Artists", "Albums")) {
            val folder = first.copy(title = title,
                rows = first.rows.mapIndexed { i, row -> row.copy(playable = false, browsable = true, index = i) })
            val recovery = AppleSectionReturn.capture(title, folder, emptyMap())!!
            assertTrue(recovery.matches(folder, emptyMap()))
            assertNull(AppleSectionReturn.capture(title, first.copy(title = title), positions))
        }
    }
}
