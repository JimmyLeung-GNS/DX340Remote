package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class AppleSessionStartTest {
    private val start = AppleSessionStart()
    private fun interrupted(parent: String? = "apple-downloads:Playlists", page: Int = 0, revision: String? = null,
                            before: String = "idle", after: String = "live") =
        start.interrupted(parent, page, revision, before, after, 5, 2400)

    @Test fun onlyANewFirstSessionInterruptsSectionOpening() {
        assertFalse(interrupted())
        for (section in listOf("Playlists", "Albums", "Artists", "Songs")) {
            start.attached("idle", "live", false)
            assertTrue(interrupted("apple-downloads:$section"))
            assertFalse(interrupted("apple-downloads:$section"))
        }
        start.attached("live", "new", true)
        assertFalse(interrupted())
        assertFalse(interrupted(before = "live", after = "new"))
    }
    private fun take(parent: String? = "apple-downloads:Playlists", page: Int = 0, revision: String? = null,
                     epoch: String = "live", generation: Long = 5, now: Long = 2700) =
        start.takeOpening(parent, page, revision, epoch, generation, now)

    @Test fun onlyOneImmediateMatchingReadCanSettleTheWindow() {
        assertFalse(take())
        for (valid in listOf(2400L, 2700L, 6400L)) {
            start.attached("idle", "live", false)
            assertTrue(interrupted())
            assertTrue(take(now = valid))
            assertFalse(take(now = valid))
        }
    }

    @Test fun interveningReadOrSessionChangeRetiresTheOpportunity() {
        for (attempt in listOf<() -> Boolean>(
            { take("apple-downloads:Albums") }, { take(null) }, { take("ui:control") }, { take(page = 1) },
            { take(epoch = "new") }, { take(generation = 6) }, { take(revision = "old") },
            { take(now = 2399) }, { take(now = 6401) },
            { start.attached("live", "new", true); take() })) {
            start.attached("idle", "live", false)
            assertTrue(interrupted())
            assertFalse(attempt())
            assertFalse(take())
        }
    }

    @Test fun onlyTheFirstSleepAfterAnInterruptedStartupNeedsAPageCheck() {
        start.attached("idle", "live", false)
        assertFalse(start.needsPageCheck("live", true))
        assertFalse(interrupted(page = 1))
        assertFalse(start.needsPageCheck("live", true))
        assertTrue(interrupted())
        assertFalse(start.needsPageCheck("live", false))
        assertFalse(start.needsPageCheck("other", true))
        assertTrue(start.needsPageCheck("live", true))
        start.readAfterWake("other")
        assertTrue(start.needsPageCheck("live", true))
        start.readAfterWake("live")
        assertFalse(start.needsPageCheck("live", true))
    }

    @Test fun replacingTheControllerForgetsThePendingCheck() {
        start.attached("idle", "live", false)
        assertTrue(interrupted())
        start.attached("live", "other", true)
        assertFalse(start.needsPageCheck("live", true))
        assertFalse(start.needsPageCheck("other", true))
    }

    @Test fun noReopenForOtherEpochsOrItemReads() {
        start.attached("idle", "live", false)
        for (parent in listOf(null, "ui:track", "music:root", "apple-downloads:Store", "apple-downloads:Songs:"))
            assertFalse(interrupted(parent))
        assertFalse(interrupted(page = 1))
        assertFalse(interrupted(revision = "old"))
        assertFalse(interrupted(before = "different"))
        assertFalse(interrupted(after = "storage"))
        start.attached("same", "same", false)
        assertFalse(interrupted(before = "same", after = "same"))
    }
}
