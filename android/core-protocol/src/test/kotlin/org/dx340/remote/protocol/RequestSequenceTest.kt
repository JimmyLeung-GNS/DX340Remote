package org.dx340.remote.protocol

import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test
import java.util.UUID

class RequestSequenceTest {
    @Test fun sharedSeriesNegotiationAndLegacyFallback() {
        val rows = JSONArray(javaClass.getResource("/request-sequence.json")!!.readText())
        repeat(rows.length()) {
            val row = rows.getJSONObject(it)
            val client = RequestSequence()
            client.install(row.opt("series") as? String, row.opt("cursor") as? String)
            UUID.fromString(client.next(true))
            val id = client.next(false)
            if (row.optBoolean("legacy")) UUID.fromString(id)
            else assertEquals(row.getString("name"), row.getString("series") + "-" + row.getInt("next"), id)
            client.clear()
            UUID.fromString(client.next(false))
        }
    }

    @Test fun allOlderNumbersRemainRejectedEvenAfterThousandsOfLargeResponses() {
        val session = AuthorizationSession()
        val lease = session.authorize("phone")
        val ledger = session.ordered(lease)
        val phone = RequestSequence()
        phone.install(ledger.series, "0")
        val pending = phone.next(false)
        assertNull(ledger.begin(pending, "PLAY_ITEM"))
        val first = phone.next(false)
        assertNull(ledger.begin(first, "ADJUST_VOLUME"))
        ledger.finish(first, "observed")
        assertEquals("observed", ledger.begin(first, "ADJUST_VOLUME"))
        assertEquals("REQUEST_ID_REUSED", assertThrows(IllegalArgumentException::class.java) {
            ledger.begin(first, "NEXT")
        }.message)
        val dropped = phone.next(false)
        val payload = "x".repeat(65500)
        repeat(10000) { i ->
            val id = phone.next(false)
            assertNull(ledger.begin(id, "GET_STATE"))
            ledger.finish(id, "$i-$payload")
            assertEquals(32.coerceAtMost(i + 3), ledger.size)
            if (i == 3000) {
                // Reauthorization of a live lease or a delayed duplicate grant cannot rewind.
                assertSame(ledger, session.ordered(session.authorize("phone")))
                phone.install(ledger.series, "0")
            }
        }
        assertEquals(10003, ledger.cursor)
        assertEquals("PENDING", ledger.begin(pending, "PLAY_ITEM"))
        ledger.finish(pending, "late")
        assertEquals("late", ledger.begin(pending, "PLAY_ITEM"))
        for (id in listOf(first, dropped)) {
            assertEquals("REQUEST_EXPIRED", assertThrows(IllegalArgumentException::class.java) {
                ledger.begin(id, "ADJUST_VOLUME")
            }.message)
        }
        val next = phone.next(false)
        assertNull(ledger.begin(next, "NEXT"))
        assertEquals(10004, ledger.cursor)
    }

    @Test fun grantsReapprovalAndOldCallbacksCannotBringBackAnExpiredCommand() {
        for (loss in listOf("radio", "revoke", "peerRemains")) {
            val session = AuthorizationSession()
            val lease = session.authorize("phone")
            val old = session.ordered(lease)
            val id = "${old.series}-1"
            assertNull(old.begin(id, "NEXT"))
            when (loss) {
                "radio" -> session.clear()
                "revoke" -> session.revoke("phone")
                else -> {
                    val tablet = session.takeControl("tablet", session.ownershipRevision())
                    assertThrows(IllegalArgumentException::class.java) { session.ordered(tablet).begin(id, "NEXT") }
                    assertSame(old, session.ordered(lease))
                    session.revoke("phone")
                    assertTrue(session.isCurrent(tablet))
                    session.takeControl("phone", session.ownershipRevision())
                }
            }
            assertNull(lease.requests)
            assertThrows(IllegalArgumentException::class.java) { session.ordered(lease) }
            val current = session.ordered(session.authorize("phone"))
            assertNotEquals(old.series, current.series)
            old.finish(id, "late")
            for (target in listOf(current, CommandLedger())) {
                assertEquals("STALE_REQUEST_SERIES", assertThrows(IllegalArgumentException::class.java) {
                    target.begin(id, "NEXT")
                }.message)
            }
            assertEquals(0, current.cursor)
            assertNull(current.begin("${current.series}-1", "PREVIOUS"))
        }
    }

    @Test fun noPendingBodyMayBeEvictedAndABusyCommandCannotLaterExecute() {
        val ledger = CommandLedger.ordered()
        fun id(n: Int) = "${ledger.series}-$n"
        for (i in 1..32) assertNull(ledger.begin(id(i), "GET_STATE"))
        assertEquals("SOURCE_BUSY", assertThrows(IllegalStateException::class.java) {
            ledger.begin(id(33), "NEXT")
        }.message)
        assertEquals("PENDING", ledger.begin(id(1), "GET_STATE"))
        ledger.finish(id(10), "ok")
        assertThrows(IllegalArgumentException::class.java) { ledger.begin(id(33), "NEXT") }
        assertNull(ledger.begin(id(34), "NEXT"))
        assertEquals("PENDING", ledger.begin(id(1), "GET_STATE"))
    }

    @Test fun staleCompletionsCannotReviveOrRewriteAnOperation() {
        val legacy = CommandLedger()
        assertNull(legacy.begin("claim", "REQUEST_CONTROL"))
        legacy.finish("claim", "STALE_CONTROL")
        legacy.finish("claim", "granted")
        assertEquals("STALE_CONTROL", legacy.begin("claim", "REQUEST_CONTROL"))
        val ledger = CommandLedger.ordered()
        fun id(n: Int) = "${ledger.series}-$n"
        for (i in 1..33) {
            assertNull(ledger.begin(id(i), "PLAY_ITEM"))
            ledger.finish(id(i), "SOURCE_TIMEOUT")
        }
        ledger.finish(id(1), "observed")
        ledger.finish(id(2), "observed")
        assertEquals(32, ledger.size)
        assertEquals("SOURCE_TIMEOUT", ledger.begin(id(2), "PLAY_ITEM"))
        assertEquals("REQUEST_EXPIRED", assertThrows(IllegalArgumentException::class.java) {
            ledger.begin(id(1), "PLAY_ITEM")
        }.message)
    }

    @Test fun noAlternativeSpellingsOrCrossSeriesRequests() {
        val ledger = CommandLedger.ordered()
        for (suffix in listOf("", "0", "01", "1-", "a", "-1", "2147483648")) {
            assertFails { ledger.begin("${ledger.series}-$suffix", "NEXT") }
        }
        assertEquals(0, ledger.cursor)
        assertFails { ledger.begin("legacy", "NEXT") }
        assertEquals(0, ledger.size)
        assertNull(ledger.begin("${ledger.series}-1", "NEXT"))
    }

    private fun assertFails(run: () -> Unit) {
        assertThrows(RuntimeException::class.java) { run() }
    }
}
