package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class LibraryViewportTest {
    private val id = "com.apple.android.music:id/library_details_list"
    private val nodes = listOf(UiNode("0.2", "0", id, className = "androidx.recyclerview.widget.RecyclerView"),
        UiNode("0.2.0", "0.2"), UiNode("0.2.1", "0.2"), UiNode("0.2.2", "0.2"))
    @Test fun sourceRangesRequireFreshCompleteMatchingCollection() {
        val range = LibraryViewport.Range(7, id, 91, 93, 180, 101)
        assertEquals(mapOf("0.2.0" to 91, "0.2.1" to 92, "0.2.2" to 93), range.positions(nodes, 7, 100))
        assertTrue(range.positions(nodes, 8, 100).isEmpty())
        assertTrue(range.positions(nodes, 7, 102).isEmpty())
        assertTrue(range.positions(nodes.dropLast(1), 7, 100).isEmpty())
        assertTrue(range.positions(nodes.reversed(), 7, 100).isEmpty())
        for (bad in listOf(range.copy(resource = "other"), range.copy(from = -1), range.copy(to = 92),
            range.copy(count = 93), range.copy(count = Int.MAX_VALUE))) {
            assertTrue(bad.positions(nodes, 7, 100).isEmpty())
        }
    }
    @Test fun labelsBeyondDisplayTruncationMatterButMovingPathsDoNot() {
        val row = UiRow("0.1", "Name", "Band", playable = true, browsable = false)
        val key = LibraryViewport.key(row, "full title")
        assertEquals(key, LibraryViewport.key(row.copy(path = "0.9"), "full title"))
        assertNotEquals(key, LibraryViewport.key(row, "full title 2"))
        assertNotEquals(key, LibraryViewport.key(row.copy(playable = false), "full title"))
        assertNotEquals(LibraryViewport.key(row.copy(title = "a", subtitle = "bc")),
            LibraryViewport.key(row.copy(title = "ab", subtitle = "c")))
    }
}
