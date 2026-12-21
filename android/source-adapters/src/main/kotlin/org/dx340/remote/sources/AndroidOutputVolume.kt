package org.dx340.remote.sources

import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import org.json.JSONObject

/** An idle Bluetooth error session can remain on the DX340 after a receiver disconnects. */
internal fun volumeSessionReady(sessions: List<Pair<Boolean, Int?>>): Boolean =
    sessions.count { it.first } == 1 && sessions.all { (target, state) ->
        if (target) state == PlaybackState.STATE_PLAYING
        else when (state) {
            PlaybackState.STATE_PAUSED, PlaybackState.STATE_STOPPED,
            PlaybackState.STATE_NONE, PlaybackState.STATE_ERROR -> true
            else -> false
        }
    }

/** Public STREAM_MUSIC API only; output labels are explicitly confirmed by a listener. */
class AndroidOutputVolume(context: Context, handler: Handler, sourceKey: () -> String,
    sourceReady: () -> Boolean, changed: () -> Unit, private val routeChanged: () -> Unit) {
    private val audio = context.getSystemService(AudioManager::class.java)
    val control = OutputVolume({
        val inventory = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { "${it.id}:${it.type}:${it.address}" }.sorted().joinToString("|")
        VolumeSample(sourceKey() + "|" + Build.FINGERPRINT + "|" + inventory,
            audio.getStreamVolume(AudioManager.STREAM_MUSIC), audio.getStreamMinVolume(AudioManager.STREAM_MUSIC),
            audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC), !audio.isVolumeFixed && audio.isMusicActive && sourceReady())
    }, { value -> audio.setStreamVolume(AudioManager.STREAM_MUSIC, value, 0) },
        { delay, task -> handler.postDelayed(task, delay) }, changed)
    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) = update(addedDevices)
        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) = update(removedDevices)
        private fun update(devices: Array<out AudioDeviceInfo>) {
            control.reset()
            if (devices.any { it.isSink }) routeChanged()
        }
    }
    init { audio.registerAudioDeviceCallback(devices, handler) }
    fun state(observed: VolumeSample? = null): JSONObject {
        return runCatching {
            val sample = observed ?: control.sample(); val proof = control.proof(sample)
            JSONObject().put("current", sample.current).put("minimum", sample.minimum).put("maximum", sample.maximum)
                .put("verified", proof != null).put("profileId", proof?.id ?: JSONObject.NULL)
                .put("verifiedMinimum", proof?.low ?: JSONObject.NULL).put("verifiedMaximum", proof?.high ?: JSONObject.NULL)
                .put("outputLabel", proof?.label ?: JSONObject.NULL)
                .put("reason", if (proof != null) "Use the confirmed range for this output."
                    else if (control.check != null) "Finish setting the range in Companion."
                    else if (!sample.ready) "Play only the selected app through the player’s own output to adjust volume."
                    else "In Companion, open Phone volume to set a range for this output.")
        }.getOrElse { JSONObject().put("verified", false).put("reason", "Output volume is unavailable. Open the DX340 companion.") }
    }
    fun close() { audio.unregisterAudioDeviceCallback(devices); control.close() }
}
