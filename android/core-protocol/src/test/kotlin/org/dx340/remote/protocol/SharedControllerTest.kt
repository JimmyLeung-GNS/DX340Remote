package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class SharedControllerTest {
    @Test fun everyApprovedSlotCanJoinWithoutRetiringEarlierRequestHistories() {
        val session = AuthorizationSession()
        val leases = (1..PeerAdmission.MAX_CONTROLLERS).map { slot ->
            session.authorize("peer-$slot").also { lease ->
                val ledger = session.ordered(lease)
                assertNull(ledger.begin("${ledger.series}-1", "GET_STATE"))
                ledger.finish("${ledger.series}-1", "answer-$slot")
            }
        }
        assertEquals(8, leases.size)
        assertEquals(8, leases.map { session.ordered(it).series }.distinct().size)
        assertThrows(IllegalStateException::class.java) { session.authorize("extra") }
        assertThrows(IllegalStateException::class.java) { session.takeControl("extra", session.ownershipRevision()) }
        for ((index, lease) in leases.withIndex()) {
            assertSame(lease, session.authorize(lease.controller))
            val ledger = session.ordered(lease)
            assertEquals("answer-${index+1}", ledger.begin("${ledger.series}-1", "GET_STATE"))
            val other = session.ordered(leases[(index+1)%leases.size])
            assertThrows(IllegalArgumentException::class.java) { ledger.begin("${other.series}-2", "NEXT") }
            assertEquals(1, ledger.cursor)
        }
        session.revoke("peer-1")
        assertFalse(session.isCurrent(leases.first()))
        assertTrue(leases.drop(1).all(session::isCurrent))
        val joined = session.authorize("extra")
        assertTrue(session.isCurrent(joined))
        session.clear()
        assertTrue(session.snapshot().isEmpty())
        assertTrue((leases + joined).all { it.requests == null && !session.isCurrent(it) })
    }

    @Test fun disconnectAndImmediateRejoinDuringBroadcastCannotStealOrCancelAnotherReply() {
        val session = AuthorizationSession()
        val watch = session.authorize("watch")
        val phone = session.authorize("phone")
        val tablet = session.authorize("tablet")
        val first = mutableListOf<AuthorizationSession.Lease>()
        session.forEachCurrent { recipient ->
            first.add(recipient)
            if (recipient === watch) {
                session.revoke("watch")
                session.revoke("phone")
                session.authorize("phone")
            }
        }
        assertEquals(listOf(watch, tablet), first)
        assertFalse(session.isCurrent(phone))
        val second = mutableListOf<AuthorizationSession.Lease>()
        session.forEachCurrent { second.add(it) }
        assertEquals(listOf(tablet, session.current("phone")), second)
    }

    @Test fun simultaneousPeersShareOneOsSubmissionAndCloseOnlyTheirOwnUnsentFrames() {
        val sent = mutableListOf<Pair<Int, Int>>()
        val queue = PeerIndicationQueue<Int>(schedule = { _, _ -> { } }, submit = { peer, bytes ->
            sent += peer to bytes.single().toInt()
            null
        }, failed = { _, cause -> fail(cause) }, peerLimit = PeerAdmission.MAX_CONTROLLERS)
        for (i in 1..8) {
            assertTrue(queue.open(i))
            assertTrue(queue.enqueue(i, listOf(byteArrayOf(1), byteArrayOf(2))))
        }
        assertFalse(queue.open(9))
        queue.close(2)
        queue.complete(8) // Unrelated completion cannot advance the shared queue.
        assertEquals(listOf(1 to 1), sent)
        while (queue.pendingCount > 0) queue.complete(checkNotNull(queue.inFlightPeer))
        assertEquals((1..8).filterNot { it == 2 }.flatMap { listOf(it to 1, it to 2) }, sent)
        assertTrue(queue.open(9))
    }

    @Test fun duplicateIdleHintsCannotSilenceAWokenOrReconnectedWatch() {
        val session = AuthorizationSession()
        val phone = session.ordered(session.authorize("phone"))
        val watch = session.ordered(session.authorize("watch"))
        val hint = "${watch.series}-1"
        val read = "${watch.series}-2"
        assertNull(watch.begin(hint, "WATCH_IDLE"))
        watch.finish(hint, "")
        assertNull(watch.begin(read, "GET_STATE"))
        watch.finish(read, "fresh")
        assertEquals("", watch.begin(hint, "WATCH_IDLE"))
        assertEquals(2, watch.cursor)
        assertEquals(0, phone.cursor)
        assertThrows(IllegalArgumentException::class.java) { phone.begin(hint, "WATCH_IDLE") }
        assertThrows(IllegalArgumentException::class.java) { watch.begin(hint, "NEXT") }
        session.revoke("watch")
        val returned = session.ordered(session.authorize("watch"))
        assertThrows(IllegalArgumentException::class.java) { returned.begin(hint, "WATCH_IDLE") }
        assertEquals(0, returned.cursor)
    }

    @Test fun simultaneousCommandsUseIndependentIdsButCannotEnterTheSameSourceTwice() {
        val session = AuthorizationSession()
        val gate = MutationGate()
        val phone = session.authorize("phone")
        val watch = session.authorize("watch")
        val a = session.ordered(phone)
        val b = session.ordered(watch)
        val idA = "${a.series}-1"
        val idB = "${b.series}-1"
        assertNull(a.begin(idA, "SET_PLAYING"))
        val pending = gate.enter(idA)
        assertNull(b.begin(idB, "NEXT"))
        val busy = assertThrows(IllegalStateException::class.java) { gate.enter(idB) }
        b.finish(idB, checkNotNull(busy.message))
        session.revoke("phone")
        assertTrue(session.isCurrent(watch))
        assertThrows(IllegalStateException::class.java) { gate.enter(idB) }
        gate.leave(pending)
        assertEquals("SOURCE_BUSY", b.begin(idB, "NEXT"))
        assertNull(b.begin("${b.series}-2", "NEXT"))
        gate.leave(gate.enter("${b.series}-2"))
    }
}
