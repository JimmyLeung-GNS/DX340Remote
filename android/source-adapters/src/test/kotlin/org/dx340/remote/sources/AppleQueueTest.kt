package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class AppleQueueTest {
    private val rows = List(7) { AppleQueue.Row(it.toLong(), "id$it", null, "Song $it", "Artist", "Album") }
    private fun revision(list: List<AppleQueue.Row>) = AppleQueue.revision("a", list.size, list::get)

    @Test fun shorteningAndRenumberingInvalidatesOldZeroBasedRows() {
        val queue = AppleQueue()
        val after = rows.drop(2).mapIndexed { i, row -> row.copy(id = i.toLong()) }
        assertTrue(queue.observe("a", 7, rows::get))
        assertEquals(revision(rows), queue.current("a"))
        assertFalse(queue.observe("a", 7, rows::get))
        assertTrue(queue.observe("a", 5, after::get))
        assertNotEquals(revision(rows), queue.current("a"))
        assertEquals(revision(after), queue.current("a"))
        assertTrue(queue.current("a")!!.matches(Regex("[0-9a-f]{64}")))
        assertNull(queue.current("other"))
    }

    @Test fun changedDescriptionsAndReorderingCannotReuseARevision() {
        val first = rows.first()
        for (changed in listOf(first.copy(id = 42), first.copy(mediaId = "new"), first.copy(uri = "null"),
            first.copy(title = "Song 0 "), first.copy(artist = "Copy"), first.copy(album = "Another"))) {
            assertNotEquals(revision(rows), revision(listOf(changed) + rows.drop(1)))
        }
        assertNotEquals(revision(rows), revision(rows.reversed()))
        assertNotEquals(revision(rows), AppleQueue.revision("b", rows.size, rows::get))
        assertNotEquals(revision(listOf(first.copy(title = "A:B", artist = "C"))),
            revision(listOf(first.copy(title = "A", artist = "B:C"))))
    }

    @Test fun unavailableQueueIsNotAnEmptyQueueOrAReasonToKeepOldRows() {
        val queue = AppleQueue()
        assertTrue(queue.observe("a", 0) { error("empty") })
        assertNotNull(queue.current("a"))
        assertTrue(queue.observe("a", null) { error("missing") })
        assertNull(queue.current("a"))
        queue.observe("a", 7, rows::get)
        assertTrue(queue.observe("a", QueuePages.MAX_ITEMS + 1) { error("too many") })
        assertNull(queue.current("a"))
        assertThrows(IllegalArgumentException::class.java) { AppleQueue.revision("a", -1, rows::get) }
    }

    @Test fun delayedCallbackCannotRepublishOldQueueAndStateReadsDoNotReadRows() {
        val guard = SourceCallbackGuard()
        val old = guard.replace("apple")
        val active = guard.replace("apple")
        val queue = AppleQueue()
        var reads = 0
        guard.queueChanged(active, true) { queue.observe("a", 7) { reads++; rows[it] } }
        guard.queueChanged(old, false) { queue.observe("a", null, rows::get) }
        val expected = revision(rows)
        repeat(100) { assertEquals(expected, queue.current("a")) }
        assertEquals(7, reads)
    }
}
