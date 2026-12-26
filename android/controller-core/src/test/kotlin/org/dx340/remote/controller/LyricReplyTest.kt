package org.dx340.remote.controller

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class LyricReplyTest {
    @Test fun onlyExpandACompleteLocalFileForTheRequestedVersion() {
        val fixture = JSONObject(requireNotNull(javaClass.getResourceAsStream("/music-lyrics-zlib.json"))
            .bufferedReader().use { it.readText() })
        val key = "1".repeat(64)
        val version = "a".repeat(32)
        fun file() = JSONObject().put("format", "music-lrc-zlib").put("key", key)
            .put("zlib", fixture.getString("encoded")).put("excerpt", false)
        fun result(data: JSONObject, choice: String? = null) = lyricReply("RESULT", data, key, true, choice)
        val plain = result(file())
        assertEquals(4, plain.length())
        assertEquals("music-lrc", plain.getString("format"))
        assertEquals(fixture.getString("text"), plain.getString("text"))
        assertEquals(version, result(file().put("version", version), version).getString("version"))
        assertEquals("EXPIRED_ITEM", result(file().put("key", "0".repeat(64))).getString("code"))
        for (bad in listOf(lyricReply("RESULT", file(), key), result(file(), "list"),
            result(file().put("version", version)), result(file(), version),
            result(file().put("version", "b".repeat(32)), version),
            result(file().put("excerpt", true)), result(file().put("text", "other")),
            result(file().put("zlib", fixture.getString("overLimit"))),
            result(file().put("zlib", fixture.getString("invalidUtf8"))),
            result(file().put("format", "music-lrc")))) {
            assertEquals(1, bad.length())
            assertEquals("INVALID_LYRICS", bad.getString("code"))
        }
    }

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
