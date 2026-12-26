package org.dx340.remote.host

import org.dx340.remote.protocol.PeerIndicationQueue
import org.dx340.remote.protocol.Reassembler
import org.dx340.remote.protocol.ReplyPriority
import org.dx340.remote.protocol.Wire
import org.dx340.remote.sources.MangoTime
import org.junit.Assert.*
import org.junit.Test

/** Synthetic confirmed indications. No real radio, device or song. */
class SlowLyricTransferTest {
    private val song = MangoTime("a".repeat(64), "Test", "Artist", "Album", 594_000)

    @Test fun largeFileStillArrivesWithTwoReadersAndIndependentConfirmationTimes() {
        for (otherCapacity in listOf(182, 512)) for (phase in listOf(0L, 200L, 600L, 950L)) {
            val label = "other capacity $otherCapacity phase $phase"
            val result = replay(182, 350, otherCapacity, 250, phase)
            // The remaining three seconds are a margin for request and lookup.
            assertTrue("$label file at ${result.end} ms", result.end < 27_000)
            assertTrue("$label no clocks during file", result.fileClocks >= 2)
            assertTrue("$label phone gap ${result.gap}", result.gap < 3_000)
        }
    }

    @Test fun wideSlowReaderStillGetsTimeWhileThePhoneIsUpdating() {
        for (phase in listOf(0L, 200L, 600L, 950L)) {
            val result = replay(512, 950, 182, 250, phase)
            assertTrue("file at ${result.end} ms", result.end < 27_000)
            assertTrue(result.fileClocks >= 2)
            assertTrue("phone gap ${result.gap}", result.gap < 3_000)
        }
    }

    @Test fun agingSecondDoesNotLeaveTheOtherPhoneStaleForThreeSeconds() {
        for (phase in listOf(100L, 550L)) {
            val r = replay(512, 1_000, 182, 150, phase)
            assertTrue("phase $phase phone gap ${r.gap}", r.gap < 3_000)
            assertTrue(r.end < 27_000)
        }
    }

    @Test fun lateObservationBridgesTheEndOfTheFileIfThereIsTime() {
        for (phase in listOf(0L, 200L, 600L, 950L)) {
            val r = replay(512, 950, 182, 250, phase)
            assertTrue("phase $phase final gap ${r.fileGap}", r.fileGap < 8_000)
            assertTrue("file at ${r.end} ms", r.end < 27_000)
            assertTrue(r.gap < 3_000)
        }
    }

    @Test fun clocksCannotSpendTheLastFileFragmentBudgetOnASlowLink() {
        val r = replay(182, 450, 512, 150, 0)
        assertTrue("file at ${r.end} ms", r.end < 30_000)
        assertTrue(r.fileClocks >= 1)
        assertTrue(r.gap < 3_000)
    }

    @Test fun delayedLookupSpendsTheSameBudgetWithoutChangingTheOtherReadersDeadline() {
        val immediate = replay(512, 950, 182, 250, 0)
        val delayed = replay(512, 950, 182, 250, 0, lookup = 4_500)
        assertTrue(delayed.fileClocks in 1 until immediate.fileClocks)
        assertTrue(delayed.end + 4_500 < 30_000)
        assertTrue(delayed.gap < 3_000)
    }

    @Test fun aSlowFileCanFinishWhileAnotherControllerReceivesMangoTime() {
        // Exercise sender pacing and receiver deadlines on the same frames.
        // A 4.5 s lookup and a 60-fragment reply exceed the original budget.
        val lookup = 4_500L
        val result = replay(182, 450, 182, 250, 0, lookup)
        assertTrue(result.end + lookup in 30_001L until 45_000L)
        assertTrue(result.deadline > result.end + lookup)
        assertTrue(result.gap < 3_000)
        val late = replay(182, 500, 182, 250, 0, 11_000)
        assertTrue(late.end + 11_000 > 45_000)
        assertEquals(45_000L, late.deadline)
    }

    private data class Result(val end: Long, val fileClocks: Int, val gap: Long, val fileGap: Long,
                              val deadline: Long)
    private data class Flight(val peer: String, val value: ByteArray, val at: Long)

    // Two clients. One local reply, no other content. The actual Mango feed
    // schedules its own reads. The mock link confirms one fragment at a time.
    private fun replay(capacity: Int, delay: Long, otherCapacity: Int, otherDelay: Long, phase: Long,
                       lookup: Long = 0L): Result {
        val key = song.key
        val host = Wire.hostEpoch()
        val id = "dx1-" + "1".repeat(32) + "-12"
        val header = """{"v":1,"id":"$id","hostEpoch":"$host","type":"RESULT","data":{"key":"$key","format":"music-lrc","text":""""
        val tail = """","excerpt":false}}"""
        val file = (header + "x".repeat(10_292 - header.length - tail.length) + tail).toByteArray()
        var deadline = 30_000L
        var now = lookup
        var flight: Flight? = null
        var next = 0L
        var tick: (() -> Unit)? = null
        var serial = 1
        val phone = Reassembler { now }
        val reader = Reassembler { now }
        val phoneClocks = mutableListOf(now)
        val fileClocks = mutableListOf(now)
        lateinit var feed: MangoTimeFeed<String>
        val queue = PeerIndicationQueue<String>(
            schedule = { _, _ -> {} },
            submit = { peer, bytes ->
                assertNull(flight)
                flight = Flight(peer, bytes, now + if (peer == "phone") otherDelay else delay)
                null
            },
            failed = { _, error -> fail(error) },
            now = { now },
            lyricProgress = { feed.lyricProgress(it) { true } }
        )
        feed = MangoTimeFeed(
            target = { song }, read = { now / 1000 * 1000 }, ready = queue::canSampleMangoTime, now = { now },
            send = { peer, _, ms, observed ->
                val value = """{"v":1,"id":"","hostEpoch":"$host","type":"MANGO_TIME","data":{"key":"$key","position":$ms}}"""
                val size = if (peer == "phone") otherCapacity else capacity
                assertTrue(queue.enqueue(peer, Wire.frames(value.toByteArray(), size, ++serial), clockAt = observed))
            },
            matches = { _, observed -> key == observed }
        ) { ms, run ->
            next = now + ms
            tick = run
            val cancel: () -> Unit = { tick = null }
            cancel
        }
        for (peer in listOf("reader", "phone")) {
            queue.open(peer)
            feed.set(peer, true)
        }
        next = now + phase
        queue.enqueue("reader", Wire.frames(file, capacity, 1), ReplyPriority.CONTENT, localLyrics = true,
            lyricRequestAt = 0L)
        while (now < 55_000) {
            val frame = checkNotNull(flight)
            if (now < deadline && deadline <= minOf(next, frame.at)) {
                now = deadline
                assertEquals(0L, reader.musicFileWaitMs("old", host, key, now))
                deadline += reader.musicFileWaitMs(id, host, key, now)
                continue
            }
            if (next < frame.at) {
                now = next
                val run = checkNotNull(tick)
                tick = null
                run()
                check(next > now)
                continue
            }
            now = frame.at
            flight = null
            val receiver = if (frame.peer == "phone") phone else reader
            val complete = receiver.accept(frame.value)
            queue.complete(frame.peer)
            if (complete == null) continue
            if (complete.size == file.size) {
                assertEquals("reader", frame.peer)
                assertArrayEquals(file, complete)
                phoneClocks += now
                fileClocks += now
                return Result(now - lookup, fileClocks.size - 2, phoneClocks.zipWithNext { a, b -> b - a }.max(),
                    fileClocks.zipWithNext { a, b -> b - a }.max(), deadline)
            }
            assertTrue(complete.decodeToString().contains("MANGO_TIME"))
            if (frame.peer == "phone") phoneClocks += now else fileClocks += now
        }
        error("transfer stalled")
    }
}
