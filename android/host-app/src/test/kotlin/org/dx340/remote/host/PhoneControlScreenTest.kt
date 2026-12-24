package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class PhoneControlScreenTest {
    private fun view(permission: Boolean = true, on: Boolean = true, approved: Boolean = true,
                     running: Boolean = true, restoring: Boolean = false, failed: Boolean = false,
                     advertising: Boolean = true, connected: Int = 0, pending: Boolean = false,
                     joining: Boolean = false, seconds: Long = 0, retrying: Boolean = false) =
        PhoneControlScreen.resolve(permission, on, approved, running, restoring, failed, advertising,
            connected, pending, joining, seconds, retrying)

    @Test fun countsOnlyConnectedRemotesAndKeepsNewPairingClosed() {
        assertEquals("Remote connected", view(connected = 1).title)
        for (count in 2..8) {
            val screen = view(connected = count)
            assertEquals("$count remotes connected", screen.title)
            assertTrue(screen.canLeaveRunning)
            assertNull(screen.request)
            assertFalse(screen.actions(true, true).addPhone)
        }
    }

    @Test fun firstSetupExplainsHiddenSystemPromptsWithoutChangingSavedReconnect() {
        for (screen in listOf(view(approved = false, seconds = 45), view(approved = true, seconds = 20),
            view(approved = false, joining = true))) {
            assertTrue(screen.hint.contains("Swipe down"))
            assertTrue(screen.hint.contains("matching codes"))
            assertNull(screen.request)
        }
        assertFalse(view(joining = true).hint.contains("Swipe down"))
        assertFalse(view(pending = true, seconds = 12).hint.contains("Swipe down"))
    }

    @Test fun leavingTheWindowWorksForSavedControlWithAndWithoutAPhonePresent() {
        assertTrue(view().canLeaveRunning)
        assertTrue(view(connected = 1).canLeaveRunning)
        assertTrue(view(on = false, advertising = false, failed = true).canLeaveRunning)
        assertTrue(view(restoring = true, advertising = false, retrying = true).canLeaveRunning)
    }

    @Test fun leaveRunningCannotObscureFirstSetupApprovalOrRestart() {
        for (case in listOf(view(permission = false), view(approved = false), view(running = false),
            view(restoring = true), view(failed = true), view(advertising = false), view(joining = true),
            view(seconds = 15), view(pending = true), view(connected = 1, pending = true),
            view(on = false, running = false), view(retrying = true, approved = false))) {
            assertFalse(case.toString(), case.canLeaveRunning)
        }
    }

    @Test fun backgroundAndNewEnrollmentNeverShareThePrimaryButton() {
        val ready = view().actions(canClose = true, bluetoothOn = true)
        assertTrue(ready.close)
        assertNull(ready.request)
        assertTrue(ready.addPhone)
        for (screen in listOf(view(connected = 1), view(retrying = true, advertising = false))) {
            assertEquals(PhoneControlScreen.Actions(true, null, false), screen.actions(true, true))
        }
        for (screen in listOf(view(approved = false), view(pending = true),
                view(running = false, approved = false))) {
            assertEquals(PhoneControlScreen.Actions(false, "PAIR", false), screen.actions(true, true))
        }
    }

    @Test fun leavingDoesNotHideARequiredRadioOrSetupAction() {
        assertEquals(PhoneControlScreen.Actions(false, "RADIO", false), view(on = false).actions(true, false))
        for (screen in listOf(view(permission = false), view(failed = true), view(running = false))) {
            assertEquals(PhoneControlScreen.Actions(false, "START", false), screen.actions(true, true))
        }
        for (screen in listOf(view(joining = true), view(restoring = true), view(seconds = 20),
                view(pending = true, seconds = 5), view(connected = 1, seconds = 1))) {
            assertEquals(PhoneControlScreen.Actions(false, null, false), screen.actions(true, true))
        }
    }

    @Test fun homeClosesOnlyAnUnattendedReadyScreen() {
        for (ready in listOf(view(), view(connected = 1), view(on = false),
                view(retrying = true, advertising = false))) {
            assertTrue(VisibleControl.finishOnLeave(ready.canLeaveRunning, false, false, false))
            assertFalse(VisibleControl.finishOnLeave(ready.canLeaveRunning, true, false, false))
            assertFalse(VisibleControl.finishOnLeave(ready.canLeaveRunning, false, true, false))
            assertFalse(VisibleControl.finishOnLeave(ready.canLeaveRunning, false, false, true))
        }
        for (setup in listOf(view(approved = false), view(pending = true), view(seconds = 15),
                view(failed = true), view(restoring = true), view(joining = true), view(running = false))) {
            assertFalse(VisibleControl.finishOnLeave(setup.canLeaveRunning, false, false, false))
        }
    }

    @Test fun realRadioStateTakesPriorityAndNeverStartsUnexpectedPairing() {
        assertEquals("Allow Bluetooth", view(permission = false, on = false).action)
        assertEquals("RADIO", view(on = false, failed = true).request)
        assertEquals("START", view(on = false, running = false).request)
        assertEquals("PAIR", view(on = false, running = false, approved = false).request)
        assertEquals("Enable phone control", view(running = false).action)
        assertNull(view(running = false, restoring = true).request)
    }

    @Test fun connectedOrStartingCannotOfferImpossibleNewEnrollment() {
        assertNull(view(connected = 1, seconds = 42).action)
        assertNull(view(joining = true).action)
        assertNull(view(advertising = false).action)
        assertEquals("START", view(failed = true).request)
        assertEquals("PAIR", view().request)
        assertEquals("Set up first phone", view(approved = false).action)
    }

    @Test fun reopeningAnEnabledPlayerCanListenBeforeBluetoothComesOn() {
        for (on in listOf(false, true)) {
            assertEquals("RESUME", VisibleControl.request(true, true, on, false, false, false, null))
            assertNull(VisibleControl.request(false, true, on, false, false, false, null))
            assertNull(VisibleControl.request(true, false, on, false, false, false, null))
            assertNull(VisibleControl.request(true, true, on, true, false, false, null))
            assertNull(VisibleControl.request(true, true, on, false, true, false, null))
            assertNull(VisibleControl.request(true, true, on, false, false, true, null))
        }
        assertNull(VisibleControl.request(false, true, false, false, false, false, "PAIR"))
        assertEquals("PAIR", VisibleControl.request(false, true, true, false, false, false, "PAIR"))
        assertNull(VisibleControl.request(true, true, true, true, false, false, "RADIO"))
        assertNull(VisibleControl.request(false, true, true, false, false, false, "PLAY_ITEM"))
    }

    @Test fun automaticRecoveryNeedsNoTapAndYieldsToRadioAndPermissionLoss() {
        val retry = view(restoring = true, advertising = false, retrying = true)
        assertEquals("Restoring phone control", retry.title)
        assertNull(retry.action)
        assertNull(retry.request)
        assertEquals("Turn on Bluetooth", view(on = false, retrying = true).action)
        assertEquals("Allow Bluetooth", view(permission = false, retrying = true).action)
        assertEquals("Restart phone control", view(failed = true).action)
    }

    @Test fun reviewRequestTakesPriorityAndExpiredApprovalNeedsLocalReopen() {
        assertEquals("Approve your phone", view(pending = true, seconds = 12).title)
        assertNull(view(pending = true, seconds = 1).action)
        assertEquals("Reopen phone setup", view(pending = true).action)
        assertEquals("PAIR", view(pending = true).request)
    }
}
