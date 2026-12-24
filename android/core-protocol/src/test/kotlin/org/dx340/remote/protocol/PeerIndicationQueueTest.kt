package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class PeerIndicationQueueTest {
    private class Rig(limit: Int = 12000) {
        data class Task(val at: Long, val run: () -> Unit, var cancelled: Boolean = false)
        var now = 0L
        val tasks = mutableListOf<Task>()
        val sent = mutableListOf<Pair<String, Int>>()
        val failures = mutableListOf<Pair<String, String>>()
        val queue = PeerIndicationQueue<String>({ delay, run ->
            val task = Task(now + delay, run); tasks += task
            val cancel: () -> Unit = { task.cancelled = true }; cancel
        }, { peer, bytes -> sent += peer to bytes.single().toInt(); null }, { peer, error -> failures += peer to error }, frameLimit = limit)
        fun send(peer: String, vararg bytes: Int, bulk: Boolean = false) = queue.enqueue(peer, bytes.map { byteArrayOf(it.toByte()) },
            if (bulk) ReplyPriority.ARTWORK else ReplyPriority.CONTROL)
        fun page(peer: String, vararg bytes: Int) =
            queue.enqueue(peer, bytes.map { byteArrayOf(it.toByte()) }, ReplyPriority.CONTENT)
        fun advance(ms: Long) { now += ms; tasks.filter { !it.cancelled && it.at <= now }.toList().forEach { it.cancelled = true; it.run() } }
    }
    @Test fun clockCanReachOnePeerWhileAnotherLoadsArtwork() {
        val r = Rig()
        assertFalse(r.queue.idle("phone"))
        r.queue.open("phone")
        r.queue.open("watch")
        assertTrue(r.queue.idle("phone"))
        r.send("phone", 1, 2, bulk = true)
        assertFalse(r.queue.idle("phone"))
        assertTrue(r.queue.idle("watch"))
        r.send("watch", 3)
        assertFalse(r.queue.idle("watch"))
        assertEquals(listOf("phone" to 1), r.sent)
        r.queue.complete("phone")
        assertEquals("watch" to 3, r.sent.last())
        assertFalse(r.queue.idle("phone"))
        r.queue.complete("watch")
        assertTrue(r.queue.idle("watch"))
        r.queue.complete("phone")
        assertTrue(r.queue.idle("phone"))
        r.queue.close("watch")
        assertFalse(r.queue.idle("watch"))
    }

    @Test fun onlyAutomaticArtworkYieldsToInteractivePageReads() {
        assertEquals(ReplyPriority.ARTWORK, ReplyPriority.forOperation("GET_ARTWORK"))
        for (op in listOf("BROWSE", "GET_QUEUE", "GET_LYRICS")) {
            assertEquals(ReplyPriority.CONTENT, ReplyPriority.forOperation(op))
        }
        for (op in listOf("HELLO", "AUTHORIZE", "GET_STATE", "PLAY_QUEUE_ITEM", "SET_PLAYING", "")) {
            assertEquals(ReplyPriority.CONTROL, ReplyPriority.forOperation(op))
        }
    }

    @Test fun queuePassesArtworkAtNextConfirmationAndPlaybackStillGoesFirst() {
        val r = Rig(); r.queue.open("A")
        r.send("A", 1, 2, 3, 4, bulk = true)
        r.page("A", 5, 6)
        assertEquals(1, r.sent.size)
        r.queue.complete("A")
        r.send("A", 7, 8)
        while (r.queue.pendingCount > 0) r.queue.complete("A")
        assertEquals(listOf(1, 5, 7, 8, 6, 2, 3, 4), r.sent.map { it.second })
    }

    @Test fun overlappingPageAndArtworkKeepProgressAndReassembleAcrossSlowFrames() {
        val page = ByteArray(240) { it.toByte() }
        val cover = ByteArray(144) { (it + 12).toByte() }
        val play = "pause confirmation".toByteArray()
        var now = 0L
        val reader = Reassembler { now }
        val received = mutableListOf<ByteArray>()
        val queue = PeerIndicationQueue<String>({ _, _ -> {} }, { _, bytes ->
            reader.accept(bytes)?.let(received::add)
            null
        }, { _, reason -> error(reason) })
        queue.open("A")
        queue.enqueue("A", Wire.frames(cover, 20, 1), ReplyPriority.ARTWORK)
        queue.enqueue("A", Wire.frames(page, 20, 2), ReplyPriority.CONTENT)
        now += 700; queue.complete("A")
        queue.enqueue("A", Wire.frames(play, 20, 3))
        while (queue.pendingCount > 0) {
            now += 700; queue.complete("A")
        }
        assertEquals(3, received.size)
        assertArrayEquals(play, received[0])
        assertArrayEquals(page, received[1])
        assertArrayEquals(cover, received[2])
    }

    @Test fun longReadsShareSlotsWithCoversAndKeepFifoWithinEachLane() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1, 2, 3, 4, bulk = true)
        r.page("A", 5, 6, 7)
        r.page("B", 8, 9, 10, 11, 12, 13)
        repeat(4) { r.queue.complete(r.queue.inFlightPeer!!) }
        r.send("B", 14)
        while (r.queue.pendingCount > 0) r.queue.complete(r.queue.inFlightPeer!!)
        assertEquals(listOf(1, 5, 6, 7, 8, 14, 2, 9, 10, 11, 12, 3, 13, 4), r.sent.map { it.second })
    }

    @Test fun pendingPageAndCoverBothCountAgainstLimitAndRetireOnOwnerChange() {
        val r = Rig(limit = 5); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1, 2, 3, bulk = true)
        r.page("A", 4, 5)
        assertEquals(5, r.queue.pendingCount)
        r.queue.discardQueued("A")
        assertEquals(1, r.queue.pendingCount)
        r.page("B", 6, 7); r.send("B", 8, 9, bulk = true)
        assertFalse(r.page("B", 10))
        assertEquals(listOf("B" to "OUTGOING_LIMIT"), r.failures)
        r.queue.complete("A")
        assertEquals(listOf("A" to 1), r.sent)
        assertEquals(0, r.queue.pendingCount)
    }

    @Test fun serializesOsCallsAcrossPeersAndPrioritizesControlOverRemainingArtwork() {
        val r = Rig(); assertTrue(r.queue.open("A")); assertTrue(r.queue.open("B")); assertFalse(r.queue.open("C"))
        r.send("A", 1, 2, bulk = true); r.send("B", 3)
        assertEquals(listOf("A" to 1), r.sent)
        r.queue.complete("B") // Wrong-device callback cannot release A's OS operation.
        assertEquals(listOf("A" to 1), r.sent)
        r.queue.complete("A"); r.queue.complete("B"); r.queue.complete("A")
        assertEquals(listOf("A" to 1, "B" to 3, "A" to 2), r.sent)
        assertEquals(0, r.queue.pendingCount)
    }
    @Test fun handoffDropsUnsentOldMetadataButAllowsOneSubmittedValueToDrain() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1, 2, 3, bulk = true)
        r.queue.discardQueued("A"); r.send("A", 9); r.send("B", 5)
        r.queue.complete("A")
        assertEquals(listOf("A" to 1, "A" to 9), r.sent)
        r.queue.close("A") // Old client receives CONTROL_MOVED and disconnects.
        assertEquals("A", r.queue.inFlightPeer)
        r.queue.complete("B"); assertEquals(2, r.sent.size)
        r.queue.complete("A"); r.queue.complete("B")
        assertEquals(listOf("A" to 1, "A" to 9, "B" to 5), r.sent)
        assertTrue(r.failures.isEmpty())
    }
    @Test fun closingOldLinkDuringGrantCannotBlockNewOwnerOnMissingNoticeCompletion() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        r.queue.discardQueued("A")
        r.send("B", 5, 6)
        r.queue.notifyDisplaced("A") { r.send("A", 9) }
        val delayed = r.tasks.last().run
        r.advance(423) // Observed old-peer disconnect after the DX340 transfer.
        r.queue.close("A")
        r.queue.complete("B"); r.queue.complete("B")
        r.queue.open("A")
        delayed(); r.advance(10_000)
        assertTrue(r.send("B", 7)); r.queue.complete("B")
        assertEquals(listOf("B" to 5, "B" to 6, "B" to 7), r.sent)
        assertTrue(r.failures.isEmpty()); assertEquals(0, r.queue.pendingCount)
    }
    @Test fun activeOldControllerGetsOneNoticeBehindEveryGrantFragment() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1, 2, 3, bulk = true)
        r.queue.discardQueued("A")
        r.send("B", 5, 6)
        r.queue.notifyDisplaced("A") { r.send("A", 9) }
        val delayed = r.tasks.last().run
        r.advance(999); assertEquals(3, r.queue.pendingCount)
        r.advance(1); delayed()
        assertEquals(4, r.queue.pendingCount)
        r.queue.complete("A"); r.queue.complete("B"); r.queue.complete("B")
        assertEquals(listOf("A" to 1, "B" to 5, "B" to 6, "A" to 9), r.sent)
        r.queue.complete("A")
        assertEquals(0, r.queue.pendingCount)
    }
    @Test fun regrantResetAndSupersedingNoticesInvalidateOldTimers() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        var calls = 0
        r.queue.notifyDisplaced("C") { calls++ }
        r.queue.notifyDisplaced("A") { calls++ }
        val first = r.tasks.last().run
        r.queue.notifyDisplaced("A") { calls++ }
        first(); assertEquals(0, calls)
        r.queue.cancelNotice("A"); r.advance(1_000)
        assertEquals(0, calls)
        r.queue.notifyDisplaced("B") { calls++ }
        val beforeReset = r.tasks.last().run
        r.queue.stop(); r.queue.open("B"); beforeReset(); r.advance(1_000)
        assertEquals(0, calls)
    }
    @Test fun disconnectedPeersMissingCallbackStopsAllSubmissionsUntilTransportReset() {
        val r = Rig(); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1); r.queue.close("A"); r.send("B", 2)
        r.advance(9999); assertEquals(listOf("A" to 1), r.sent)
        r.advance(1); assertEquals(listOf("A" to 1), r.sent)
        assertEquals(listOf("A" to "INDICATION_TIMEOUT"), r.failures)
        assertEquals(0, r.queue.pendingCount)
        r.queue.complete("A"); assertNull(r.queue.inFlightPeer)
        assertFalse(r.send("B", 3))
    }
    @Test fun overflowClosesOnlyAffectedPeerButMissingCompletionStopsWholeQueue() {
        val r = Rig(limit = 2); r.queue.open("A"); r.queue.open("B")
        r.send("A", 1, 2)
        assertFalse(r.send("B", 3))
        assertEquals(listOf("B" to "OUTGOING_LIMIT"), r.failures)
        r.queue.complete("A"); r.queue.complete("A")
        assertEquals(listOf("A" to 1, "A" to 2), r.sent)
        r.queue.open("B"); r.send("A", 4); r.send("B", 5)
        r.advance(10000)
        assertEquals("A" to "INDICATION_TIMEOUT", r.failures.last())
        assertEquals("A" to 4, r.sent.last())
        assertNull(r.queue.inFlightPeer)
        r.queue.complete("B")
    }
    @Test fun stoppedQueuesAndStaleTimersCannotCloseAReopenedPeer() {
        val r = Rig(); r.queue.open("A"); r.send("A", 1)
        val oldTimeout = r.tasks.single().run
        r.queue.stop(); r.queue.open("B"); r.send("B", 2)
        oldTimeout(); assertEquals("B", r.queue.inFlightPeer)
        assertTrue(r.failures.isEmpty()); r.queue.complete("B")
    }
    @Test fun identicalFrameIdsOnDifferentConnectionsCannotMixPayloads() {
        val decoded = mutableMapOf<String, ByteArray>()
        val assemblers = mapOf("A" to Reassembler { 0 }, "B" to Reassembler { 0 })
        val queue = PeerIndicationQueue<String>({ _, _ -> {} }, { peer, bytes ->
            assemblers.getValue(peer).accept(bytes)?.let { decoded[peer] = it }; null
        }, { _, error -> error(error) })
        queue.open("A"); queue.open("B")
        val a = "Mango 日本語".toByteArray(); val b = "Apple playlist".toByteArray()
        queue.enqueue("A", Wire.frames(a, 20, 7), ReplyPriority.ARTWORK); queue.enqueue("B", Wire.frames(b, 20, 7))
        while (queue.inFlightPeer != null) queue.complete(queue.inFlightPeer!!)
        assertArrayEquals(a, decoded["A"]); assertArrayEquals(b, decoded["B"])
    }

    @Test fun idleWatchDropsUnstartedPushesBehindAPhoneWithoutLosingEitherReply() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("watch")
        r.send("phone", 1, 2, 3)
        assertTrue(r.queue.enqueue("watch", listOf(byteArrayOf(4), byteArrayOf(5)), watchUpdate = true))
        r.send("watch", 6, 7)
        assertTrue(r.queue.enqueue("watch", listOf(byteArrayOf(8)), watchUpdate = true))
        r.send("phone", 9)
        r.queue.discardWaitingWatchUpdates("watch")
        assertEquals(6, r.queue.pendingCount)
        assertEquals("phone", r.queue.inFlightPeer)
        r.queue.complete("watch")
        assertEquals(listOf("phone" to 1), r.sent)
        while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
        assertEquals(listOf("phone" to 1, "phone" to 2, "phone" to 3,
            "watch" to 6, "watch" to 7, "phone" to 9), r.sent)
        r.advance(11000)
        assertTrue(r.failures.isEmpty())
    }

    @Test fun dimWhileFirstFrameIsInFlightDrainsThatMessageButNoLaterWatchPush() {
        val r = Rig()
        r.queue.open("watch")
        r.queue.open("second")
        r.queue.enqueue("watch", listOf(byteArrayOf(1), byteArrayOf(2)), watchUpdate = true)
        r.queue.enqueue("second", listOf(byteArrayOf(3), byteArrayOf(4)), watchUpdate = true)
        r.queue.enqueue("watch", listOf(byteArrayOf(5), byteArrayOf(6)), watchUpdate = true)
        r.queue.discardWaitingWatchUpdates("watch")
        assertEquals(4, r.queue.pendingCount)
        assertEquals(listOf("watch" to 1), r.sent)
        while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
        assertEquals(listOf("watch" to 1, "watch" to 2, "second" to 3, "second" to 4), r.sent)
    }

    @Test fun noSleepHintCanReleaseAnUnacknowledgedSubmissionOrSkipItsDeadline() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("watch")
        r.queue.enqueue("watch", listOf(byteArrayOf(1)), watchUpdate = true)
        r.send("phone", 2)
        r.queue.discardWaitingWatchUpdates("watch")
        r.queue.close("watch")
        r.advance(9999)
        assertEquals("watch", r.queue.inFlightPeer)
        assertEquals(listOf("watch" to 1), r.sent)
        r.advance(1)
        assertEquals(listOf("watch" to "INDICATION_TIMEOUT"), r.failures)
        assertEquals(listOf("watch" to 1), r.sent)
        assertEquals(0, r.queue.pendingCount)
    }
}
