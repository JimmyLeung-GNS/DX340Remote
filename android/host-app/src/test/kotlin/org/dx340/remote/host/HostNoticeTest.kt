package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class HostNoticeTest {
    @Test fun staleEventsCannotClaimControlDuringAnOutage() {
        assertEquals(HostNotice.OFF, HostNotice.message(false, false, true, true, 1, true))
        assertEquals(HostNotice.STARTING, HostNotice.message(true, false, false, false, 1, false))
        assertTrue(HostNotice.message(true, true, true, false, 0, false).startsWith("Restoring"))
        assertTrue(HostNotice.message(true, false, true, false, 0, false).contains("restart"))
    }

    @Test fun advertisingAndIncomingRequestsAreDifferentFromAuthorization() {
        assertEquals("2 remotes connected", HostNotice.message(true, false, false, true, 2, false))
        assertEquals("Remote connected", HostNotice.message(true, false, false, true, 1, false))
        assertEquals("Ready for phone control", HostNotice.message(true, false, false, true, 0, false))
        assertTrue(HostNotice.message(true, false, false, true, 0, true).contains("review"))
    }
}
