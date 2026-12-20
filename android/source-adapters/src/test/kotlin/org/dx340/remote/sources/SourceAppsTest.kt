package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class SourceAppsTest {
    private val live = SourceApp(enabled = true, version = "7.1", code = 4L, updated = 15L)
    private val installed = mutableMapOf("apple" to live)
    private val reads = mutableListOf<String>()
    private val apps = SourceApps(listOf("mango", "apple")) { name ->
        reads.add(name)
        installed[name]
    }

    @Test fun missingAndDisabledAppsCannotAdvertiseMusicOrRetainStaleVersionCapabilities() {
        val missing = apps["mango"]
        assertFalse(missing.available)
        assertEquals("missing", missing.availability)
        assertEquals("not installed", missing.versionLabel)
        assertEquals("Mango Player is unavailable on this player.", missing.reason("Mango Player"))
        installed["apple"] = live.copy(enabled = false)
        assertEquals(setOf("apple"), apps.refresh())
        val disabled = apps["apple"]
        assertFalse(disabled.available)
        assertEquals("disabled", disabled.availability)
        assertEquals("7.1", disabled.versionLabel)
        assertEquals("Apple Music is disabled on this player.", disabled.reason("Apple Music"))
        for (app in listOf(missing, disabled)) {
            val caps = app.unavailableCapabilities("App")
            assertFalse(caps.getBoolean("canBrowse"))
            assertFalse(caps.getBoolean("canPlay"))
            assertFalse(caps.has("restartCurrent"))
            assertFalse(caps.optBoolean("canWakeForLibrary"))
            assertFalse(caps.optBoolean("canPlayMusicFile"))
            assertFalse(caps.optBoolean("canAdjustVolume"))
            assertTrue(caps.getString("reason").isNotBlank())
        }
    }

    @Test fun anEnabledAppDoesNotNeedAVersionNameForDiscovery() {
        for (label in listOf(null, "", "   ")) {
            installed["mango"] = live.copy(version = label)
            apps.refresh()
            assertTrue(apps["mango"].available)
            assertEquals("available", apps["mango"].availability)
            assertEquals("unknown", apps["mango"].versionLabel)
            assertEquals(label, apps["mango"].version)
        }
    }

    @Test fun ordinaryStateReadsNeverScanPackagesAndUnlistedNamesAreNotProbed() {
        repeat(100) {
            assertTrue(apps["apple"].available)
            assertFalse(apps["other"].available)
        }
        assertEquals(listOf("mango", "apple"), reads)
        assertTrue(apps.refresh().isEmpty())
        assertEquals(4, reads.size)
    }

    @Test fun aCommandChecksOnlyItsOwnAppWithoutRetiringTheOtherLibrary() {
        installed.remove("apple")
        installed["mango"] = live
        reads.clear()
        assertEquals(setOf("mango"), apps.refresh("mango"))
        assertTrue(apps.refresh("other").isEmpty())
        assertEquals(listOf("mango"), reads)
        assertTrue(apps["apple"].available)
        assertEquals(setOf("apple"), apps.refresh())
    }

    @Test fun aReplacementWithTheSameLabelIsStillANewLibrary() {
        installed["apple"] = live.copy(updated = 16L)
        assertEquals(setOf("apple"), apps.refresh())
        installed["apple"] = live.copy(updated = 16L, code = 5L)
        installed["mango"] = live
        assertEquals(setOf("apple", "mango"), apps.refresh())
        installed.remove("mango")
        assertEquals(setOf("mango"), apps.refresh())
        assertTrue(apps.refresh().isEmpty())
    }

    @Test fun aPackageReadFailureDoesNotLeaveThePreviousAppEnabledOrHideTheOtherApp() {
        var fault = false
        val catalog = SourceApps(listOf("mango", "apple")) { name ->
            if (fault && name == "mango") throw SecurityException()
            live
        }
        fault = true
        assertEquals(setOf("mango"), catalog.refresh())
        assertFalse(catalog["mango"].available)
        assertTrue(catalog["apple"].available)
        fault = false
        assertEquals(setOf("mango"), catalog.refresh())
        assertTrue(catalog["mango"].available)
    }
}
