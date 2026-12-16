package org.dx340.remote.sources

import android.media.session.PlaybackState

/** Metadata from the public MediaSession only. Never resurrect a previously selected row. */
internal object MangoResume {
    data class Track(val ordinal: Long, val title: String, val artist: String, val album: String)
    data class Row(val id: Long, val mediaId: String?, val title: String?, val artist: String?, val album: String?)

    fun stalled(state: Int?) = state == PlaybackState.STATE_NONE ||
        state == PlaybackState.STATE_STOPPED || state == PlaybackState.STATE_BUFFERING

    // This Mango build publishes one-based queue IDs, active item and media IDs.
    // Only the final Play From Media ID callback consumes a zero-based index.
    fun resolve(name: String?, code: Long, track: Track, row: Row): MangoNativePlaybackId.Target? {
        val n = track.ordinal
        if (n !in 1..QueuePages.MAX_ITEMS.toLong() || row.id != n ||
            row.mediaId != "__NOW_PLAY_MUSIC__$n" || track.title.isBlank() || track.artist.isBlank() ||
            track.title != row.title?.trim() || track.artist != row.artist?.trim() ||
            (track.album.isNotEmpty() && track.album != row.album?.trim())) return null
        return runCatching {
            MangoNativePlaybackId.target(name, code, "__NOW_PLAY_MUSIC__", row.mediaId,
                "${track.title} $n", track.artist)
        }.getOrNull()
    }
}

/** Wait briefly for a route transition. Only a fresh Play request can reach this code.
 * Sampling never dispatches, and every terminal path consumes the single request. */
internal class PlayReadiness(
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> Unit
) {
    data class Sample(val state: Int?, val track: MangoResume.Track?, val updated: Long)
    fun await(
        guard: () -> String?, read: () -> Sample,
        done: (MangoResume.Track?, String?) -> Unit
    ) {
        val start = now()
        var first: Sample? = null
        var transitioned = false
        var finished = false
        fun finish(target: MangoResume.Track?, error: String?) {
            if (finished) return
            finished = true
            done(target, error)
        }
        fun check() {
            if (finished) return
            try {
                guard()?.let { finish(null, it); return }
                val sample = read()
                val elapsed = now() - start
                if (first == null) first = sample else if (sample != first) transitioned = true
                when {
                    elapsed !in 0L..2000L -> finish(null, "SOURCE_TIMEOUT")
                    sample.state == PlaybackState.STATE_PLAYING -> finish(null, null)
                    first?.track != sample.track -> finish(null, "STALE_SOURCE")
                    sample.state == PlaybackState.STATE_PAUSED -> finish(null, null)
                    !MangoResume.stalled(sample.state) || sample.track == null -> finish(null, "SOURCE_NOT_READY")
                    elapsed < 1200L -> schedule(150, ::check)
                    transitioned -> finish(null, "SOURCE_NOT_READY")
                    else -> finish(sample.track, null)
                }
            } catch (_: Exception) { finish(null, "SOURCE_NOT_READY") }
        }
        check()
    }
}
