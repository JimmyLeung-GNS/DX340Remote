package org.dx340.remote.protocol

import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test

class PlayerStateCheckTest {
    private val check = PlayerStateCheck()

    @Test fun readsOnlyRecoverSilentApprovedIdleLinks() {
        val cases = JSONArray(javaClass.getResource("/player-state-check.json")!!.readText())
        for (index in 0 until cases.length()) {
            val fixture = cases.getJSONObject(index)
            check.begin("read")
            if (fixture.getBoolean("ack")) check.acknowledged("read")
            val updates = fixture.getJSONArray("updates")
            repeat(updates.length()) { check.heardFromPlayer(updates.getBoolean(it)) }
            assertEquals(fixture.getString("name"), fixture.getString("outcome"),
                check.expired("read", fixture.getBoolean("approved"), fixture.getBoolean("pending")).name.lowercase())
            assertFalse(check.waiting)
            assertEquals(PlayerStateCheck.Outcome.NO_CHANGE, check.expired("read", true, false))
        }
    }

    @Test fun onlyASilentOutstandingReadCanUseTheShortWriteDeadline() {
        assertFalse(check.stalledWrite("read", true, false))
        check.begin("read")
        assertFalse(check.stalledWrite("old", true, false))
        assertFalse(check.stalledWrite("read", true, true))
        assertFalse(check.stalledWrite("read", false, false))
        assertTrue(check.stalledWrite("read", true, false))
        check.acknowledged("read")
        assertFalse(check.stalledWrite("read", true, false))
        assertEquals(PlayerStateCheck.Outcome.RECOVER, check.expired("read", true, false))
    }

    @Test fun repliesReplacementAndCancellationPreventEarlyWriteTimeout() {
        for (stateUpdate in listOf(true, false)) {
            check.begin("before")
            check.heardFromPlayer(stateUpdate)
            assertFalse(check.stalledWrite("before", true, false))
            check.clear()
            check.begin("new")
            assertFalse(check.stalledWrite("before", true, false))
            assertTrue(check.stalledWrite("new", true, false))
            check.clear("new")
            assertFalse(check.stalledWrite("new", true, false))
        }
    }

    @Test fun lateCleanupOrAckCannotAffectANewRefresh() {
        check.begin("old"); check.acknowledged("old")
        check.clear()
        check.begin("fresh")
        check.clear("old"); check.acknowledged("old")
        assertEquals(PlayerStateCheck.Outcome.NO_CHANGE, check.expired("old", true, false))
        assertTrue(check.waiting)
        assertEquals(PlayerStateCheck.Outcome.INCONCLUSIVE, check.expired("fresh", true, false))
    }

    @Test fun matchedResultLossAndCancellationRetireTheOldCheck() {
        for (key in listOf("read", null)) {
            check.begin("read")
            check.acknowledged("read")
            check.clear(key)
            assertFalse(check.waiting)
            assertEquals(PlayerStateCheck.Outcome.NO_CHANGE, check.expired("read", true, false))
        }
    }

    @Test fun duplicateRefreshCannotReplaceTheActiveDeadline() {
        check.begin("first")
        check.acknowledged("first")
        check.begin("next")
        assertEquals(PlayerStateCheck.Outcome.RECOVER, check.expired("first", true, false))
    }
}
