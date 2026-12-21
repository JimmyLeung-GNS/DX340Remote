package org.dx340.remote.sources

import java.security.MessageDigest

/** Ephemeral correlation for presentation only. No public ID or private file path on the wire. */
data class LyricClockSample(val key: String, val progress: PlaybackPosition, val duration: Long, val playing: Boolean) {
    companion object {
        fun key(source: String, epoch: String, title: String, artist: String, album: String,
                duration: Long, queueId: Long, track: Long): String {
            val hash = MessageDigest.getInstance("SHA-256")
            for (part in listOf(source, epoch, title, artist, album, "$duration", "$queueId", "$track")) {
                hash.update("${part.length}:".toByteArray())
                hash.update(part.toByteArray())
            }
            return hash.digest().joinToString("") { (it.toInt() and 255).toString(16).padStart(2, '0') }
        }
    }
}
