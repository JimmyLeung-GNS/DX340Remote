package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class ApplePreviewBudgetTest {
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
