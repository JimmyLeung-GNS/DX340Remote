package org.dx340.remote.sources

/**
 * Mango 4.1.37 can publish the next queue item with a fresh timestamp but the
 * last whole-second sample of the previous recording. Android projects that
 * position (and caps it at the new duration) on every controller read. Keep
 * the original callback to distinguish this case from a seek. Display only.
 */
internal class MangoPlaybackClock {
    data class Tick(val item: Long, val position: Long, val updatedAt: Long)
    private data class Reading(val elapsed: Long, val at: Long, val advancing: Boolean)

    private class Anchor(val song: MusicLyrics.Song, val raw: Tick, val rollover: Boolean) {
        val key by lazy(LazyThreadSafetyMode.NONE) {
            LyricClockSample.key("com.ibasso.music", song.epoch, song.title, song.artist,
                song.album, song.duration, song.item, song.number)
        }
        var reading: Reading? = null
        fun position(at: Long) = (if (rollover) 0L else raw.position) + (at - raw.updatedAt)

        fun atBoundary(at: Long): Boolean {
            // A resume can drift, or this recording may itself have inherited
            // the prior tail. Prefer independent Mango seconds for this check
            // only, never as a new live reading or a replacement for a seek.
            val direct = reading?.takeIf { it.advancing && at - it.at in 0L..120_000L }
            val outgoing = if (direct == null) position(at) else direct.elapsed + (at - direct.at)
            return song.duration - outgoing in -2_000L..2_000L
        }
    }

    private var anchor: Anchor? = null
    private var pending: Tick? = null

    fun clear() {
        anchor = null
        pending = null
    }

    // Reuse the verified on-screen seconds already sent to a reader. Two
    // controllers can receive the same value. Never renew it on a duplicate.
    fun visibleTime(key: String, elapsed: Long, at: Long) {
        val a = anchor ?: return
        if (pending != null || key != a.key || at < a.raw.updatedAt ||
            elapsed !in 0..a.song.duration || elapsed % 1_000 != 0L) return
        val prior = a.reading
        if (prior != null && (at <= prior.at || elapsed == prior.elapsed)) return
        val advancing = prior != null && elapsed > prior.elapsed && at - prior.at <= 4_000L &&
            (elapsed - prior.elapsed) - (at - prior.at) in -1_200L..1_200L
        a.reading = Reading(elapsed, at, advancing)
    }

    /** Only normal 1x PLAYING samples enter this clock. A pause/stop clears it. */
    fun playback(tick: Tick?, track: MusicLyrics.Song?, now: Long) {
        if (tick == null || tick.item <= 0 || tick.position !in 0..86_400_000L ||
            tick.updatedAt !in 1..now) return clear()
        if (tick == anchor?.raw) return
        pending = tick
        if (track != null) metadata(track, now)
    }

    // The queue ordinal and metadata are separate Android callbacks in either order.
    fun metadata(song: MusicLyrics.Song, now: Long) {
        val tick = pending ?: return
        if (song.item != tick.item || song.title.isBlank() || song.artist.isBlank() ||
            song.duration !in 1..86_400_000L) return
        val old = anchor
        if (old != null && old.song.epoch == song.epoch && old.song.item + 1 == tick.item &&
            old.song.title == song.title && old.song.artist == song.artist &&
            old.song.duration == song.duration && now - tick.updatedAt in 0..1_500L) {
            // Still seeing the outgoing title. Do not bind its position to the new ordinal.
            return
        }
        val rollover = old != null && old.song.epoch == song.epoch &&
            old.song.item + 1 == tick.item && old.song.title != song.title &&
            old.song.duration > 5_000L && old.song.album.isNotBlank() && song.album.isNotBlank() &&
            now - tick.updatedAt in 0..1_500L && tick.updatedAt > old.raw.updatedAt &&
            // The final one-second sample can land anywhere in that last
            // second, especially after resume. Require the outgoing clock
            // to reach the same boundary independently of this sample.
            old.song.duration - tick.position in 0L..1_350L &&
            old.atBoundary(tick.updatedAt)
        anchor = Anchor(song, tick, rollover)
        pending = null
    }

    /** Avoid advertising lyrics for the outgoing title with the incoming ordinal. */
    fun changing(song: MusicLyrics.Song, now: Long): Boolean {
        val tick = pending ?: return false
        val old = anchor?.song ?: return false
        return now - tick.updatedAt in 0..1_500L && song.item == tick.item &&
            old.epoch == song.epoch && old.item + 1 == song.item && old.title == song.title
    }

    // A controller read advances both position and timestamp, even if Mango
    // hasn't sent a new playback callback. Only an exact projection of that
    // callback may share its identity. No time tolerance that could mask a seek.
    private fun projection(song: MusicLyrics.Song, sample: Tick, now: Long): Anchor? {
        val a = anchor ?: return null
        if (pending != null || song != a.song || sample.item != song.item ||
            sample.updatedAt !in a.raw.updatedAt..now) return null
        val age = sample.updatedAt - a.raw.updatedAt
        val expected = minOf(song.duration, a.raw.position + age)
        return a.takeIf { sample == a.raw || sample.position == expected }
    }

    /** Identity for comparing state pushes only. Never replace the displayed position. */
    fun observation(song: MusicLyrics.Song, sample: Tick, now: Long): Tick =
        projection(song, sample, now)?.raw ?: sample

    /** Ignore an estimate immediately if a newer seek or playback state wins the callback race. */
    fun estimate(song: MusicLyrics.Song, sample: Tick, now: Long): PlaybackPosition? {
        val a = projection(song, sample, now)?.takeIf { it.rollover } ?: return null
        return PlaybackPosition.snapshot(0L, song.duration, 1.0, true, a.raw.updatedAt, now)
    }
}
