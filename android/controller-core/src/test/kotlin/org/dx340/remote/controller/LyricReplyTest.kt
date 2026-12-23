package org.dx340.remote.controller

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class LyricReplyTest {
    @Test fun onlyACleanErrorMayTriggerLocalFallback() {
        val key = "7".repeat(64)
        val other = "3".repeat(64)
        fun miss() = JSONObject().put("code", "LYRICS_UNAVAILABLE")
        val file = JSONObject().put("key", key).put("format", "music-lrc")
        assertSame(file, lyricReply("RESULT", file, key))
        assertEquals("LYRICS_UNAVAILABLE", lyricReply("ERROR", miss(), key).getString("code"))
        for ((type, data) in listOf(
            "RESULT" to miss(), "RESULT" to miss().put("key", key),
            "ERROR" to miss().put("key", key), "ERROR" to miss().put("text", "stale"),
            "ERROR" to file, "STATE_CHANGED" to file, "RESULT" to JSONObject(),
            "RESULT" to JSONObject().put("key", other), "ERROR" to JSONObject().put("code", true)
        )) {
            val rejected = lyricReply(type, data, key)
            assertEquals(1, rejected.length())
            assertEquals("EXPIRED_ITEM", rejected.getString("code"))
        }
    }
}
