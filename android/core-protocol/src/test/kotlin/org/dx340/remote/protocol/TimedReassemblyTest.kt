package org.dx340.remote.protocol

import org.junit.Assert.*
import org.junit.Test

class TimedReassemblyTest {
    private val host = Wire.hostEpoch()
    private val id = "dx1-" + "1".repeat(32) + "-12"
    private val key = "b".repeat(64)
    private fun file() = """{"v":1,"id":"$id","hostEpoch":"$host","type":"RESULT","data":{"key":"$key","format":"music-lrc-zlib","zlib":"${"a".repeat(10_000)}","excerpt":false}}""".toByteArray()

    @Test fun onlyAnActiveMatchingFileMayFinishBeyondThirtySeconds() {
        var now = 0L
        val link = Reassembler { now }
        val bytes = file()
        val parts = Wire.frames(bytes, 512, 1)
        assertEquals(21, parts.size)
        // Preserve the 17 observed fragments' spacing with a synthetic request start.
        val received = listOf(7_719L, 8_579L, 9_704L, 11_032L, 11_985L, 13_782L, 14_985L, 15_704L,
            16_672L, 17_391L, 18_704L, 19_672L, 20_500L, 22_782L, 23_500L, 24_469L, 26_516L)
        for ((i, t) in received.withIndex()) assertNull(link.acceptTimed(parts[i], t))
        now = 30_000L
        assertEquals(6_516L, link.musicFileWaitMs(id, host, key, now))
        assertEquals(0L, link.musicFileWaitMs("old", host, key, now))
        assertEquals(0L, link.musicFileWaitMs(id, "other", key, now))
        assertEquals(0L, link.musicFileWaitMs(id, host, "a".repeat(64), now))
        assertEquals(0L, link.musicFileWaitMs(id, host, key, now - 1))
        // Synthetic tail, including a check at the absolute limit.
        assertNull(link.acceptTimed(parts[17], 31_000))
        now = 36_516
        assertEquals(4_484L, link.musicFileWaitMs(id, host, key, now))
        assertNull(link.acceptTimed(parts[18], 38_000))
        assertNull(link.acceptTimed(parts[19], 42_100))
        now = 44_999
        assertEquals(1L, link.musicFileWaitMs(id, host, key, now))
        assertEquals(0L, link.musicFileWaitMs(id, host, key, 45_000))
        assertArrayEquals(bytes, link.accept(parts.last()))
        assertEquals(0L, link.musicFileWaitMs(id, host, key, now))
    }

    @Test fun otherPacketsCannotExtendALocalReadOrKeepItAlive() {
        var now = 30_000L
        val link = Reassembler { now }
        val bytes = file()
        fun waitMs() = link.musicFileWaitMs(id, host, key, now)
        val parts = Wire.frames(bytes, 182, 2)
        assertEquals(0L, waitMs())
        assertNull(link.acceptTimed(parts.first(), 20_000))
        assertEquals(0L, waitMs())
        assertNull(link.acceptTimed(parts[1], 22_000))
        assertEquals(2_000L, waitMs())
        val other = Wire.frames(bytes.decodeToString().replace("RESULT", "ACCEPTED").toByteArray(), 182, 3)
        assertNull(link.acceptTimed(other[0], 30_110))
        assertNull(link.acceptTimed(other[1], 31_500))
        now = 32_000
        assertEquals(0L, waitMs())
        link.clear()
        parts.take(4).forEach { link.accept(it) }
        assertEquals(10_000L, waitMs())
        link.clear()
        assertEquals(0L, waitMs())
        val tiny = Wire.frames(bytes, 20, 4)
        tiny.take(3).forEach { link.accept(it) }
        assertEquals(0L, waitMs())
        tiny.drop(3).take(17).forEach { link.accept(it) }
        assertEquals(10_000L, waitMs())
        now--
        assertEquals(0L, waitMs())
    }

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
