package org.dx340.remote.host

import org.junit.Assert.assertEquals
import org.junit.Test

class LibraryWakeTest {
    @Test fun requiresLocalOptInAndNeverDismissesAnySecureKeyguard() {
        val values = listOf(true, false)
        for (enabled in values) for (secure in values) for (keyguard in values) for (locked in values) {
            assertEquals(enabled && !secure && !keyguard && !locked,
                LibraryWake.allowed(enabled, secure, keyguard, locked))
        }
    }
}
