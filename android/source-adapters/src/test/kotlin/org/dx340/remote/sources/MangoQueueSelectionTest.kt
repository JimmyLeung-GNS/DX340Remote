package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MangoQueueSelectionTest {
    private fun row(i: Int) = MangoResume.Row(i.toLong(), "__NOW_PLAY_MUSIC__$i",
        if (i == 1 || i == 53) "Same song" else "Song $i", "Artist", "Album")
    private val rows = (1..53).map(::row)
    private val output = "a".repeat(32)
    private fun view(items: List<MangoResume.Row> = rows, epoch: String = "epoch") =
        MangoQueueSelection(epoch, items) { "content://local/$it" }
    private fun args(position: Int = 53) = JSONObject().put("mode", "mangoMediaId")
        .put("item", position.toString()).put("revision", view().revision).put("outputRevision", output)
    private fun failWith(reason: String, block: () -> Unit) {
        val issue = assertThrows(RuntimeException::class.java, block)
        assertEquals(reason, issue.message)
    }

    @Test fun currentTrackCueUsesTheSessionAndOrdinalEvenForDuplicateTitles() {
        val q = view()
        val current = MangoResume.Track(53L, " Same song ", "Artist", "Album")
        val key = MangoQueueSelection.marker("epoch", current)
        assertTrue(key!!.matches(Regex("[0-9a-f]{32}")))
        assertEquals(q.marker(52), key)
        assertNotEquals(q.marker(0), key)
        assertNull(q.marker(53))
        assertNotEquals(view(epoch = "new").marker(52), key)
        for (other in listOf(current.copy(title = "New"), current.copy(artist = "Guest"),
            current.copy(album = "Live"), current.copy(album = ""))) {
            assertNotEquals(key, MangoQueueSelection.marker("epoch", other))
        }
        for (invalid in listOf(current.copy(ordinal = 0L), current.copy(ordinal = 10001L),
            current.copy(title = " "), current.copy(artist = ""))) {
            assertNull(MangoQueueSelection.marker("epoch", invalid))
        }
        assertNull(MangoQueueSelection.marker(" ", current))
        assertNotEquals(MangoQueueSelection.marker("epoch", current.copy(artist = "A:B", album = "C")),
            MangoQueueSelection.marker("epoch", current.copy(artist = "A", album = "B:C")))
        failWith("STALE_LIBRARY") { q.target(args().put("revision", key), output) }
        failWith("INVALID_ARGUMENT") { q.target(args().put("mangoTrackKey", key), output) }
    }

    @Test fun marksOnlyPlayableRowsInTheRequestedWindow() {
        val q = view(rows.dropLast(2) + listOf(row(52).copy(artist = null), row(53)))
        val called = mutableListOf<Int>()
        val page = QueuePages.render(rows.mapIndexed { i, row ->
            QueuePages.Entry(row.id.toString(), row.title!!, q.playable(i))
        }, q.revision, JSONObject().put("offset", 50).put("revision", q.revision)) { i ->
            called.add(i)
            q.marker(i)
        }
        assertEquals(listOf(50, 52), called)
        val items = page.getJSONArray("items")
        assertEquals(q.marker(50), items.getJSONObject(0).getString("mangoTrackKey"))
        assertFalse(items.getJSONObject(1).has("mangoTrackKey"))
        assertNull(q.marker(51))
        assertEquals(q.marker(52), items.getJSONObject(2).getString("mangoTrackKey"))
        assertFalse(page.toString().contains("Artist"))
        assertNull(view(rows.reversed()).marker(0))
    }

    @Test fun usesTheSelectedOrdinalEvenForEqualTitlesAcrossPages() {
        val q = view()
        val first = q.target(args(1), output)
        val last = q.target(args(), output)
        assertEquals(first.title, last.title)
        assertEquals("__NOW_PLAY_MUSIC__0", first.mediaId)
        assertEquals("__NOW_PLAY_MUSIC__52", last.mediaId)
        assertEquals(53L, last.ordinal)
        assertEquals("Artist", last.artist)
        assertTrue(q.revision.matches(Regex("[a-f0-9]{64}")))
        assertTrue(q.playable(0))
        assertTrue(q.playable(52))
        assertFalse(q.playable(53))
    }

    @Test fun aChangeAnywhereInvalidatesTheExactChoiceEvenIfTitlesStillMatch() {
        val old = args()
        val base = rows[0]
        for (other in listOf(base.copy(id = 0), base.copy(mediaId = "new"),
            base.copy(title = "Different"), base.copy(artist = "Guest"), base.copy(album = "Live"),
            base.copy(album = null))) {
            val changed = view(listOf(other) + rows.drop(1))
            failWith("STALE_LIBRARY") { changed.target(old, output) }
        }
        for (changed in listOf(view(rows.dropLast(1)), view(rows.reversed()),
            view(epoch = "other"), MangoQueueSelection("epoch", rows) { null })) {
            failWith("STALE_LIBRARY") { changed.target(old, output) }
        }
    }

    @Test fun unplayableLinesStayVisibleWithoutBeingMappedOntoAnotherSong() {
        for (broken in listOf(rows.last().copy(title = " "), rows.last().copy(artist = null))) {
            val bad = view(rows.dropLast(1) + broken)
            assertTrue(bad.playable(0))
            assertFalse(bad.playable(52))
            failWith("UNSUPPORTED_CAPABILITY") { bad.target(args().put("revision", bad.revision), output) }
        }
        for (broken in listOf(rows.last().copy(id = 1), rows.last().copy(mediaId = "__NOW_PLAY_MUSIC__1"),
            rows.last().copy(mediaId = null), rows.last().copy(mediaId = "__ALL_MUSIC__53"))) {
            val bad = view(rows.dropLast(1) + broken)
            assertFalse(bad.playable(0))
            assertFalse(bad.playable(52))
            failWith("UNSUPPORTED_CAPABILITY") { bad.target(args(1).put("revision", bad.revision), output) }
        }
    }

    @Test fun acceptsOnlyAnExplicitSelectionWithCurrentOutputAndNoClientMediaId() {
        val q = view()
        for (bad in listOf(1, true, 1.0, "0", "+1", "01", "54", "-1", "1.0", "1 ", "1\n",
            "__NOW_PLAY_MUSIC__1", "1".repeat(256), JSONObject.NULL)) {
            failWith("INVALID_ARGUMENT") { q.target(args().put("item", bad), output) }
        }
        for (a in listOf(args().put("mode", "other"), args().put("mediaId", "__NOW_PLAY_MUSIC__52"),
            args().apply { remove("mode") })) {
            failWith("INVALID_ARGUMENT") { q.target(a, output) }
        }
        failWith("OUTPUT_CHANGED") { q.target(args(), "b".repeat(32)) }
        failWith("OUTPUT_CHANGED") { q.target(args().apply { remove("outputRevision") }, output) }
    }

    @Test fun delimitedTagsCannotMasqueradeAsTheOldEntry() {
        fun withTags(a: String?, b: String?) = view(listOf(rows[0].copy(artist = a, album = b)))
        assertNotEquals(withTags("A:B", "C").revision, withTags("A", "B:C").revision)
        assertNotEquals(withTags("A\u0000B", "C").revision, withTags("A", "B\u0000C").revision)
        assertNotEquals(withTags("artist", null).revision, withTags("artist", "null").revision)
    }

    @Test fun onlyCheckedRowsGetTheOptionalWireFlag() {
        val older = QueuePages.render(listOf(QueuePages.Entry("1", "Song")), "r", JSONObject())
        assertFalse(older.toString().contains("mangoPlayable"))
        val items = rows.mapIndexed { i, r -> QueuePages.Entry(r.id.toString(), r.title!!, i == 52) }
        val second = QueuePages.render(items, view().revision, JSONObject().put("offset", 50).put("revision", view().revision))
        assertFalse(second.getJSONArray("items").getJSONObject(0).getBoolean("mangoPlayable"))
        assertTrue(second.getJSONArray("items").getJSONObject(2).getBoolean("mangoPlayable"))
        assertFalse(second.toString().contains("__NOW_PLAY_MUSIC__"))
        assertFalse(second.toString().contains("content://"))
    }

    @Test fun limitsAndMissingItemsFailClosed() {
        val empty = view(emptyList())
        assertFalse(empty.playable(0))
        failWith("INVALID_ARGUMENT") { empty.target(args(1).put("revision", empty.revision), output) }
        failWith("QUEUE_LIMIT") { view((1..10001).map(::row)) }
        val full = view((1..10000).map(::row))
        assertTrue(full.playable(9999))
        assertEquals("__NOW_PLAY_MUSIC__9999",
            full.target(args(10000).put("revision", full.revision), output).mediaId)
    }
}
