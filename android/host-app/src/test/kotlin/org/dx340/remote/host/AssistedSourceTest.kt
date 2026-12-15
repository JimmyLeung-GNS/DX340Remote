package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class AssistedSourceTest {
    @Test fun bothTheReleaseAndTheBuildMustMatchForScreenActions() {
        val apple = AssistedSource.APPLE
        val mango = AssistedSource.MANGO
        assertNull(apple.checkVersion("6.5.3", 1599))
        assertNull(mango.checkVersion("4.1.37", 240))
        assertEquals("UI_VERSION_UNVERIFIED", apple.checkVersion("7.0.3", 1626))
        for ((source, version, build) in listOf(Triple(apple, "6.5.3", 1599L), Triple(mango, "4.1.37", 240L))) {
            assertEquals("UI_VERSION_UNVERIFIED", source.checkVersion(null, build))
            assertEquals("UI_VERSION_UNVERIFIED", source.checkVersion(version, build + 1))
            assertEquals("UI_VERSION_UNVERIFIED", source.checkVersion("different", build))
        }
    }

    @Test fun unverifiedOrMissingAppsNeverSuggestGrantingAccessAndStillAllowOptOut() {
        for (source in AssistedSource.entries) {
            for ((issue, summary) in listOf("UI_VERSION_UNVERIFIED" to "version not verified", "MISSING_SOURCE" to "app missing")) {
                assertTrue(source.canToggle(true, issue))
                assertFalse(source.canToggle(false, issue))
                assertFalse(source.explanation(issue).contains("access", ignoreCase = true))
                assertEquals("off", source.summary(false, issue, true, true))
                for (granted in listOf(false, true)) for (bound in listOf(false, true)) {
                    assertEquals(summary, source.summary(true, issue, granted, bound))
                }
            }
        }
    }

    @Test fun verifiedAppsDistinguishConsentFromBindingAndScreenState() {
        for (source in AssistedSource.entries) {
            assertTrue(source.canToggle(false, null))
            assertEquals("on · Accessibility access needed", source.summary(true, null, false, false))
            assertEquals("on · access not ready", source.summary(true, null, true, false))
            assertEquals("on", source.summary(true, null, true, true))
            assertTrue(source.explanation("UI_SCREEN_UNLOCK_REQUIRED").contains("unlock"))
            assertTrue(source.explanation("UI_PERMISSION_REQUIRED").contains("Companion"))
        }
    }
}
