package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class StateChangesTest {
    @Test fun eachReaderNeedsTheMatchingPlayingStateBeforeTheFirstMangoSecond() {
        val a = "a".repeat(64)
        val b = "b".repeat(64)
        fun item(key: String?, source: String = "com.ibasso.music", playing: Boolean = true,
                 playback: Int = 3) = StateSample(JSONObject().put("source", source).put("playing", playing)
            .put("playbackState", playback).put("position", 0L).put("lyricsClockKey", key), 0L, 12L)
        val phone = StateChanges()
        val watch = StateChanges(watchUpdates = true, watchLyrics = true)
        val oldWatch = StateChanges(watchUpdates = true)
        assertFalse(phone.canDeliverMangoTime(a))
        for (reader in listOf(phone, watch, oldWatch)) reader.full(item(a))
        assertTrue(phone.canDeliverMangoTime(a))
        assertTrue(watch.canDeliverMangoTime(a))
        assertFalse(oldWatch.canDeliverMangoTime(a))
        assertFalse(watch.canDeliverMangoTime(b))
        phone.push(item(b))
        assertTrue(phone.canDeliverMangoTime(b))
        assertFalse(phone.canDeliverMangoTime(a))
        assertFalse(watch.canDeliverMangoTime(b))
        watch.push(item(b))
        assertTrue(watch.canDeliverMangoTime(b))
        for (bad in listOf(item(null), item(b, playing = false), item(b, playback = 2),
                item(b, source = "com.apple.android.music"), item("bad"))) {
            for (reader in listOf(phone, watch)) {
                reader.full(bad)
                assertFalse(reader.canDeliverMangoTime(b))
                assertFalse(reader.canDeliverMangoTime("bad"))
            }
        }
    }

    @Test fun dimmedWatchNeedsTheWakeReadEvenWhenTheRevisionSurvives() {
        val key = "e".repeat(64)
        val watch = StateChanges(watchUpdates = true, watchLyrics = true)
        val sample = StateSample(JSONObject().put("source", "com.ibasso.music").put("playing", true)
            .put("playbackState", 3).put("position", 1_200).put("lyricsClockKey", key), 1_200L, 10)
        val revision = watch.full(sample).getString("watchRevision")
        assertTrue(watch.canDeliverMangoTime(key))
        watch.dim()
        assertFalse(watch.canDeliverMangoTime(key))
        assertNull(watch.push(sample))
        watch.full(sample)
        assertFalse(watch.canDeliverMangoTime(key))
        assertFalse(watch.read(sample, revision).has("state"))
        assertTrue(watch.canDeliverMangoTime(key))
    }

    @Test fun independentFileEncodingsNeverModifyTheSharedResultOrTheExplicitVersion() {
        val older = StateChanges(watchUpdates = true, watchLyrics = true)
        val newer = StateChanges(musicLyricsZlib = true)
        val original = "[00:01]Synthetic marker\n".repeat(128)
        val data = JSONObject().put("format", "music-lrc").put("key", "e".repeat(64))
            .put("text", original).put("excerpt", false).put("version", "d".repeat(32))
        val packed = newer.lyricPayload(data)
        assertEquals("music-lrc-zlib", packed.getString("format"))
        assertEquals(5, packed.length())
        assertEquals(original, org.dx340.remote.protocol.MusicLyricCompression.unpack(packed.getString("zlib")))
        assertEquals(data.get("key"), packed.get("key"))
        assertEquals(data.get("version"), packed.get("version"))
        assertFalse(packed.getBoolean("excerpt"))
        assertFalse(packed.has("text"))
        assertSame(data, older.lyricPayload(data))
        assertEquals(original, data.getString("text"))
        assertSame(data, newer.lyricPayload(data.put("excerpt", true)))
        assertSame(data, newer.lyricPayload(data.put("excerpt", false).put("format", "music-versions")))
    }

    private fun state(position: Long, level: Int = 35) = JSONObject()
        .put("source", "music").put("sourceEpoch", "a").put("position", position)
        .put("playing", true).put("volume", JSONObject().put("current", level))

    private fun sample(progress: Long = 1000, level: Int = 35) = StateSample(state(progress, level), 1000, 42)

    @Test fun mangoWakeSkipsOnlyProjectedPositionsOnPhoneAndBothWatchProfiles() {
        val song = MusicLyrics.Song("a", "Song", "Artist", "Album", 264_000, 7, 1)
        val clock = MangoPlaybackClock()
        val start = MangoPlaybackClock.Tick(song.item, 30_604, 10_000)
        fun current(tick: MangoPlaybackClock.Tick, title: String = song.title): StateSample {
            val anchor = clock.observation(song, tick, tick.updatedAt)
            return StateSample(state(tick.position).put("title", title).put("source", "com.ibasso.music")
                .put("playbackState", 3).put("lyricsClockKey", "2".repeat(64)), anchor.position, anchor.updatedAt)
        }
        val later = start.copy(position = 32_494, updatedAt = 11_890)
        val last = start.copy(position = 33_341, updatedAt = 12_737)
        for (updates in listOf(StateChanges(), StateChanges(true), StateChanges(true, true))) {
            clock.playback(start, song, start.updatedAt)
            val first = updates.full(current(start))
            assertNull(updates.push(current(later)))
            assertNull(updates.push(current(last)))
            val reply = updates.full(current(last))
            assertEquals(33_341L, reply.getLong("position"))
            assertEquals(first.optString("watchRevision"), reply.optString("watchRevision"))
            assertNotNull(updates.push(current(last, "New song")))
            assertNotNull(updates.push(current(last)))
            val sought = last.copy(position = last.position - 1)
            assertNotNull(updates.push(current(sought)))
            assertNotNull(updates.push(current(last)))
            clock.playback(last, song, last.updatedAt)
            // A real callback is fresh evidence even at the exact projected time.
            assertNotNull(updates.push(current(last)))
        }
    }

    @Test fun refreshesDontBroadcastExtrapolationOrModifyTheDirectResponse() {
        val changes = StateChanges()
        assertNotNull(changes.push(sample()))
        val direct = sample(3900)
        assertNull(changes.push(direct))
        assertEquals(3900L, direct.state.getLong("position"))
        assertNotNull(changes.push(sample(4000, 34)))
        assertNull(changes.push(sample(5000, 34)))
        assertNotNull(changes.push(StateSample(state(5010, 34), 5010, 81)))
        assertNotNull(changes.push(StateSample(state(5010, 34).put("playing", false), 5010, 81)))
    }

    @Test fun changesToOutputSourceAndSessionAndActualPausedSeeksAreVisible() {
        val changes = StateChanges()
        fun push(state: JSONObject, p: Long? = 1, time: Long? = 1) = changes.push(StateSample(state, p, time))
        assertNotNull(push(state(1)))
        assertNotNull(push(state(1).put("outputRevision", "wired")))
        assertNotNull(push(state(1).put("outputRevision", "line")))
        assertNotNull(push(state(1).put("sourceEpoch", "b")))
        assertNotNull(push(state(1).put("source", "next")))
        val paused = state(4).put("playing", false)
        assertNotNull(push(paused, 4, 2))
        assertNotNull(push(paused.put("position", 5), 5, 2))
        assertNull(push(paused, 5, 2))
        assertNotNull(push(paused, null, null))
        assertNotNull(push(paused.put("position", 6), null, null))
    }

    @Test fun grantsAndOverlappingReadsDoNotHideAChangeFromAnotherScreen() {
        val phone = StateChanges()
        val tablet = StateChanges()
        val first = sample()
        val changed = sample(level = 34)
        phone.full(first)
        tablet.full(changed)
        assertNull(phone.push(first))
        assertNotNull(tablet.push(first))
        assertTrue(phone.read(changed, "ignored").has("state"))
        assertNotNull(tablet.push(changed))
        assertNull(phone.push(changed))
        phone.dim()
        assertNotNull(phone.push(first)) // old clients never silently lose their subscription
    }

    @Test fun sleepingWatchSkipsOnlyItsOwnPushesAndReceivesChangedStateOnWake() {
        val watch = StateChanges(watchUpdates = true)
        val phone = StateChanges()
        val original = sample()
        val key = watch.full(original).getString("watchRevision")
        assertFalse(original.state.has("watchRevision"))
        assertFalse(phone.full(original).has("watchRevision"))
        assertNull(watch.push(original))
        watch.dim()
        val quieter = sample(level = 34)
        assertNull(watch.push(quieter))
        assertNotNull(phone.push(quieter))
        val awakened = watch.read(quieter, key).getJSONObject("state")
        assertEquals(34, awakened.getJSONObject("volume").getInt("current"))
        assertNotEquals(key, awakened.getString("watchRevision"))
        assertNull(watch.push(quieter))
        assertNotNull(watch.push(original))
    }

    @Test fun onlyAnExactMatchOnTheSameLinkCanUseOneShortRead() {
        val watch = StateChanges(true)
        val first = sample()
        val key = watch.full(first).getString("watchRevision")
        val other = StateChanges(true)
        val otherKey = other.full(first).getString("watchRevision")
        assertNotEquals(key, otherKey)
        assertTrue(other.read(first, key).has("state"))
        assertTrue(watch.read(first, null).has("state"))
        assertTrue(watch.read(first, "expired").has("state"))
        watch.dim()
        val awake = watch.read(sample(3800), key)
        assertEquals(2, awake.length())
        assertEquals(key, awake.getString("watchRevision"))
        assertEquals(3800L, awake.getLong("position"))
        assertNotNull(watch.push(sample(level = 34)))
        assertTrue(watch.read(first, key).has("state")) // changed and reverted
    }

    @Test fun routeAndCapabilityChangesAlwaysRefreshTheEntireScreen() {
        for ((field, value) in mapOf("source" to "other", "sourceEpoch" to "b",
                "playing" to false, "title" to "another", "outputRevision" to "new",
                "volume" to JSONObject().put("current", 35).put("levelToken", "new"),
                "capabilities" to JSONObject().put("canPlay", false))) {
            val watch = StateChanges(true)
            val key = watch.full(sample()).getString("watchRevision")
            watch.dim()
            val next = StateSample(state(1000).put(field, value), 1000, 42)
            assertTrue(field, watch.read(next, key).has("state"))
        }
    }

    @Test fun aLateCommandReplyDoesNotResumeAnIdleWatch() {
        val watch = StateChanges(true)
        watch.full(sample())
        watch.dim()
        val key = watch.full(sample(level = 34)).getString("watchRevision")
        assertNull(watch.push(sample()))
        assertTrue(watch.read(sample(), key).has("state"))
        assertNotNull(watch.push(sample(level = 34)))
    }

    @Test fun phoneOnlyAccessibilityChangesDoNotSendUpdatesToAnAwakeWatch() {
        val watch = StateChanges(true)
        val phone = StateChanges()
        fun media(ready: Boolean): StateSample {
            val caps = JSONObject().put("canPause", true).put("canPlay", true)
                .put("canBrowse", ready).put("canPlayItem", ready).put("canReadCovers", ready)
                .put("canWakeForLibrary", ready).put("appleGridReturn", ready)
                .put("canReadQueue", ready).put("reason", if (ready) "ready" else "unavailable")
            return StateSample(state(1000).put("source", "com.apple.android.music")
                .put("capabilities", caps).put("lyricsKey", if (ready) "lyrics" else JSONObject.NULL)
                .put("artworkKey", if (ready) "cover" else JSONObject.NULL), 1000, 42)
        }
        val ready = media(true)
        val restricted = media(false)
        val original = watch.full(ready)
        val revision = original.getString("watchRevision")
        assertFalse(original.has("lyricsKey"))
        assertFalse(original.has("artworkKey"))
        assertFalse(original.getJSONObject("capabilities").has("canBrowse"))
        assertTrue(original.getJSONObject("capabilities").getBoolean("canPause"))
        assertTrue(phone.full(ready).has("lyricsKey"))
        assertNull(watch.push(restricted))
        assertFalse(phone.push(restricted)!!.getJSONObject("capabilities").getBoolean("canBrowse"))
        assertNull(watch.push(ready))
        assertTrue(phone.push(ready)!!.getJSONObject("capabilities").getBoolean("canBrowse"))
        assertEquals(revision, watch.read(restricted, revision).getString("watchRevision"))
    }

    @Test fun lyricsWatchHasOnlyAnAuthorizedFileKeyAndInvalidatesShortRepliesOnChange() {
        val watch = StateChanges(watchUpdates = true, watchLyrics = true)
        val legacy = StateChanges(true)
        fun song(key: String, access: Boolean = true, playback: Int = 3) = StateSample(
            state(1000).put("source", "com.apple.android.music").put("playbackState", playback)
                .put("capabilities", JSONObject().put("canReadMusicLyrics", access))
                .put("musicLyricsKey", key).put("lyricsKey", "panel").put("lyricsClockKey", "clock")
                .put("text", "private").put("artworkKey", "cover"), 1000, 42)
        val a = song("a".repeat(64))
        val original = watch.full(a)
        assertEquals("a".repeat(64), original.getString("musicLyricsKey"))
        for (field in listOf("lyricsKey", "lyricsClockKey", "text", "artworkKey")) assertFalse(original.has(field))
        assertFalse(legacy.full(a).has("musicLyricsKey"))
        assertTrue(StateChanges().full(a).has("lyricsKey"))
        val revision = original.getString("watchRevision")
        assertEquals(2, watch.read(a, revision).length())
        watch.dim()
        val b = song("b".repeat(64))
        assertNull(watch.push(b))
        assertEquals("b".repeat(64), watch.read(b, revision).getJSONObject("state").getString("musicLyricsKey"))
        assertFalse(watch.push(song("b".repeat(64), false))!!.has("musicLyricsKey"))
        assertFalse(watch.full(song("x".repeat(64))).has("musicLyricsKey"))
        assertFalse(watch.full(song("c".repeat(64), playback = 1)).has("musicLyricsKey"))
        assertTrue(watch.full(song("c".repeat(64), playback = 2)).has("musicLyricsKey"))
        val clock = song("d".repeat(64), false)
        clock.state.put("lyricsClockKey", "f".repeat(64))
        val phoneOffer = watch.full(StateSample(clock.state, 1000, 42))
        assertFalse(phoneOffer.has("musicLyricsKey"))
        assertEquals("f".repeat(64), phoneOffer.getString("lyricsClockKey"))
        assertFalse(legacy.full(clock).has("lyricsClockKey"))
    }

    @Test fun mangoAdjacencyAndEveryWatchActionGuardSurviveTheSmallerSnapshot() {
        val watch = StateChanges(true)
        val actions = listOf("canPlay", "canPause", "canNext", "canPrevious", "restartCurrent",
            "canAdjustVolume", "canPlayNativeItem", "canReadQueue")
        fun mango(denied: String? = null, revision: String = "first"): StateSample {
            val caps = JSONObject()
            for (action in actions) caps.put(action, action != denied)
            return StateSample(state(1000).put("source", "com.ibasso.music").put("playing", false)
                .put("playbackState", 2).put("outputRevision", "wired")
                .put("capabilities", caps).put("mangoAdjacent", JSONObject().put("revision", revision)
                    .put("next", true).put("previous", false)), 1000, 42)
        }
        val shown = watch.full(mango())
        assertEquals("wired", shown.getString("outputRevision"))
        assertEquals(2, shown.getInt("playbackState"))
        assertEquals("first", shown.getJSONObject("mangoAdjacent").getString("revision"))
        for (action in actions) {
            assertTrue(shown.getJSONObject("capabilities").getBoolean(action))
            assertFalse(watch.push(mango(action))!!.getJSONObject("capabilities").getBoolean(action))
            assertNotNull(watch.push(mango()))
        }
        assertNotNull(watch.push(mango(revision = "second")))
    }
}
