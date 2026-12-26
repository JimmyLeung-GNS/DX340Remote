package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class PeerIndicationQueueTest {
    private class Rig(limit: Int = 12000, peers: Int = 2) {
        data class Task(val at: Long, val run: () -> Unit, var cancelled: Boolean = false)
        var now = 0L
        val tasks = mutableListOf<Task>()
        val sent = mutableListOf<Pair<String, Int>>()
        val failures = mutableListOf<Pair<String, String>>()
        var progress: (String) -> Unit = {}
        val queue = PeerIndicationQueue<String>({ delay, run ->
            val task = Task(now + delay, run); tasks += task
            val cancel: () -> Unit = { task.cancelled = true }; cancel
        }, { peer, bytes -> sent += peer to bytes.first().toInt(); null }, { peer, error -> failures += peer to error },
            frameLimit = limit, peerLimit = peers, now = { now }, lyricProgress = { progress(it) })
        fun lyrics(peer: String, count: Int, capacity: Int = 512, local: Boolean = true) =
            queue.enqueue(peer, (1..count).map { number -> ByteArray(capacity) { number.toByte() } },
                ReplyPriority.CONTENT, localLyrics = local)
        fun send(peer: String, vararg bytes: Int, bulk: Boolean = false) = queue.enqueue(peer, bytes.map { byteArrayOf(it.toByte()) },
            if (bulk) ReplyPriority.ARTWORK else ReplyPriority.CONTROL)
        fun page(peer: String, vararg bytes: Int) =
            queue.enqueue(peer, bytes.map { byteArrayOf(it.toByte()) }, ReplyPriority.CONTENT)
        fun advance(ms: Long) { now += ms; tasks.filter { !it.cancelled && it.at <= now }.toList().forEach { it.cancelled = true; it.run() } }
    }
    @Test fun freshTimeMayReplaceOnlyAnAgingWholeObservationBehindAnotherLink() {
        val r = Rig(limit = 4)
        r.queue.open("phone")
        r.queue.open("reader")
        r.lyrics("reader", 2)
        fun second(value: Int, stamp: Long = r.now) {
            assertTrue(r.queue.enqueue("phone", listOf(byteArrayOf(value.toByte()), byteArrayOf((value + 1).toByte())),
                watchUpdate = true, clockAt = stamp))
        }
        second(70)
        r.advance(799)
        assertFalse(r.queue.canSampleMangoTime("phone"))
        r.advance(1)
        assertFalse(r.queue.idle("phone"))
        assertTrue(r.queue.canSampleMangoTime("phone"))
        second(80)
        assertEquals(4, r.queue.pendingCount)
        r.advance(300)
        // A late callback cannot replace the newer second.
        second(75, 200)
        r.queue.complete("reader")
        assertEquals("phone" to 80, r.sent.last())
        r.advance(950)
        assertFalse(r.queue.canSampleMangoTime("phone"))
        r.queue.complete("phone")
        assertEquals("phone" to 81, r.sent.last())
        r.queue.complete("phone")
        r.queue.complete("reader")
        assertEquals(listOf(1, 80, 81, 2), r.sent.map { it.second })
        assertTrue(r.failures.isEmpty())
    }

    @Test fun ageNeverMakesAControlOrStartedTimerReplaceable() {
        for (kind in listOf("control", "state", "artwork", "lyrics", "started")) {
            val r = Rig()
            r.queue.open("reader")
            r.queue.open("phone")
            if (kind != "started") r.lyrics("reader", 2)
            r.queue.enqueue("phone", listOf(byteArrayOf(70), byteArrayOf(71)), clockAt = r.now)
            when (kind) {
                "control" -> r.send("phone", 80)
                "state" -> r.queue.enqueue("phone", listOf(byteArrayOf(80)), watchUpdate = true)
                "artwork" -> r.send("phone", 80, bulk = true)
                "lyrics" -> r.lyrics("phone", 2)
            }
            r.advance(1_100)
            assertFalse(kind, r.queue.canSampleMangoTime("phone"))
            while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
            if (kind == "started") assertEquals(listOf(70, 71), r.sent.map { it.second })
            else assertTrue(r.sent.any { it.first == "phone" && it.second != 70 && it.second != 71 })
        }
    }

    @Test fun additionalObservationNeedsTimeAfterLookupAndRoomForItsWholeMessage() {
        fun offers(width: Int, lookup: Long): List<Int> {
            val r = Rig()
            r.queue.open("reader")
            r.advance(lookup)
            val positions = mutableListOf<Int>()
            r.progress = { positions += r.sent.last().second }
            val frames = (1..24).map { index -> ByteArray(width) { index.toByte() } }
            r.queue.enqueue("reader", frames, ReplyPriority.CONTENT, localLyrics = true, lyricRequestAt = 0)
            repeat(frames.size) {
                r.advance(1_050)
                r.queue.complete("reader")
            }
            assertEquals((1..24).toList(), r.sent.map { it.second })
            assertTrue(r.failures.isEmpty())
            return positions
        }
        // At ACK 18, one extra frame projects to 26.25 seconds, two
        // frames to 27.3. A three-second lookup also rules out that slot.
        assertEquals(listOf(6, 12, 18), offers(182, 0))
        assertEquals(listOf(6, 12), offers(181, 0))
        assertEquals(listOf(6, 12), offers(182, 3_000))
        assertTrue(offers(512, 23_000).isEmpty())
    }

    @Test fun replacingATimerNeverMovesAQueuedActionOrOverridesSleep() {
        for (retire in listOf("display", "watch", "close", "deliver")) {
            val r = Rig()
            r.queue.open("reader")
            r.queue.open("phone")
            r.lyrics("reader", 2)
            r.queue.enqueue("phone", listOf(byteArrayOf(70)), watchUpdate = true, clockAt = 0)
            r.advance(850)
            r.send("reader", 98)
            assertTrue(r.queue.canSampleMangoTime("phone"))
            r.queue.enqueue("phone", listOf(byteArrayOf(80)), watchUpdate = true, clockAt = r.now)
            when (retire) {
                "display" -> r.queue.discardWaitingClocks("phone")
                "watch" -> r.queue.discardWaitingWatchUpdates("phone")
                "close" -> r.queue.close("phone")
            }
            while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
            val expected = if (retire == "deliver") listOf(1, 98, 80, 2) else listOf(1, 98, 2)
            assertEquals(retire, expected, r.sent.map { it.second })
        }
    }

    @Test fun slowFileSpacesOnlyPassiveSamplesAndNeverDelaysAnAction() {
        val r = Rig()
        r.queue.open("reader")
        r.queue.open("phone")
        r.lyrics("reader", 60, 182)
        repeat(3) { r.advance(400); r.queue.complete("reader") }
        assertTrue(r.queue.canSampleMangoTime("phone"))
        r.queue.enqueue("phone", listOf(byteArrayOf(80)), clockAt = r.now)
        r.advance(400)
        r.queue.complete("reader")
        r.advance(100)
        r.queue.complete("phone")
        assertTrue(r.queue.idle("phone"))
        assertFalse(r.queue.canSampleMangoTime("phone"))
        r.send("phone", 90)
        r.advance(400)
        r.queue.complete("reader")
        assertEquals("phone" to 90, r.sent.last())
        r.queue.complete("phone")
        r.advance(999)
        assertFalse(r.queue.canSampleMangoTime("phone"))
        r.advance(1)
        assertTrue(r.queue.canSampleMangoTime("phone"))
        assertEquals("reader" to 6, r.sent.last())
    }

    @Test fun slowFileCannotTransferDelaysAcrossWakeDisconnectOrRecovery() {
        for (action in listOf("screenOff", "dim", "disconnect", "cancel", "recovery")) {
            val r = Rig()
            r.queue.open("reader")
            r.queue.open("phone")
            r.lyrics("reader", 60, 182)
            repeat(3) { r.advance(400); r.queue.complete("reader") }
            r.queue.enqueue("phone", listOf(byteArrayOf(80)), watchUpdate = true, clockAt = r.now)
            r.advance(400)
            r.queue.complete("reader")
            r.advance(50)
            r.queue.complete("phone")
            assertFalse(r.queue.canSampleMangoTime("phone"))
            when (action) {
                "screenOff" -> r.queue.discardWaitingClocks("phone")
                "dim" -> r.queue.discardWaitingWatchUpdates("phone")
                "disconnect" -> {
                    r.queue.close("phone")
                    assertFalse(r.queue.canSampleMangoTime("phone"))
                    r.queue.open("phone")
                }
                "cancel" -> r.queue.discardQueued("reader")
                "recovery" -> repeat(3) { r.advance(50); r.queue.complete("reader") }
            }
            assertTrue(action, r.queue.canSampleMangoTime("phone"))
        }
    }

    @Test fun firstFragmentSetsThePaceOnlyForItsReaderOnAnAlreadySlowFile() {
        val r = Rig(peers = 3)
        for (name in listOf("file", "watch", "phone")) r.queue.open(name)
        r.lyrics("file", 60, 182)
        repeat(3) { r.advance(450); r.queue.complete("file") }
        r.queue.enqueue("watch", listOf(byteArrayOf(80), byteArrayOf(81)), clockAt = r.now)
        r.advance(450)
        r.queue.complete("file")
        r.advance(800)
        r.queue.complete("watch")
        r.advance(250)
        r.queue.complete("watch")
        assertTrue(r.queue.canSampleMangoTime("phone"))
        assertFalse(r.queue.canSampleMangoTime("watch"))
        r.advance(450)
        assertTrue(r.queue.canSampleMangoTime("watch"))
    }

    @Test fun anotherReadersClockCannotTakeEveryLongFileOpportunity() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("reader")
        val offers = mutableListOf<Long>()
        r.progress = {
            assertEquals("reader", it)
            offers += r.now
            r.queue.enqueue(it, listOf(byteArrayOf(99)), watchUpdate = true, clockAt = r.now)
        }
        r.lyrics("reader", 21)
        // During every potential slot the other foreground phone has a
        // timer waiting. Do not read for the second client until it clears.
        for (frame in 1..21) {
            assertEquals("reader" to frame, r.sent.last())
            r.advance(610)
            r.queue.enqueue("phone", listOf(byteArrayOf(80)), clockAt = r.now)
            r.queue.complete("reader")
            assertEquals("phone" to 80, r.sent.last())
            val before = offers.size
            r.advance(250)
            r.queue.complete("phone")
            if (r.sent.last().second == 99) {
                assertEquals(before + 1, offers.size)
                assertEquals(r.now, offers.last())
                r.advance(650)
                r.queue.complete("reader")
            }
        }
        assertTrue(offers.size >= 2)
        assertTrue(offers.all { it < 18_000 })
        assertTrue(offers.zipWithNext().all { (a, b) -> b - a >= 1_600 })
        assertEquals(21, r.sent.count { it.first == "phone" })
        assertTrue(r.now < 30_000)
        assertEquals(0, r.queue.pendingCount)
        assertTrue(r.failures.isEmpty())
    }

    @Test fun waitForBothClockFragmentsThenReadTheCurrentSecond() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("watch")
        r.progress = { r.send(it, 99) }
        r.lyrics("watch", 7, 182)
        repeat(5) { r.advance(350); r.queue.complete("watch") }
        r.queue.enqueue("phone", listOf(byteArrayOf(70), byteArrayOf(71)), clockAt = r.now)
        r.queue.complete("watch")
        r.advance(1400)
        r.queue.complete("phone")
        assertEquals("phone" to 71, r.sent.last())
        r.queue.complete("phone")
        assertEquals("watch" to 99, r.sent.last())
        r.queue.complete("watch")
        assertEquals("watch" to 7, r.sent.last())
        r.queue.complete("watch")
        assertTrue(r.queue.idle("watch"))
    }

    @Test fun anExpiredUnstartedClockDoesNotBlockTheCurrentReadersFreshCheck() {
        val r = Rig()
        r.queue.open("one")
        r.queue.open("two")
        r.progress = { r.send(it, 99) }
        r.lyrics("one", 4)
        repeat(2) { r.advance(400); r.queue.complete("one") }
        r.queue.enqueue("two", listOf(byteArrayOf(70), byteArrayOf(71)), clockAt = r.now)
        r.advance(1_000)
        r.queue.complete("one")
        assertEquals("one" to 99, r.sent.last())
        r.queue.complete("one")
        r.queue.complete("one")
        assertEquals(listOf(1, 2, 3, 99, 4), r.sent.map { it.second })
    }

    @Test fun waitingClockCannotCarryAnOfferAcrossAnActionDeadlineOrNewFile() {
        for (event in listOf("control", "state", "closed", "late", "failed", "cancelled", "stop")) {
            val r = Rig()
            r.queue.open("one")
            r.queue.open("two")
            var observations = 0
            r.progress = { observations++ }
            r.lyrics("one", 4)
            repeat(2) { r.advance(if (event == "late") 8_500 else 900); r.queue.complete("one") }
            r.queue.enqueue("two", listOf(byteArrayOf(70)), clockAt = r.now)
            r.queue.complete("one")
            assertEquals("two" to 70, r.sent.last())
            when (event) {
                "control" -> r.send("one", 80)
                "state" -> r.queue.enqueue("two", listOf(byteArrayOf(81)), watchUpdate = true)
                "closed" -> { r.queue.close("one"); r.queue.open("one"); r.lyrics("one", 1) }
                "late" -> r.advance(1_000)
                "failed" -> r.queue.complete("two", "failed")
                "cancelled" -> { r.queue.discardQueued("one"); r.lyrics("one", 1) }
                "stop" -> r.queue.stop()
            }
            while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
            assertEquals(event, 0, observations)
            if (event == "control") assertEquals(listOf(1, 2, 3, 70, 80, 4), r.sent.map { it.second })
        }
    }

    @Test fun longLocalFileYieldsOnlyAtAcksAndKeepsEveryFragmentInOrder() {
        val r = Rig()
        r.queue.open("watch")
        r.progress = { r.send(it, 99) }
        r.lyrics("watch", 10)
        r.advance(2_000)
        r.queue.complete("wrong")
        assertEquals(1, r.sent.size)
        while (r.queue.pendingCount > 0) {
            r.advance(600)
            r.queue.complete("watch")
        }
        assertEquals(listOf(1, 2, 3, 99, 4, 5, 6, 99, 7, 8, 9, 99, 10), r.sent.map { it.second })
        assertTrue(r.failures.isEmpty())
        assertTrue(r.queue.idle("watch"))
    }

    @Test fun interleavedTimersAndFileReassembleAtPhoneAndWatchPayloadSizes() {
        for (capacity in listOf(112, 182, 207, 208, 512)) {
            var now = 0L
            val source = ByteArray(10_292) { (it % 241).toByte() }
            val timer = ByteArray(199) { 42 }
            val reader = Reassembler { now }
            val received = mutableListOf<ByteArray>()
            val failures = mutableListOf<String>()
            var serial = 1
            lateinit var queue: PeerIndicationQueue<String>
            queue = PeerIndicationQueue(
                schedule = { _, _ -> {} },
                submit = { _, frame ->
                    reader.accept(frame)?.let(received::add)
                    null
                },
                failed = { _, reason -> failures.add(reason) },
                now = { now },
                lyricProgress = { peer ->
                    queue.enqueue(peer, Wire.frames(timer, capacity, ++serial), watchUpdate = true)
                }
            )
            queue.open("reader")
            val parts = Wire.frames(source, capacity, 1)
            queue.enqueue("reader", parts, ReplyPriority.CONTENT, localLyrics = true)
            while (queue.pendingCount > 0) {
                now += 180
                queue.complete("reader")
            }
            assertTrue(failures.isEmpty())
            assertTrue(received.size > 1)
            assertEquals(serial, received.size)
            received.dropLast(1).forEach { assertArrayEquals(timer, it) }
            assertArrayEquals(source, received.last())
            assertTrue(now < 30_000L)
        }
    }

    @Test fun controlsWinAndDiscardedFilesCannotOfferSlotsToNewOwners() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("watch")
        r.progress = { r.send(it, 99) }
        r.lyrics("watch", 8)
        repeat(2) { r.advance(700); r.queue.complete("watch") }
        r.send("phone", 80)
        r.advance(700)
        r.queue.complete("watch")
        assertEquals("phone" to 80, r.sent.last())
        r.queue.complete("phone")
        repeat(2) { r.advance(700); r.queue.complete("watch") }
        r.queue.close("watch")
        r.queue.open("watch")
        r.lyrics("watch", 1)
        r.queue.complete("watch")
        r.queue.complete("watch")
        assertEquals(listOf(1, 2, 3, 80, 4, 5, 6, 1), r.sent.map { it.second })
        assertTrue(r.queue.idle("watch"))
    }

    @Test fun noExtraTrafficOnFastSmallNarrowLateOrUnrelatedReplies() {
        fun offers(count: Int, width: Int, delay: Long, local: Boolean = true): List<Int> {
            val r = Rig()
            val events = mutableListOf<Int>()
            r.queue.open("phone")
            r.progress = { events += r.sent.last().second }
            r.lyrics("phone", count, width, local)
            repeat(count) { r.advance(delay); r.queue.complete("phone") }
            return events
        }
        assertEquals(emptyList<Int>(), offers(3, 512, 1_000))
        assertEquals(emptyList<Int>(), offers(15, 512, 100))
        assertEquals(emptyList<Int>(), offers(15, 20, 1_000))
        assertEquals(emptyList<Int>(), offers(15, 512, 1_000, false))
        assertEquals(listOf(6, 12), offers(15, 182, 600))
        assertEquals(listOf(3, 6, 9, 12, 15), offers(21, 512, 1_000))
        assertEquals(listOf(9, 18), offers(21, 512, 200))
    }

    @Test fun missingOrFailedAckNeverInvokesCallbackAndBadObservationCannotStallAFile() {
        for (outcome in listOf("timeout", "error", "read threw")) {
            val r = Rig()
            var calls = 0
            r.queue.open("phone")
            r.progress = { calls++; error("unavailable") }
            r.lyrics("phone", 4)
            repeat(2) { r.advance(900); r.queue.complete("phone") }
            when (outcome) {
                "timeout" -> r.advance(10_000)
                "error" -> r.queue.complete("phone", "failed")
                else -> repeat(2) { r.queue.complete("phone") }
            }
            assertEquals(if (outcome == "read threw") 1 else 0, calls)
            assertEquals(if (calls == 0) 1 else 0, r.failures.size)
            assertEquals(0, r.queue.pendingCount)
        }
    }

    @Test fun blockedTimerExpiresAsAWholeWithoutDroppingTheReplyOrOtherPeersFile() {
        for (watch in listOf(false, true)) for (wait in listOf(999L, 1000L, 4100L)) {
            val r = Rig()
            r.queue.open("one")
            r.queue.open("two")
            r.lyrics("one", 2)
            r.queue.enqueue("two", listOf(byteArrayOf(3), byteArrayOf(4)), watchUpdate = watch, clockAt = r.now)
            r.send("two", 5)
            r.advance(wait)
            assertEquals(1, r.sent.size)
            while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
            val expected = if (wait < 1000) listOf(1, 3, 4, 5, 2) else listOf(1, 5, 2)
            assertEquals(expected, r.sent.map { it.second })
            assertTrue(r.failures.isEmpty())
            assertTrue(r.queue.idle("two"))
        }
    }

    @Test fun staleOrRegressedReadingNeverStartsEvenOnAnIdleLink() {
        val r = Rig()
        r.queue.open("one")
        r.advance(3_000)
        for (stamp in listOf(0L, 2000L, 3050L)) {
            r.queue.enqueue("one", listOf(byteArrayOf(1)), clockAt = stamp)
        }
        assertTrue(r.sent.isEmpty())
        assertEquals(0, r.queue.pendingCount)
        r.queue.enqueue("one", listOf(byteArrayOf(2)), clockAt = 3000L)
        assertEquals(listOf("one" to 2), r.sent)
    }

    @Test fun clockExpiryAndScreenSleepNeverTruncateAnIndicationOrDiscardRegularState() {
        val r = Rig()
        r.queue.open("phone")
        r.queue.open("watch")
        r.queue.enqueue("phone", listOf(byteArrayOf(1), byteArrayOf(2)), clockAt = r.now)
        r.queue.enqueue("watch", listOf(byteArrayOf(3)), watchUpdate = true, clockAt = r.now)
        r.queue.enqueue("watch", listOf(byteArrayOf(4)), watchUpdate = true)
        r.queue.enqueue("phone", listOf(byteArrayOf(5)), clockAt = r.now)
        r.queue.discardWaitingClocks("phone")
        r.queue.discardWaitingClocks("watch")
        assertEquals(3, r.queue.pendingCount)
        r.advance(4_000)
        while (r.queue.pendingCount > 0) r.queue.complete(checkNotNull(r.queue.inFlightPeer))
        assertEquals(listOf(1, 2, 4), r.sent.map { it.second })
        assertTrue(r.failures.isEmpty())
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
