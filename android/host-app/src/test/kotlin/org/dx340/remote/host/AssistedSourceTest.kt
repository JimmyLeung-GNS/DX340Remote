package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class AssistedSourceTest {
    @Test fun bothTheReleaseAndTheBuildMustMatchForScreenActions() {
        val apple = AssistedSource.APPLE
        val mango = AssistedSource.MANGO
        assertNull(apple.checkVersion("6.5.3", 1599))
        assertNull(apple.checkVersion("7.1.0", 1635))
        assertEquals("UI_VERSION_UNVERIFIED", apple.checkVersion("6.5.3", 1635))
        assertEquals("UI_VERSION_UNVERIFIED", apple.checkVersion("7.1.0", 1599))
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

    @Test fun savedGrantWithNoServiceOffersRecoveryOnlyForAnEnabledSupportedSource() {
        for (source in AssistedSource.entries) {
            assertTrue(source.phoneHint("UI_PERMISSION_REQUIRED", true).contains("Manage browsing"))
            assertFalse(source.phoneHint("UI_PERMISSION_REQUIRED", false).contains("isn’t running"))
            assertTrue(source.accessHelp(true, null, true, false)!!.contains("off and on again"))
            assertFalse(source.accessHelp(true, null, false, false)!!.contains("off and on again"))
            assertNull(source.accessHelp(true, null, true, true))
            assertNull(source.accessHelp(false, null, true, false))
            for (issue in listOf("UI_VERSION_UNVERIFIED", "MISSING_SOURCE")) {
                assertNull(source.accessHelp(true, issue, true, false))
                assertNull(source.accessHelp(true, issue, false, false))
            }
        }
    }

    @Test fun recoveryMessageNamesOnlyTheAffectedAccessibilityService() {
        val mango = AssistedSource.MANGO.accessHelp(true, null, true, false)!!
        assertTrue(mango.contains("DX340 Mango browsing"))
        assertFalse(mango.contains("Apple Music"))
        val apple = AssistedSource.APPLE.accessHelp(true, null, true, false)!!
        assertTrue(apple.contains("DX340 Apple Music browsing"))
        assertFalse(apple.contains("Mango"))
        for (issue in listOf(null, "UI_MODE_DISABLED", "UI_SCREEN_UNLOCK_REQUIRED", "UI_VERSION_UNVERIFIED", "MISSING_SOURCE")) {
            assertEquals(AssistedSource.MANGO.explanation(issue), AssistedSource.MANGO.phoneHint(issue, true))
        }
    }

    @Test fun verifiedAppsDistinguishConsentFromBindingAndScreenState() {
        for (source in AssistedSource.entries) {
            assertTrue(source.canToggle(false, null))
            assertEquals("needs access", source.summary(true, null, false, false))
            assertEquals("inactive", source.summary(true, null, true, false))
            assertEquals("on", source.summary(true, null, true, true))
            assertTrue(source.explanation("UI_SCREEN_UNLOCK_REQUIRED").contains("unlock"))
            assertTrue(source.explanation("UI_PERMISSION_REQUIRED").contains("Companion"))
        }
    }
}
