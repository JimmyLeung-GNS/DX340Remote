package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class ApplePreviewCaptureTest {
    private var now = 1000L
    private var allowed = true
    private var checked = 0
    private var attempts = 0
    private var delayed: (() -> Unit)? = null
    private var result: String? = null
    private val capture = ApplePreviewCapture({ now }, { delay, task ->
        assertEquals(400L, delay)
        delayed = task
    }, { checked++; allowed }, { result = it })

    @Test fun throttleGetsOneRetryAndFreshGuard() {
        capture.start { attempts++ }
        capture.failed(true, "rate")
        assertEquals(1, attempts)
        assertNull(result)
        now += 400
        delayed!!()
        assertEquals(1, checked)
        assertEquals(2, attempts)
        delayed = null
        capture.failed(true, "again")
        assertNull(delayed)
        assertEquals("again", result)
    }
    @Test fun pageChangeOrRevocationStopsDelayedCapture() {
        capture.start { attempts++ }
        capture.failed(true, "rate")
        allowed = false
        delayed!!()
        assertEquals("unverified", result)
        assertEquals(1, attempts)
    }
    @Test fun aSlowRecheckCannotExtendTheCaptureWindow() {
        val slow = ApplePreviewCapture({ now }, { delay, task -> now += delay; task() },
            { now += 510; true }, { result = it })
        slow.start { attempts++ }
        slow.failed(true, "rate")
        assertEquals(1, attempts)
        assertEquals("timeout", result)
    }

    @Test fun deadlineOrOtherFailureNeverRetries() {
        capture.start { attempts++ }
        capture.failed(false, "denied")
        assertEquals("denied", result)
        assertNull(delayed)
        capture.start { attempts++ }
        now += 600
        capture.failed(true, "late")
        assertEquals("late", result)
        assertNull(delayed)
        capture.start { attempts++ }
        capture.failed(true, "rate")
        now += 910
        delayed!!()
        assertEquals(0, checked)
        assertEquals(3, attempts)
    }
}
