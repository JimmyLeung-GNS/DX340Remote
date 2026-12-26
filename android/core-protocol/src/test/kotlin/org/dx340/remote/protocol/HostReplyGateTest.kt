package org.dx340.remote.protocol

import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test

class HostReplyGateTest {
    @Test fun compactEpochPreservesEveryBitAndFitsTheLongestTimerInOne182ByteValue() {
        val id = UUID.fromString("00112233-4455-6677-8899-aabbccddeeff")
        val epoch = Wire.hostEpoch(id)
        assertEquals("ABEiM0RVZneImaq7zN3u_w", epoch)
        val changed = Wire.hostEpoch(UUID(id.mostSignificantBits, id.leastSignificantBits xor 1L))
        assertNotEquals(epoch, changed)
        assertEquals(HostReplyDecision.HELLO, HostReplyGate.classify("HELLO", "HELLO", "", epoch, false))
        assertEquals(HostReplyDecision.RECONNECT, HostReplyGate.classify("RESULT", "GET_STATE", epoch, changed, true))
        val envelope = JSONObject().put("v", 1).put("id", "").put("hostEpoch", epoch).put("type", "MANGO_TIME")
            .put("data", JSONObject().put("key", "a".repeat(64)).put("position", 86_400_000))
        val bytes = envelope.toString().toByteArray()
        assertEquals(174, bytes.size)
        assertEquals(182, Wire.frames(bytes, 182, 1).single().size)
        assertEquals(2, Wire.frames(bytes, 181, 1).size)
        assertEquals(2, Wire.frames(envelope.put("hostEpoch", id.toString()).toString().toByteArray(), 182, 1).size)
    }

    @Test fun changedHostsCannotHideBehindErrorOrAcceptedAndUnmatchedOldRepliesAreIgnored() {
        val cases = JSONArray(javaClass.getResource("/host-reply-gate.json")!!.readText())
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val result = HostReplyGate.classify(c.getString("type"), if (c.isNull("operation")) null else c.getString("operation"), c.getString("expected"), c.getString("reply"), c.getBoolean("authorized"))
            assertEquals(c.getString("name"), c.getString("result"), result.name.lowercase())
        }
    }
    @Test fun restartDiscardsQueuedMutationAndLateRepliesCannotReviveItsOldGrant() {
        val session = ControllerSession()
        session.hello("host-A"); session.approve("host-A")
        session.register("read-old", "GET_STATE"); session.register("skip-old", "NEXT")
        val decision = HostReplyGate.classify("ERROR", session.pending["read-old"], session.hostEpoch, "host-B", session.authorized)
        assertEquals(HostReplyDecision.RECONNECT, decision)
        session.lost()
        assertFalse(session.authorized); assertTrue(session.pending.isEmpty())
        assertThrows(IllegalArgumentException::class.java) { session.register("skip-new", "NEXT") }
        session.hello("host-B")
        assertEquals(HostReplyDecision.IGNORE, HostReplyGate.classify("RESULT", session.pending["skip-old"], session.hostEpoch, "host-A", session.authorized))
        session.approve("host-B")
        assertTrue(session.authorized); assertTrue(session.pending.isEmpty())
    }
}
