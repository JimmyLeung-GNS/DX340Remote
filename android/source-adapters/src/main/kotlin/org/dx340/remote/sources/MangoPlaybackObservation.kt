package org.dx340.remote.sources

/**
 * Mango may publish PLAYING at 0 before it discovers that an indexed file is
 * missing, race through the album and stop. Watch only its public session.
 * This check neither projects progress nor retries, skips or pauses a track.
 */
internal class MangoPlaybackObservation(
    private val target: MangoNativePlaybackId.Target,
    private val now: () -> Long,
    private val schedule: (Long, () -> Unit) -> Unit,
    private val sample: () -> Sample
) {
    data class Sample(
        val title: String?, val artist: String?, val updatedAt: Long,
        val playing: Boolean, val stoppedOrError: Boolean, val activeItem: Long
    )

    companion object {
        const val STOPPED = "MANGO_PLAYBACK_STOPPED"
        const val UNCONFIRMED = "MANGO_PLAYBACK_UNCONFIRMED"
        private const val SETTLE_MS = 1_000L
        private const val TIMEOUT_MS = 3_500L
        private const val POLL_MS = 200L
    }

    fun dispatch(deadline: Long, guard: () -> String?, play: (String) -> Unit, done: (String?) -> Unit) {
        var finished = false
        fun finish(error: String?) {
            if (finished) return
            finished = true
            done(error)
        }

        try {
            val previous = sample().updatedAt
            guard()?.let { finish(it); return }
            val start = now()
            if (deadline - start < SETTLE_MS + POLL_MS) { finish("SOURCE_TIMEOUT"); return }
            val until = minOf(deadline, start + TIMEOUT_MS)
            var matchingSince: Long? = null
            var matches = 0
            var stoppedSince: Long? = null
            fun observe() {
                if (finished) return
                try {
                    guard()?.let { finish(it); return }
                    val current = sample()
                    val time = now()
                    if (time !in start..until) { finish(UNCONFIRMED); return }
                    // Old metadata, even with the same title, is not a response.
                    val fresh = current.updatedAt > previous && current.updatedAt in start..time
                    // The same song may be indexed twice. Mango advances to the
                    // next row by itself on a broken path, even with identical tags.
                    if (fresh && current.playing && !current.stoppedOrError &&
                        current.activeItem == target.ordinal &&
                        current.title?.trim() == target.title &&
                        (target.artist.isEmpty() || current.artist?.trim() == target.artist)) {
                        if (matchingSince == null) matchingSince = time
                        matches++
                    } else {
                        matchingSince = null
                        matches = 0
                    }
                    stoppedSince = if (fresh && current.stoppedOrError) stoppedSince ?: time else null
                    when {
                        matches >= 3 && time - (matchingSince ?: time) >= SETTLE_MS -> finish(null)
                        time - (stoppedSince ?: time) >= SETTLE_MS -> finish(STOPPED)
                        time >= until -> finish(UNCONFIRMED)
                        else -> schedule(minOf(POLL_MS, until - time), ::observe)
                    }
                } catch (_: Exception) { finish(UNCONFIRMED) }
            }
            play(target.mediaId)
            schedule(POLL_MS, ::observe)
        } catch (_: Exception) { finish(UNCONFIRMED) }
    }
}
