package org.dx340.remote.sources

import android.media.session.PlaybackState
import org.json.JSONObject
import java.util.UUID

/**
 * Idle Mango can restart the current song on Previous or stall on Next.
 * Offer a distinct, explicit Play action. Only the host chooses the media ID.
 * Keep at most three rows, never a retained MediaController or a whole queue.
 */
internal class MangoAdjacent {
    companion object {
        fun eligible(state: Int?) = state == PlaybackState.STATE_PAUSED || MangoResume.stalled(state)
    }
    data class Origin(val epoch: String, val output: String, val track: MangoResume.Track, val updated: Long, val state: Int)
    data class Window(val revision: String, val size: Int, val previous: MangoResume.Row?,
                      val current: MangoResume.Row, val next: MangoResume.Row?)

    private data class Offer(val origin: Origin, val window: Window,
                             val previous: MangoNativePlaybackId.Target?, val next: MangoNativePlaybackId.Target?,
                             val revision: String = UUID.randomUUID().toString().replace("-", ""))

    private var sampled: Origin? = null
    private var pending: Offer? = null

    fun clear() {
        sampled = null
        pending = null
    }

    private fun build(origin: Origin, window: Window): Offer? {
        val n = origin.track.ordinal
        if (window.size !in 1..QueuePages.MAX_ITEMS || n !in 1L..window.size.toLong()) return null
        fun resolve(track: MangoResume.Track, row: MangoResume.Row) =
            MangoResume.resolve(MangoNativePlaybackId.VERSION, MangoNativePlaybackId.CODE, track, row)
        resolve(origin.track, window.current) ?: return null
        fun neighbor(i: Long, row: MangoResume.Row?): MangoNativePlaybackId.Target? {
            if (row == null || i !in 1L..window.size.toLong()) return null
            return resolve(MangoResume.Track(i, row.title.orEmpty().trim(), row.artist.orEmpty().trim(),
                row.album.orEmpty().trim()), row)
        }
        return Offer(origin, window, neighbor(n - 1, window.previous), neighbor(n + 1, window.next))
    }

    // Repeated state notifications must not transfer the entire MediaSession queue.
    // Empty means no safe choice. Never fall back to dispatching a raw skip.
    fun offer(origin: Origin, read: () -> Window?): JSONObject {
        if (sampled != origin) {
            clear()
            if (!eligible(origin.state)) return JSONObject()
            sampled = origin
            pending = read()?.let { build(origin, it) }
        }
        val value = pending ?: return JSONObject()
        return JSONObject().put("revision", value.revision)
            .put("previous", value.previous != null).put("next", value.next != null)
    }

    // Reuse the queue already read for a session refresh. Mango can deliver
    // metadata before the matching rows and omit the queue callback.
    fun refreshed(read: (MangoResume.Track) -> Window?) {
        val origin = sampled ?: return
        val window = read(origin.track)
        if (window != pending?.window) pending = window?.let { build(origin, it) }
    }

    // Called both before source handoff and immediately before dispatch.
    fun check(args: JSONObject, live: Origin?, read: () -> Window?): MangoNativePlaybackId.Target? {
        val offer = pending ?: return null
        if (live != offer.origin || args.length() != 3 ||
            args.opt("revision") != offer.revision || args.opt("outputRevision") != live.output) return null
        val target = when (args.opt("direction")) {
            "previous" -> offer.previous
            "next" -> offer.next
            else -> null
        } ?: return null
        return target.takeIf { read() == offer.window }
    }
}
