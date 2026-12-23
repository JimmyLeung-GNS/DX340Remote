package org.dx340.remote.controller

import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.security.MessageDigest

class PlaybackArtworkTest {
    @Test fun artworkWaitsForLyricsOrBrowseAndCoalescesStateUpdates() {
        val read = DeferredArtwork()
        read.select("a")
        val first = read.schedule(true)!!
        read.select("a")
        assertNull(read.schedule(true))
        assertNull(read.take(first, false))
        assertNull(read.schedule(false))
        val next = read.schedule(true)!!
        assertEquals("a", read.take(next, true))
        read.select("a")
        read.complete()
        assertNull(read.schedule(true))
    }

    @Test fun latestSongWinsAndAStaleTimerCannotCrossDisconnectOrCacheHit() {
        val read = DeferredArtwork()
        read.select("a")
        assertEquals("a", read.take(read.schedule(true)!!, true))
        read.select("b")
        assertNull(read.schedule(true))
        read.complete()
        val old = read.schedule(true)!!
        read.select("c")
        val later = read.schedule(true)!!
        assertNull(read.take(old, true))
        read.clear()
        read.select("c")
        val fresh = read.schedule(true)!!
        assertNull(read.take(later, true))
        read.select(null)
        assertNull(read.take(fresh, true))
        read.select("d")
        assertEquals("d", read.take(read.schedule(true)!!, true))
    }

    @get:Rule val files = TemporaryFolder()
    private val first = ByteArray(413) { it.toByte() }
    private val second = first.reversedArray()
    private fun hash(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes)
        .joinToString("") { "%02x".format(it.toInt() and 255) }

    @Test fun exactHitCanSurviveDiskEvictionAndAMissingDirectory() {
        val folder = File(files.root, "art")
        val model = PlaybackArtwork(folder)
        val key = hash(first)
        model.select(key)
        assertTrue(model.needs(key))
        model.receive(key, first)
        assertFalse(model.needs(key))
        val reopened = PlaybackArtwork(folder)
        reopened.select(key)
        assertArrayEquals(first, reopened.image)
        assertTrue(File(folder, "$key.jpg").delete())
        assertTrue(folder.delete())
        reopened.select(key)
        assertArrayEquals(first, reopened.image)
        reopened.select(hash(second))
        assertNull(reopened.image)
        reopened.receive(hash(second), second)
        assertTrue(folder.isDirectory)
        reopened.select(key)
        assertTrue(reopened.needs(key))
    }

    @Test fun expiredOrCorruptTransfersNeverReplaceTheNewTrack() {
        val folder = files.newFolder()
        val model = PlaybackArtwork(folder)
        model.select(hash(first))
        model.select(hash(second))
        model.receive(hash(first), first)
        model.receive(hash(second), first)
        assertNull(model.image)
        assertTrue(model.needs(hash(second)))
        assertTrue(folder.listFiles()!!.isEmpty())
        model.receive(hash(second), second)
        model.select(null)
        model.receive(hash(second), second)
        assertNull(model.image)
        assertFalse(model.needs(hash(second)))
    }

    @Test fun invalidCacheFilesAreMissesAndAreRepaired() {
        val folder = files.newFolder()
        val key = hash(first)
        val file = File(folder, "$key.jpg")
        for (bad in listOf(ByteArray(0), second, ByteArray(49153))) {
            file.writeBytes(bad)
            val model = PlaybackArtwork(folder)
            model.select(key)
            assertTrue(model.needs(key))
            model.receive(key, first)
            assertArrayEquals(first, file.readBytes())
        }
        assertEquals(listOf(file), folder.listFiles()!!.toList())
    }

    @Test fun unavailableCacheDoesNotDiscardAValidTransfer() {
        val path = files.newFile()
        val model = PlaybackArtwork(path)
        val key = hash(first)
        model.select(key)
        model.receive(key, first)
        assertArrayEquals(first, model.image)
        assertTrue(path.isFile)
        assertEquals(0L, path.length())
        assertFalse(model.needs(key))
    }

    @Test fun rejectedPayloadLengthsAndInvalidKeysDoNotTouchDisk() {
        val folder = files.newFolder()
        val model = PlaybackArtwork(folder)
        for (bad in listOf("../art", hash(first).uppercase(), "", "a".repeat(63))) {
            model.select(bad)
            assertFalse(model.needs(bad))
        }
        for (bad in listOf(ByteArray(0), ByteArray(49153))) {
            model.select(hash(bad))
            model.receive(hash(bad), bad)
            assertNull(model.image)
        }
        assertTrue(folder.listFiles()!!.isEmpty())
    }

    @Test fun pruningKeepsTheActiveKeyAndUnrelatedFiles() {
        val folder = files.newFolder()
        val other = File(folder, "other.jpg").apply { writeText("unrelated") }
        val model = PlaybackArtwork(folder, 1)
        for (bytes in listOf(first, second)) {
            model.select(hash(bytes))
            model.receive(hash(bytes), bytes)
        }
        assertEquals("unrelated", other.readText())
        assertTrue(File(folder, "${hash(second)}.jpg").isFile)
        assertFalse(File(folder, "${hash(first)}.jpg").exists())
        assertArrayEquals(second, model.image)
    }
}
