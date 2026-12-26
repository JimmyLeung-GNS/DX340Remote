package org.dx340.remote.sources

import org.dx340.remote.protocol.AuthorizationSession
import org.junit.Assert.*
import org.junit.Test

class MusicLyricReadsTest {
    private val song = MusicLyrics.Song("session", "Test", "Band", "Live", 25000, 7, 4)
    private val binding = MusicLyrics.Binding(null, song, "a".repeat(64))
    private val sessions = AuthorizationSession()
    private val phone = sessions.authorize("phone")
    private val watch = sessions.authorize("watch")
    private val answers = mutableListOf<Triple<String, String?, String?>>()
    private class Search(val allowed: () -> Boolean, val finish: (String?, String?) -> Unit) {
        var cancelled = false
    }
    private val searches = mutableListOf<Search>()
    private val reads = MusicLyricReads { _, _, allowed, finish ->
        val search = Search(allowed, finish)
        searches.add(search)
        // The provider can report a failure synchronously during cancellation.
        return@MusicLyricReads {
            search.cancelled = true
            finish(null, "STALE_LIBRARY")
        }
    }

    private fun request(owner: AuthorizationSession.Lease, track: MusicLyrics.Binding = binding,
                        standalone: Boolean = false, valid: () -> Boolean = { true }) {
        reads.read(track, standalone, owner, { sessions.isCurrent(owner) && valid() }) { text, error ->
            answers.add(Triple(owner.controller, text, error))
        }
    }

    @Test fun overlappingReadsDoOneSearchRegardlessOfArrivalOrderAndNeverCacheTheResult() {
        for ((first, second) in listOf(phone to watch, watch to phone)) {
            val prior = searches.size
            request(first)
            request(second)
            assertEquals(prior + 1, searches.size)
            assertTrue(answers.isEmpty())
            val active = searches.last()
            assertTrue(active.allowed())
            active.finish("current", null)
            assertFalse(active.allowed())
            active.finish("late", null)
            assertEquals(listOf(Triple(first.controller, "current", null),
                Triple(second.controller, "current", null)), answers)
            answers.clear()
        }
    }

    @Test fun losingTheFirstReaderDoesNotDiscardAnApprovedSecondReader() {
        request(phone)
        request(watch)
        sessions.revoke("phone")
        reads.remove(phone)
        val current = searches.single()
        assertTrue(current.allowed())
        assertFalse(current.cancelled)
        current.finish("watch copy", null)
        assertEquals(listOf(Triple("phone", null, "EXPIRED_ITEM"),
            Triple("watch", "watch copy", null)), answers)
    }

    @Test fun lastDisconnectCancelsWorkAndALateResultCannotWinAfterReapproval() {
        request(phone)
        sessions.revoke("phone")
        reads.remove(phone)
        assertTrue(searches.single().cancelled)
        request(sessions.authorize("phone"))
        searches.first().finish("late", null)
        searches.last().finish("fresh", null)
        assertEquals(2, searches.size)
        assertEquals(listOf(Triple("phone", null, "EXPIRED_ITEM"),
            Triple("phone", "fresh", null)), answers)
    }

    @Test fun checkEachLeaseImmediatelyBeforeDeliveryEvenIfTheFirstReplyChangesTheOthers() {
        reads.read(binding, false, phone, { true }) { text, issue ->
            assertNull(issue)
            assertEquals("fresh", text)
            sessions.revoke("watch")
            sessions.authorize("watch")
        }
        request(watch)
        searches.single().finish("fresh", null)
        assertEquals(listOf(Triple("watch", null, "EXPIRED_ITEM")), answers)
    }

    @Test fun duplicateReaderIsBusyAndUnapprovedRequestsCannotStartOrJoin() {
        sessions.revoke("phone")
        request(phone)
        assertTrue(searches.isEmpty())
        request(watch)
        request(watch)
        request(phone)
        searches.single().finish("fresh", null)
        assertEquals(listOf(Triple("phone", null, "EXPIRED_ITEM"),
            Triple("watch", null, "SOURCE_BUSY"), Triple("phone", null, "EXPIRED_ITEM"),
            Triple("watch", "fresh", null)), answers)
    }

    @Test fun changedRecordingAndLostFileCancelImmediatelyEvenIfTheOldKeyReturns() {
        for (key in listOf(null, "b".repeat(64))) {
            request(phone)
            request(watch)
            val old = searches.last()
            reads.observe(binding.key)
            assertFalse(old.cancelled)
            reads.observe(key)
            assertTrue(old.cancelled)
            assertFalse(old.allowed())
            reads.observe(binding.key)
            request(watch)
            old.finish("outgoing", null)
            searches.last().finish("new", null)
            assertEquals(listOf(Triple("phone", null, "EXPIRED_ITEM"),
                Triple("watch", null, "EXPIRED_ITEM"), Triple("watch", "new", null)), answers)
            answers.clear()
        }
    }

    @Test fun requireEntireBindingAndSourcePolicyEvenWithAReusedHandle() {
        val file = MusicCatalog.File(listOf("Band", "Live"),
            MusicCatalog.Entry("Test.flac", false, 11, 3), "session")
        request(phone)
        request(watch, binding.copy(song = song.copy(epoch = "another")))
        request(phone, binding.copy(file = file))
        request(watch, binding.copy(albumAnchor = file))
        request(phone, binding, standalone = true)
        request(watch)
        assertEquals(6, searches.size)
        assertTrue(searches.dropLast(1).all { it.cancelled })
        searches.forEach { it.finish("new", null) }
        assertEquals(5, answers.count { it.third == "EXPIRED_ITEM" && it.second == null })
        assertEquals(Triple("watch", "new", null), answers.last())
    }

    @Test fun failureNeverCarriesWordsAndEachNewAttemptRechecksTheFile() {
        for (reason in listOf("LYRICS_UNAVAILABLE", "SOURCE_TIMEOUT", "SOURCE_BUSY", "STALE_LIBRARY")) {
            request(phone)
            request(watch)
            searches.last().finish("bad", reason)
            assertEquals(listOf(Triple("phone", null, reason), Triple("watch", null, reason)), answers)
            answers.clear()
        }
        assertEquals(4, searches.size)
    }

    @Test fun staleReadIsNotRevivedByAnotherControllerEvenOnTheSameTitle() {
        var allowed = true
        request(phone) { allowed }
        val old = searches.single()
        allowed = false
        assertFalse(old.allowed())
        request(watch)
        assertTrue(old.cancelled)
        old.finish("old", null)
        searches.last().finish("current", null)
        assertEquals(listOf(Triple("phone", null, "EXPIRED_ITEM"),
            Triple("watch", "current", null)), answers)
    }

    @Test fun synchronousCompletionAndReentrantNewSongDoNotShareFinishedWork() {
        var count = 0
        val synchronous = MusicLyricReads { _, _, allowed, finish ->
            assertTrue(allowed())
            count++
            finish("read $count", null)
            null
        }
        synchronous.read(binding, false, phone, { true }) { text, _ ->
            assertEquals("read 1", text)
            synchronous.read(binding, false, watch, { true }) { fresh, _ -> assertEquals("read 2", fresh) }
        }
        assertEquals(2, count)
    }
}
