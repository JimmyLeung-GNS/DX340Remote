package org.dx340.remote.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class DebugProbeSourceTest {
    private val apple = "com.apple.android.music"
    private val mango = "com.ibasso.music"

    @Test fun appleBaselineLeavesThePhoneOnMango() {
        var live = mango
        val inspected = prepareDebugProbeSource("CHECK_APPLE_QUEUE_BASELINE", apple) { live = it }
        assertEquals(apple, inspected)
        assertEquals(mango, live)
    }

    @Test fun incorrectBaselineRequestCannotChangeSources() {
        val error = assertThrows(IllegalArgumentException::class.java) {
            prepareDebugProbeSource("CHECK_APPLE_QUEUE_BASELINE", mango) { error("Unexpected selection") }
        }
        assertEquals("INVALID_SOURCE", error.message)
    }

    @Test fun pagedQueueStillUsesTheExplicitlyRequestedAdapter() {
        val selections = mutableListOf<String>()
        prepareDebugProbeSource("GET_QUEUE", apple) { selections += it }
        prepareDebugProbeSource("GET_QUEUE", mango) { selections += it }
        assertEquals(listOf(apple, mango), selections)
    }
}
