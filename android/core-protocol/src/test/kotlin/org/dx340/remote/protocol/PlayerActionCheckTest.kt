package org.dx340.remote.protocol

import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test

class PlayerActionCheckTest {
    @Test fun sharedDeliveryAndTimeoutDecisions() {
        val cases = JSONArray(javaClass.getResource("/player-action-check.json")!!.readText())
        repeat(cases.length()) { i ->
            val row = cases.getJSONObject(i)
            val check = PlayerActionCheck()
            check.begin("action", row.getString("op"))
            when (row.optString("event")) {
                "ack", "accepted" -> check.delivered("action")
                "wrong-id" -> check.delivered("previous")
                "finished" -> check.finish("action")
                "cleared" -> check.clear()
            }
            val result = check.expired("action", !row.optBoolean("cancel"), row.optBoolean("readPending"))
            assertEquals(row.getString("name"), row.getString("next"), result.name.lowercase())
            check.delivered("action")
            assertEquals(PlayerActionCheck.Next.NONE, check.expired("action", true, false))
        }
    }

    @Test fun aDelayedReplyOrAnEarlierStateCannotRearmVolume() {
        val check = PlayerActionCheck()
        check.requireLevel()
        assertTrue(check.waitingForLevel)
        check.observedState()
        assertFalse(check.waitingForLevel)
        check.begin("first", "ADJUST_VOLUME")
        check.delivered("first")
        check.observedState()
        assertTrue(check.waitingForLevel)
        assertEquals(PlayerActionCheck.Next.READ, check.expired("first", true, false))
        assertTrue(check.waitingForLevel)
        check.observedState()
        assertFalse(check.waitingForLevel)
        check.begin("next", "ADJUST_VOLUME")
        check.finish("first")
        check.observedState()
        assertTrue(check.waitingForLevel)
        check.finish("next")
        assertTrue(check.waitingForLevel)
        check.observedState()
        assertFalse(check.waitingForLevel)
        check.begin("lost", "ADJUST_VOLUME")
        check.clear()
        assertFalse(check.waitingForLevel)
        assertEquals(PlayerActionCheck.Next.NONE, check.expired("lost", true, false))
    }
}
