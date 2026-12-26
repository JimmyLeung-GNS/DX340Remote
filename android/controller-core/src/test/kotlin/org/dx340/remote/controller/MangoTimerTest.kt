package org.dx340.remote.controller

import org.json.JSONObject
import org.dx340.remote.protocol.Reassembler
import org.dx340.remote.protocol.Wire
import org.junit.Assert.*
import org.junit.Test

class MangoTimerTest {
    private val key = "7".repeat(64)
    private val state = JSONObject().put("source", "com.ibasso.music").put("sourceEpoch", "session")
        .put("lyricsClockKey", key).put("playing", true).put("playbackState", 3).put("duration", 594000L)
    private val data = JSONObject().put("key", key).put("position", 410000)
    private val reply = JSONObject().put("v", 1).put("type", "MANGO_TIME")
        .put("hostEpoch", "host").put("id", "").put("data", data)
    private val timer = MangoTimer()
    private fun connect() {
        timer.visible = true
        timer.arguments("AUTHORIZE", JSONObject(), true)
        timer.grant(JSONObject().put("mangoTime", true))
    }
    private fun read(frame: JSONObject = reply, current: JSONObject = state, host: String = "host",
                     sample: String = "sample", active: Boolean = true, age: Long = 0) =
        timer.observation(frame, current, host, sample, active, age)

    @Test fun singleFrameTimerChecksTheEntireHostAndSongIdOnNarrowLinks() {
        connect()
        val host = Wire.hostEpoch()
        val old = host.dropLast(1) + if (host.last() == 'A') 'Q' else 'A'
        val msg = reply.put("hostEpoch", host)
        val bytes = msg.toString().toByteArray()
        val single = Wire.frames(bytes, 182, 1).single()
        val decoded = JSONObject(checkNotNull(Reassembler().accept(single)).decodeToString())
        assertEquals(410000L, read(decoded, host = host)?.get("position"))
        assertNull(read(decoded, host = old))
        assertNull(read(decoded, host = host, age = 3_000L))
        decoded.getJSONObject("data").put("key", "7".repeat(63) + "8")
        assertNull(read(decoded, host = host))
    }

    @Test fun matchesSharedMangoTimeFixtures() {
        connect()
        val fixture = JSONObject(javaClass.getResource("/mango-time.json")!!.readText())
        val cases = fixture.getJSONArray("cases")
        fun applyChanges(base: JSONObject, changes: JSONObject?): JSONObject {
            changes?.keys()?.forEach { base.put(it, changes.get(it)) }
            return base
        }
        for (i in 0 until cases.length()) {
            val example = cases.getJSONObject(i)
            fun merged(field: String) = applyChanges(JSONObject(fixture.getJSONObject(field).toString()),
                example.optJSONObject(field))
            val frame = merged("reply")
            applyChanges(frame.getJSONObject("data"), example.optJSONObject("data"))
            val observed = read(frame, merged("state"), active = example.optBoolean("enabled", true),
                age = example.optLong("ageMs", 0))
            val expected = if (example.has("expected")) example.getLong("expected") else null
            assertEquals(example.getString("name"), expected, observed?.get("position"))
        }
    }

    @Test fun passiveSampleCarriesAgeAndIdentityButNoMediaState() {
        connect()
        assertEquals(mapOf("bridgeVersion" to 1, "kind" to "mangoTime", "key" to key,
            "position" to 410000L, "stateSampleId" to "sample", "ageMs" to 2999L, "stale" to false),
            read(age = 2999))
        for (value in listOf(0L, 594000L)) {
            data.put("position", value)
            assertEquals(value, read()?.get("position"))
        }
        assertNull(read(age = -1))
        assertNull(read(age = 3000))
    }
    @Test fun optInIsBoundToOneLeaseAndTheVisibleClient() {
        val args = JSONObject().put("ownershipRevision", "one")
        timer.visible = true
        assertSame(args, timer.arguments("AUTHORIZE", args, false))
        assertSame(args, timer.arguments("HELLO", args, true))
        assertNull(read())
        val proposed = timer.arguments("REQUEST_CONTROL", args, true)
        assertEquals("one", proposed.get("ownershipRevision"))
        assertEquals(true, proposed.get("mangoTime"))
        assertFalse(args.has("mangoTime"))
        for (bad in listOf<Any>(false, 1, "true", JSONObject.NULL)) {
            timer.grant(JSONObject().put("mangoTime", bad))
            assertNull(read())
            assertSame(args, timer.arguments("GET_STATE", args, true))
        }
        connect()
        assertSame(args, timer.arguments("GET_LYRICS", args, true))
        assertFalse(timer.needsSync)
        timer.visible = false
        assertTrue(timer.needsSync)
        assertNull(read())
        timer.arguments("SUBSCRIBE_STATE", JSONObject().put("mangoTime", false), true)
        assertFalse(timer.needsSync)
        timer.visible = true
        assertNull(read())
        assertTrue(timer.needsSync)
        assertEquals(true, timer.arguments("GET_STATE", args, true).get("mangoTime"))
        assertNotNull(read())
        timer.reset()
        assertFalse(timer.supported)
        assertNull(read())
    }
    @Test fun grantCrossingBackgroundOrResumeNeedsVisibilityCorrection() {
        for (visible in listOf(true, false)) {
            timer.visible = visible
            assertEquals(visible, timer.arguments("AUTHORIZE", JSONObject(), true).get("mangoTime"))
            timer.visible = !visible
            timer.grant(JSONObject().put("mangoTime", true))
            assertTrue(timer.needsSync)
            assertNull(read())
            assertEquals(!visible, timer.arguments("GET_STATE", JSONObject(), true).get("mangoTime"))
            assertFalse(timer.needsSync)
            timer.reset()
        }
    }
    @Test fun ignoresOtherSongsPausedSessionsAndWrongHosts() {
        connect()
        assertNull(read(host = "different"))
        assertNull(read(host = ""))
        assertNull(read(sample = ""))
        assertNull(read(active = false))
        for ((field, value) in listOf("source" to "other", "sourceEpoch" to "", "sourceEpoch" to 7,
            "playing" to false, "playing" to "true", "playbackState" to 2, "playbackState" to "3",
            "lyricsClockKey" to "8".repeat(64), "duration" to 409999, "duration" to "594000",
            "duration" to 86400001, "duration" to 0)) {
            assertNull(field, read(current = JSONObject(state.toString()).put(field, value)))
        }
        for ((field, value) in listOf("type" to "STATE_CHANGED", "id" to "command", "v" to true, "v" to "1")) {
            assertNull(field, read(frame = JSONObject(reply.toString()).put(field, value)))
        }
        assertNotNull(read())
    }
    @Test fun noCoercionOrUnexpectedFields() {
        connect()
        for (position in listOf<Any>("410000", -1000, 1.2, 410050, true, JSONObject.NULL, 595000, Long.MAX_VALUE)) {
            data.put("position", position)
            assertNull(read())
        }
        data.put("position", 410000).put("extra", 1)
        assertNull(read())
        data.remove("extra")
        for (badKey in listOf("a".repeat(63), "F".repeat(64), "a".repeat(65), "")) {
            data.put("key", badKey)
            state.put("lyricsClockKey", badKey)
            assertNull(read())
        }
    }
}
