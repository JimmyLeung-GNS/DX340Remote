package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class HostNoticeTest {
    @Test fun staleEventsCannotClaimControlDuringAnOutage() {
        assertEquals(HostNotice.OFF, HostNotice.message(false, false, true, true, true, true))
        assertEquals(HostNotice.STARTING, HostNotice.message(true, false, false, false, true, false))
        assertTrue(HostNotice.message(true, true, true, false, false, false).startsWith("Restoring"))
        assertTrue(HostNotice.message(true, false, true, false, false, false).contains("restart"))
    }

    @Test fun advertisingAndIncomingRequestsAreDifferentFromAuthorization() {
        assertEquals("Phone connected", HostNotice.message(true, false, false, true, true, false))
        assertEquals("Ready for phone control", HostNotice.message(true, false, false, true, false, false))
        assertTrue(HostNotice.message(true, false, false, true, false, true).contains("review"))
    }
}
