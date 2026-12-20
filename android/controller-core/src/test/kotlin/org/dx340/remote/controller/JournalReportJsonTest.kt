package org.dx340.remote.controller

import org.dx340.remote.protocol.RequestJournal
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class JournalReportJsonTest {
    @Test fun aFullHistoryStillFitsAnExportAndDoesNotDisplaceACommand() {
        var clock = 0L
        val journal = RequestJournal { clock }
        repeat(280) { index ->
            clock += 1_000_000L
            val id = index.toString().padStart(64, '0')
            val even = index % 2 == 0
            journal.phase(if (even) "bluetoothOff" else "connected")
            if (even) journal.abandon()
            journal.playback("com.apple.android.music", if (even) 6 else 1, false,
                index.toString(16).padStart(32, '0'))
            journal.begin(id, "PLAY_QUEUE_ITEM", "com.ibasso.music")
            clock += 100
            journal.writeSubmitted(id)
            journal.writeAcknowledged(id)
            journal.reply(id, "ACCEPTED")
            clock += 10_000
            journal.reply(id, "ERROR", error = "MANGO_PLAYBACK_UNCONFIRMED")
            journal.markTerminalApplied(id)
        }
        val data = JournalReportJson.encode(journal)
        for (name in listOf("requests", "connections", "playback")) {
            assertEquals(256, data.getJSONArray(name).length())
        }
        assertEquals(24, data.getInt("evictedPlayback"))
        // Reserve 16 KiB for the application and OS fields and export notices.
        assertTrue(data.toString(2).toByteArray().size <= 240 * 1024)
        val first = data.getJSONArray("playback").getJSONObject(0)
        assertEquals(setOf("source", "atMs", "output", "restart", "state"), first.keys().asSequence().toSet())
        assertEquals("baseline", first.getString("output"))
    }
    @Test fun unknownTimingsRemainExplicitNullAcrossRealJsonSerialization() {
        var clock = 100L; val journal = RequestJournal { clock }
        clock = 105; journal.begin("read", "GET_STATE", "mango")
        val parsed = JSONObject(JournalReportJson.encode(journal).toString())
        val row = parsed.getJSONArray("requests").getJSONObject(0)
        assertEquals(5, row.getInt("startedMs"))
        for (field in listOf("firstWriteSubmittedAfterMs", "writeAcknowledgedAfterMs", "acceptedAfterMs", "finishedAfterMs", "error")) { assertTrue(row.has(field)); assertTrue(row.isNull(field)) }
        assertFalse(row.getBoolean("accepted")); assertFalse(row.getBoolean("terminalApplied"))
    }
    @Test fun privacyCategoriesCannotTurnUnknownLabelsIntoExportedMetadata() {
        val journal = RequestJournal { 1L }
        journal.begin("safe-id", "PRIVATE_TRACK.wav", "PRIVATE_ARTIST")
        journal.reply("safe-id", "ERROR", error = "PRIVATE_CREDENTIAL")
        val text = JournalReportJson.encode(journal).toString()
        assertFalse(text.contains("PRIVATE"))
        val row = JSONObject(text).getJSONArray("requests").getJSONObject(0)
        assertEquals("OTHER", row.getString("operation")); assertEquals("other", row.getString("source")); assertEquals("OTHER", row.getString("error"))
    }
    @Test fun acceptedAndAppliedTerminalUseDifferentFieldsWithoutChangingTheirTimings() {
        var clock = 0L; val journal = RequestJournal { clock }
        journal.begin("pause", "SET_PLAYING", "apple"); clock = 2; journal.writeSubmitted("pause"); clock = 5; journal.writeAcknowledged("pause"); clock = 10; journal.reply("pause", "ACCEPTED")
        val accepted = JSONObject(JournalReportJson.encode(journal).toString()).getJSONArray("requests").getJSONObject(0)
        assertTrue(accepted.getBoolean("accepted")); assertFalse(accepted.getBoolean("terminalApplied")); assertTrue(accepted.isNull("finishedAfterMs"))
        clock = 30; journal.reply("pause", "RESULT", outcome = "observed"); journal.markTerminalApplied("pause")
        val final = JSONObject(JournalReportJson.encode(journal).toString()).getJSONArray("requests").getJSONObject(0)
        assertEquals(10, final.getInt("acceptedAfterMs")); assertEquals(30, final.getInt("finishedAfterMs")); assertTrue(final.getBoolean("terminalApplied")); assertEquals("observed", final.getString("hostOutcome"))
        assertEquals(5, final.getInt("writeAcknowledgedAfterMs"))
        assertEquals(2, final.getInt("firstWriteSubmittedAfterMs"))
    }
}
