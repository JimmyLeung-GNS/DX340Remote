package org.dx340.remote.controller

import org.junit.Assert.*
import org.junit.Test

class RemoteNoticeTest {
    @Test fun onlyAnAuthorizedSessionClaimsToBeConnected() {
        val linked = RemoteNotice.message("connected")
        assertEquals("Connected to your player", linked)
        for (phase in listOf("searching", "connecting", "waiting", "retrying", "approval", "busy", "switching", "moved", "failed", "idle"))
            assertNotEquals(linked, RemoteNotice.message(phase))
        assertFalse(RemoteNotice.message("private details").contains("private"))
    }

    @Test fun showsWhereAnOwnerActionIsNeeded() {
        assertTrue(RemoteNotice.message("busy").contains("Remote"))
        assertEquals("Switching control to this phone", RemoteNotice.message("switching"))
        assertTrue(RemoteNotice.message("approval").contains("on your player"))
        assertTrue(RemoteNotice.message("waiting").startsWith("Waiting"))
    }
}
