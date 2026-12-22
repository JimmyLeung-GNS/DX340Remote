package org.dx340.remote.sources

import android.media.AudioDeviceInfo
import org.junit.Assert.assertEquals
import org.junit.Test

class VolumeLabelTest {
    @Test fun genericLabelsNeverNeedTheNameOrAddressOfADevice() {
        assertEquals("Wired headphones", volumeOutputLabel(AudioDeviceInfo.TYPE_WIRED_HEADSET))
        assertEquals("Wired headphones", volumeOutputLabel(AudioDeviceInfo.TYPE_WIRED_HEADPHONES))
        assertEquals("USB audio", volumeOutputLabel(AudioDeviceInfo.TYPE_USB_DEVICE))
        assertEquals("Bluetooth audio", volumeOutputLabel(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP))
        assertEquals("Speaker", volumeOutputLabel(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER))
        for (type in listOf(null, -1, AudioDeviceInfo.TYPE_UNKNOWN, AudioDeviceInfo.TYPE_BUS)) {
            assertEquals("Player output", volumeOutputLabel(type))
        }
    }
}
