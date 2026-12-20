package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class PlaybackOutputTest {
    @Test fun mangoQueueModeNeedsTheOutputButLegacyQueueClientsStillWork() {
        val output = PlaybackOutput()
        val args = JSONObject().put("item", "1").put("revision", "queue")
        assertTrue(output.matches("PLAY_QUEUE_ITEM", args))
        args.put("mode", MangoQueueSelection.MODE)
        assertFalse(output.matches("PLAY_QUEUE_ITEM", args))
        args.put("outputRevision", output.revision)
        assertTrue(output.matches("PLAY_QUEUE_ITEM", args))
        output.changed()
        assertFalse(output.matches("PLAY_QUEUE_ITEM", args))
    }

    @Test fun adjacentPlaybackAlwaysRequiresTheCurrentOutput() {
        val output = PlaybackOutput()
        val args = JSONObject()
        assertFalse(output.matches("PLAY_ADJACENT", args))
        args.put("outputRevision", output.revision)
        assertTrue(output.matches("PLAY_ADJACENT", args))
        output.changed()
        assertFalse(output.matches("PLAY_ADJACENT", args))
    }

    @Test fun delayedCommandsCannotCrossAnOutputChangeEvenWhenTheSameSinkComesBack() {
        val output = PlaybackOutput()
        val old = output.revision
        assertTrue(old.matches(Regex("[a-f0-9]{32}")))
        val issued = JSONObject().put("outputRevision", old).put("playing", true)
        val operations = listOf("PLAY_ITEM", "PLAY_QUEUE_ITEM", "SET_PLAYING", "NEXT", "PREVIOUS", "SEEK")
        operations.forEach { assertTrue(output.matches(it, issued)) }
        output.changed()
        val next = output.revision
        output.changed()
        assertNotEquals(old, next)
        assertNotEquals(next, output.revision)
        operations.forEach {
            assertFalse(it, output.matches(it, issued))
            assertTrue(it, output.matches(it, JSONObject().put("outputRevision", output.revision).put("playing", true)))
            // 118/65 clients never sent a revision. They still receive the in-flight guard.
            assertTrue(it, output.matches(it, JSONObject().put("playing", true)))
        }
        assertEquals(2L, output.changes)
        assertTrue(output.matches("SET_PLAYING", issued.put("playing", false)))
        assertTrue(output.matches("BROWSE", issued))
        assertTrue(output.matches("GET_STATE", issued))
    }

    @Test fun malformedRevisionsAreNotLegacyRequests() {
        val output = PlaybackOutput()
        for (v in listOf(JSONObject.NULL, 0, "", " ", true, JSONObject(), "A".repeat(32))) {
            val args = JSONObject().put("outputRevision", v)
            assertFalse(output.matches("PLAY_ITEM", args))
            assertFalse(output.matches("SET_PLAYING", args.put("playing", "true")))
        }
    }

    @Test fun changingOutputWhileWaitingForTheOtherSourceCannotSkipToTheQueueItem() {
        val output = PlaybackOutput()
        val tasks = ArrayDeque<() -> Unit>()
        var active = true
        val replies = mutableListOf<String?>()
        var pauses = 0
        var skips = 0
        fun tap() = output.protect({ true }, { replies.add(it) }) { valid, finish ->
            PlaybackHandoff({ 0L }, { _, task -> tasks.add(task) }, {
                val playback = if (active) HandoffPlayback.ACTIVE else HandoffPlayback.PAUSED
                listOf(HandoffSource("mango", "a", playback, true))
            }, { pauses++ }).prepare("apple", { if (valid()) null else "AUTHORIZATION_DENIED" }) { error ->
                if (error == null && valid()) skips++
                finish(error)
            }
        }
        tap()
        assertEquals(1, pauses)
        output.changed()
        active = false
        tasks.removeFirst()()
        assertEquals(0, skips)
        assertEquals(listOf("OUTPUT_CHANGED"), replies)
        tap()
        assertEquals(1, skips)
        assertEquals(1, pauses)
        assertEquals(listOf("OUTPUT_CHANGED", null), replies)
    }

    @Test fun lateNativePageCannotPublishOrPlayAfterSinkReplacement() {
        val output = PlaybackOutput()
        val replies = mutableListOf<String?>()
        var dispatches = 0
        var unsubscribes = 0
        lateinit var request: SourceRequest<String>
        output.protect({ true }, { replies.add(it) }) { valid, finish ->
            request = SourceRequest({ if (valid()) null else "AUTHORIZATION_DENIED" }, { unsubscribes++ }) { page, error ->
                if (page != null) dispatches++
                finish(error)
            }
        }
        output.changed()
        request.finish("old page", null)
        request.finish("duplicate", null)
        assertEquals(1, unsubscribes)
        assertEquals(0, dispatches)
        assertEquals(listOf("OUTPUT_CHANGED"), replies)
    }

    @Test fun interruptedAdapterMayHaveClickedButCannotRenewOrReplay() {
        for (error in listOf(null, "AUTHORIZATION_DENIED", "UI_ACTION_TIMEOUT", "SOURCE_NOT_READY")) {
            val output = PlaybackOutput()
            val replies = mutableListOf<String?>()
            output.protect({ true }, { replies.add(it) }) { valid, finish ->
                assertTrue(valid())
                output.changed()
                assertFalse(valid())
                finish(error)
                finish(null)
                assertFalse(valid())
            }
            assertEquals(listOf("OUTPUT_CHANGED"), replies)
        }
    }

    @Test fun controllerLossTakesPrecedenceAndUnchangedOutputPreservesSourceErrors() {
        val output = PlaybackOutput()
        val replies = mutableListOf<String?>()
        var approved = true
        output.protect({ approved }, { replies.add(it) }) { valid, finish ->
            finish("STALE_LIBRARY")
            assertFalse(valid())
        }
        output.protect({ approved }, { replies.add(it) }) { valid, finish ->
            approved = false
            output.changed()
            assertFalse(valid())
            finish(null)
        }
        output.protect({ approved }, { replies.add(it) }) { _, _ -> fail("revoked") }
        assertEquals(listOf("STALE_LIBRARY", "AUTHORIZATION_DENIED", "AUTHORIZATION_DENIED"), replies)
    }
}
