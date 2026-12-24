package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class ApplePreviewBudgetTest {
    @Test fun returnFromThePlayerUsesOnlyTheNegotiatedExtraTime() {
        fun skip(ms: Long, extended: Boolean) =
            ApplePreviewBudget.skipAfterNavigation(ms, returning = true, gridReturn = extended, search = false)
        assertFalse(skip(4199, false))
        assertTrue(skip(4200, false))
        // Real offline DX340 return with a selected but empty lyrics panel.
        assertTrue(skip(5439, false))
        assertFalse(skip(5439, true))
        assertFalse(skip(12199, true))
        assertTrue(skip(12200, true))
        assertTrue(skip(14000, true))
    }

    @Test fun ordinaryPagesAndSongSearchKeepTheirExistingLimits() {
        fun skip(ms: Long, search: Boolean, returning: Boolean = false) =
            ApplePreviewBudget.skipAfterNavigation(ms, returning, gridReturn = true, search = search)
        assertFalse(skip(5900, false))
        assertFalse(skip(5899, true))
        assertTrue(skip(5900, true))
        assertFalse(skip(4199, true, returning = true))
        assertTrue(skip(4200, true, returning = true))
    }

    @Test fun denseSongsAndMixedHeadersProtectEveryColdRow() {
        for (count in 1..10) for (header in listOf(false, true)) {
            val budget = ApplePreviewBudget(4800, count, header)
            val slots = count + if (header) (7 - count).coerceIn(0, 2) else 0
            val share = maxOf(10_500, 1_500 * count) / slots
            repeat(count) { index ->
                val top = header && index == 0
                val cap = if (top) share * (slots - count + 1) else share
                val image = "A".repeat(cap - 152) + "/"
                assertTrue(budget.fitsImage(image, top))
                assertFalse(budget.fitsImage(image + "A", top))
                assertTrue(budget.reserve(image, top))
            }
            assertTrue(budget.full)
        }
    }

    @Test fun tenSmallAndroidJpegsFitAfterBase64AndSlashEscaping() {
        val budget = ApplePreviewBudget(2_248, 10)
        // A 16 px patterned image measured 872 bytes and 13 escaped slashes.
        val encoded = "A".repeat(1151) + "/".repeat(13)
        repeat(10) { assertTrue(budget.reserve(encoded)) }
        assertFalse(budget.fitsImage("A".repeat(1_351)))
        val nearLimit = ApplePreviewBudget(49_660, 10)
        assertTrue(nearLimit.reserve(encoded))
        assertFalse(nearLimit.reserve(""))
    }

    @Test fun coldAlbumPageHasRoomForTheLastCover() {
        val budget = ApplePreviewBudget(2_240, 4)
        assertFalse(budget.fitsImage("A".repeat(2768)))
        val exactly = "A".repeat(2473) + "/"
        assertTrue(budget.fitsImage(exactly))
        assertFalse(budget.fitsImage(exactly + "A"))
        repeat(4) { assertTrue(budget.reserve(exactly)) }
        assertTrue(budget.full)
        assertFalse(budget.reserve(""))
    }

    @Test fun knownCoversNeverChangeTheEncodingLimit() {
        val budget = ApplePreviewBudget(900, 4)
        val large = "A".repeat(2640)
        assertFalse(budget.fitsImage(large))
        repeat(3) { assertTrue(budget.reserve("")) }
        assertFalse(budget.fitsImage(large))
        assertFalse(budget.reserve(large))
        assertTrue(budget.reserve("A".repeat(2240)))
    }

    @Test fun mixedLayoutRetainsHeaderSpaceAndAccountsForEscaping() {
        val budget = ApplePreviewBudget(47_700, 0)
        assertTrue(budget.fitsImage("A".repeat(3100)))
        assertFalse(budget.reserve("/".repeat(1600)))
        assertTrue(budget.reserve("A".repeat(3000)))
        assertTrue(budget.reserve(""))
        assertTrue(budget.full)
        assertFalse(ApplePreviewBudget(51_000, 1).reserve(""))
    }
}
