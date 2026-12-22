package org.dx340.remote.sources

import android.content.Context
import android.database.ContentObserver
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.provider.Settings
import org.json.JSONObject

/** An idle Bluetooth error session can remain on the DX340 after a receiver disconnects. */
internal fun volumeSessionReady(sessions: List<Pair<Boolean, Int?>>, allowPaused: Boolean = false): Boolean =
    sessions.count { it.first } == 1 && sessions.all { (target, state) ->
        if (target) state == PlaybackState.STATE_PLAYING || (allowPaused && state == PlaybackState.STATE_PAUSED)
        else when (state) {
            PlaybackState.STATE_PAUSED, PlaybackState.STATE_STOPPED,
            PlaybackState.STATE_NONE, PlaybackState.STATE_ERROR -> true
            else -> false
        }
    }

/** Public STREAM_MUSIC levels. Only optional local listening checks require active playback. */
class AndroidOutputVolume(context: Context, handler: Handler, sourceKey: () -> String,
    sourceState: () -> Int?, changed: () -> Unit, private val routeChanged: () -> Unit) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val resolver = context.contentResolver

    private val music = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
    private val route = MediaRouteObservation(supportsRouteQuery = Build.VERSION.SDK_INT >= 33)
    private var routeGeneration = 0L

    // Observe on existing state reads and immediately before scoped actions.
    // Android predicts a media route. It cannot identify the amp or gain.
    internal fun observeRoute(): MediaRouteObservation.Reading {
        val ports = if (Build.VERSION.SDK_INT >= 33) runCatching {
            audio.getAudioDevicesForAttributes(music).map { MediaRouteObservation.Port(it.id, it.type) }
        }.getOrNull() else null
        val reading = route.observe(ports)
        if (reading.changed) {
            routeGeneration++
            control.invalidateOutput()
            routeChanged()
        }
        return reading
    }
    fun suggestedLabel(sample: VolumeSample) = volumeOutputLabel(sample.outputType)

    val control: OutputVolume = OutputVolume({
        val currentRoute = observeRoute()
        val inventory = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { "${it.id}:${it.type}:${it.address}" }.sorted().joinToString("|")
        val source = sourceState()
        val playing = source == PlaybackState.STATE_PLAYING && audio.isMusicActive
        val variable = currentRoute.available && !audio.isVolumeFixed
        VolumeSample(sourceKey() + "|" + Build.FINGERPRINT + "|" + inventory + "|" + routeGeneration,
            audio.getStreamVolume(AudioManager.STREAM_MUSIC), audio.getStreamMinVolume(AudioManager.STREAM_MUSIC),
            audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC), variable && playing,
            variable && (playing || source == PlaybackState.STATE_PAUSED), currentRoute.singleType)
    }, { value -> audio.setStreamVolume(AudioManager.STREAM_MUSIC, value, 0) },
        { delay, task -> handler.postDelayed(task, delay) }, changed)
    private val devices = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) = update(addedDevices)
        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) = update(removedDevices)
        private fun update(devices: Array<out AudioDeviceInfo>) {
            if (closed || devices.none { it.isSink }) return
            route.reset()
            routeGeneration++
            routeChanged()
            control.reset()
        }
    }
    // Some DX340 wheel changes do not produce a MediaController callback. Observe the
    // public settings notification without reading any settings or polling a sleeping player.
    private var lastLevel = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
    private var closed = false
    private val levels = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) {
            if (closed) return
            val level = runCatching { audio.getStreamVolume(AudioManager.STREAM_MUSIC) }.getOrNull() ?: return
            val changedRoute = observeRoute().changed
            if (level == lastLevel && !changedRoute) return
            lastLevel = level
            if (!control.busy) changed()
        }
    }
    init {
        audio.registerAudioDeviceCallback(devices, handler)
        runCatching { resolver.registerContentObserver(Settings.System.CONTENT_URI, true, levels) }
    }
    fun state(observed: VolumeSample? = null): JSONObject {
        return runCatching {
            val sample = observed ?: control.sample()
            val proof = control.proof(sample)
            val id = control.levelToken(sample)
            JSONObject().put("current", sample.current).put("minimum", sample.minimum).put("maximum", sample.maximum)
                .putOpt("levelToken", id)
                .put("verified", proof != null).put("profileId", proof?.id ?: JSONObject.NULL)
                .put("verifiedMinimum", proof?.low ?: JSONObject.NULL).put("verifiedMaximum", proof?.high ?: JSONObject.NULL)
                .put("outputLabel", proof?.label ?: if (id != null) suggestedLabel(sample) else JSONObject.NULL)
                .put("reason", if (id != null) "Player volume"
                    else if (proof != null) "Use the confirmed range for this output."
                    else if (control.check != null) "Finish setting the range in Companion."
                    else if (!sample.ready) "Play only the selected app through the player’s own output to adjust volume."
                    else "In Companion, open Phone volume to set a range for this output.")
        }.getOrElse { JSONObject().put("verified", false).put("reason", "Output volume is unavailable. Open Companion on your player.") }
    }
    fun close() {
        closed = true
        runCatching { resolver.unregisterContentObserver(levels) }
        audio.unregisterAudioDeviceCallback(devices)
        control.close()
    }
}

internal fun volumeOutputLabel(type: Int?): String = when (type) {
    AudioDeviceInfo.TYPE_WIRED_HEADPHONES, AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Wired headphones"
    AudioDeviceInfo.TYPE_USB_HEADSET, AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB audio"
    AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, AudioDeviceInfo.TYPE_BLE_HEADSET,
    AudioDeviceInfo.TYPE_BLE_SPEAKER -> "Bluetooth audio"
    AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "Speaker"
    else -> "Player output"
}
