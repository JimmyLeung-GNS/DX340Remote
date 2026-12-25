package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class TimedReassemblyTest {
    @Test fun interleavedMessagesKeepTheirOwnFirstCallbackTime() {
        val assembler = Reassembler { 90_000 }
        val frames = Wire.frames(byteArrayOf(1, 2, 3), 10, 1)
        assertNull(assembler.acceptTimed(frames.first(), 10))
        val second = assembler.acceptTimed(Wire.frames(byteArrayOf(4), 10, 2).single(), 2800)!!
        assertEquals(2800L, second.firstFrameAt)
        val first = assembler.acceptTimed(frames.last(), 3200)!!
        assertEquals(10L, first.firstFrameAt)
        assertArrayEquals(byteArrayOf(1, 2, 3), first.bytes)
        assertEquals(90_000L, assembler.acceptTimed(Wire.frames(byteArrayOf(5), 10, 1).single())!!.firstFrameAt)
    }

    @Test fun timeoutsAndLinkChangesStillRetireFragments() {
        val assembler = Reassembler()
        val frames = Wire.frames(byteArrayOf(1, 2, 3), 10, 1)
        assertNull(assembler.acceptTimed(frames.first(), 10))
        assertThrows(IllegalArgumentException::class.java) { assembler.acceptTimed(frames.last(), 10010) }
        assertNull(assembler.acceptTimed(frames.first(), 11000))
        assembler.clear()
        assertThrows(IllegalArgumentException::class.java) { assembler.acceptTimed(frames.last(), 11001) }
    }
}
