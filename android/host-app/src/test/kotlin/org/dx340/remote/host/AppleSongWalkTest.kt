package org.dx340.remote.host

import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiRow
import org.junit.Assert.*
import org.junit.Test

class AppleSongWalkTest {
    private val positions = mapOf("r1" to 5, "r2" to 6, "r3" to 7)
    private val page = ParsedAppleUi("Songs", (1..3).map {
        UiRow("r$it", "Song", "Artist", true, false)
    }, "back", "list", false, "frame", listOf("one", "two", "two"), previous = "list")

    @Test fun onlyCanonicalReadTargets() {
        val p = AppleSongWalk.PREFIX
        assertEquals(0, AppleSongWalk.target(p + "0"))
        assertEquals(999999, AppleSongWalk.target(p + "999999"))
        for (s in listOf("", "1", "ui:first-songs", "ui:current", "ui:page:scroll") +
            listOf("01", "-1", "+5", " 1", "1 ", "1:play", "", "1000000", "9".repeat(100), "３").map { p + it })
            assertNull(s, AppleSongWalk.target(s))
    }

    @Test fun fullLabelsAndPositionsDistinguishRepeatedTracks() {
        val rows = AppleSongWalk.rows(page, positions, 1)!!
        assertEquals(listOf(5, 6, 7), rows.map { it.position })
        assertNotEquals(rows[0].key, rows[1].key)
        assertEquals(rows[1].key, rows[2].key)
        assertNotEquals(rows[1], rows[2])
        assertEquals(rows, AppleSongWalk.rows(page.copy(previous = null), positions, 0))
        assertEquals(rows, AppleSongWalk.rows(page.copy(rows = page.rows.map {
            it.copy(index = positions.getValue(it.path))
        }), emptyMap(), 1))
    }

    @Test fun invalidOrUnpositionedViewsCannotParticipate() {
        for (bad in listOf(
            page.copy(title = "Albums"), page.copy(playlist = true), page.copy(downloadedRoot = true),
            page.copy(hiddenTitle = true), page.copy(layer = "album"), page.copy(scroll = null),
            page.copy(previous = null), page.copy(previous = "other"), page.copy(back = null),
            page.copy(identities = listOf("one")), page.copy(rows = emptyList(), identities = emptyList()),
            page.copy(rows = page.rows.map { it.copy(title = " ") }),
            page.copy(rows = page.rows.map { it.copy(playable = false) }),
            page.copy(rows = page.rows.map { it.copy(browsable = true) })
        )) assertNull(AppleSongWalk.rows(bad, positions, 1))
        for (n in listOf(-1, 0, 10001)) assertNull(AppleSongWalk.rows(page, positions, n))
        for (bad in listOf(positions - "r1", positions + ("r3" to 1000000), positions + ("r2" to 5),
            positions + ("r1" to -1), positions + ("r1" to 7))) assertNull(AppleSongWalk.rows(page, bad, 1))
    }

    @Test fun overlapMustAgreeAndScrollCannotPassTheTarget() {
        fun view(vararg positions: Int) = positions.map { AppleSongWalk.Row(it, "key$it") }
        val initial = view(2, 3, 4)
        assertTrue(AppleSongWalk.advanced(initial, view(3, 4, 5), 5))
        assertTrue(AppleSongWalk.advanced(initial, view(5, 6, 7), 8))
        assertTrue(AppleSongWalk.advanced(initial, view(4, 5, 6), 5))
        for (bad in listOf(initial, emptyList(), view(1, 2, 3, 4, 5), view(3, 5, 6), view(6, 7, 8),
            view(4, 6, 7), listOf(AppleSongWalk.Row(4, "other")) + view(5, 6)))
            assertFalse(AppleSongWalk.advanced(initial, bad, 5))
        assertFalse(AppleSongWalk.advanced(initial, view(4, 5, 6), 4))
    }

    @Test fun schedulingNeverShortensTheTwoSampleCheck() {
        val samples = AppleSongWalk.Settling()
        assertEquals(150L, samples.delayMs(100, 10))
        assertFalse(samples.ready(page, positions, 100))
        assertEquals(450L, samples.delayMs(100, -1))
        assertEquals(260L, samples.delayMs(100, 190))
        assertEquals(200L, samples.delayMs(100, 670))
        assertFalse(samples.ready(page, positions, 540))
        assertEquals(20L, samples.delayMs(540, 90))
        assertFalse(samples.ready(page, positions, 549))
        assertTrue(samples.ready(page, positions, 550))
    }

    @Test fun changedRowsOffsetsOrInterruptedReadRestartTheInterval() {
        val samples = AppleSongWalk.Settling()
        val moved = positions.mapValues { it.value + 30 }
        val changed = page.copy(identities = listOf("one", "one", "two"))
        assertFalse(samples.ready(page, positions, 200))
        assertFalse(samples.ready(page, moved, 700))
        assertFalse(samples.ready(changed, moved, 1200))
        assertFalse(samples.ready(changed, moved, 1600))
        samples.reset()
        assertFalse(samples.ready(changed, moved, 2000))
        assertFalse(samples.ready(changed, moved, 1999))
        assertFalse(samples.ready(changed, moved, 2448))
        assertTrue(samples.ready(changed, moved, 2449))
    }

    @Test fun threeScreensAtMostAndRoomForTheLastRead() {
        assertTrue(AppleSongWalk.more(1, 1, 30, 40, 0))
        assertTrue(AppleSongWalk.more(9999, 2, 30, 31, 3599))
        assertFalse(AppleSongWalk.more(3, 3, 30, 40, 3000))
        assertFalse(AppleSongWalk.more(2, 2, 30, 40, 3600))
        assertFalse(AppleSongWalk.more(2, 2, 30, 30, 3000))
        assertFalse(AppleSongWalk.more(2, 2, 30, 29, 3000))
        assertFalse(AppleSongWalk.more(10000, 1, 30, 40, 1000))
    }
}
