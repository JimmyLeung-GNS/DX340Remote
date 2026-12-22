package org.dx340.remote.sources

import android.media.AudioDeviceInfo
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MediaRouteObservationTest {
    private val wired = MediaRouteObservation.Port(41, AudioDeviceInfo.TYPE_WIRED_HEADSET)
    private val bt = MediaRouteObservation.Port(50, AudioDeviceInfo.TYPE_BLUETOOTH_A2DP)
    private val route = MediaRouteObservation()

    @Test fun stableInventoryWithDifferentTargetsRevokesBothWays() {
        val first = route.observe(listOf(wired))
        assertFalse(first.changed)
        assertEquals("Wired headphones", volumeOutputLabel(first.singleType))
        assertFalse(route.observe(listOf(wired)).changed)
        val switched = route.observe(listOf(bt))
        assertTrue(switched.changed)
        assertEquals("Bluetooth audio", volumeOutputLabel(switched.singleType))
        assertTrue(route.observe(listOf(bt.copy(id = 58))).changed)
        assertTrue(route.observe(listOf(wired)).changed)
    }

    @Test fun orderingOrDuplicateEntriesDoNotProduceAFalseChange() {
        assertNull(route.observe(listOf(wired, bt)).singleType)
        assertFalse(route.observe(listOf(bt, wired, bt)).changed)
        assertTrue(route.observe(listOf(bt)).changed)
        route.reset()
        assertFalse(route.observe(listOf(wired)).changed)
    }

    @Test fun onlyOlderAndroidCanRelyOnTheConnectedInventoryAlone() {
        val older = MediaRouteObservation(supportsRouteQuery = false)
        assertTrue(older.observe(null).available)
        assertTrue(older.observe(emptyList()).available)
        for (empty in listOf(null, emptyList<MediaRouteObservation.Port>())) {
            assertFalse(route.observe(empty).available)
            assertTrue(route.observe(listOf(wired)).available)
            route.reset()
            assertFalse(route.observe(empty).available)
        }
    }

    @Test fun aMissingReadingAfterARealOneBlocksAdjustmentAndRetainsTheBaseline() {
        route.observe(listOf(wired))
        for (missing in listOf(null, emptyList<MediaRouteObservation.Port>())) {
            val next = route.observe(missing)
            assertFalse(next.available)
            assertFalse(next.changed)
            assertNull(next.singleType)
        }
        assertFalse(route.observe(listOf(wired)).changed)
        route.observe(null)
        assertTrue(route.observe(listOf(bt)).changed)
    }

    @Test fun switchWithoutAnAddOrRemoveInvalidatesPendingPlaybackAndLevel() {
        val output = PlaybackOutput()
        var selected = wired
        val writes = mutableListOf<Int>()
        val changes = mutableListOf<String>()
        lateinit var volume: OutputVolume
        fun sample(): VolumeSample {
            val reading = route.observe(listOf(selected))
            if (reading.changed) {
                volume.invalidateOutput()
                output.changed()
            }
            return VolumeSample("wired and bluetooth|${output.changes}", 30, 0, 100,
                ready = true, adjustable = reading.available, outputType = reading.singleType)
        }
        volume = OutputVolume(::sample, writes::add, { _, _ -> fail() }, { changes += "changed" })
        val first = volume.levelToken(sample())!!
        val request = JSONObject().put("outputRevision", output.revision).put("targetVolume", 29)
        assertTrue(output.matches("ADJUST_VOLUME", request))
        output.protect({ true }, { assertEquals("OUTPUT_CHANGED", it) }) { valid, done ->
            selected = bt
            volume.setLevel(29, 30, first, null, { true }) { assertEquals("VOLUME_PROFILE_CHANGED", it) }
            assertFalse(valid())
            assertFalse(output.matches("ADJUST_VOLUME", request))
            assertFalse(output.matches("PLAY_ITEM", request))
            done(null)
        }
        selected = wired
        assertNotEquals(first, volume.levelToken(sample()))
        assertFalse(output.matches("ADJUST_VOLUME", request))
        assertEquals(2L, output.changes)
        assertTrue(writes.isEmpty())
        assertTrue(changes.isEmpty())
    }
}
