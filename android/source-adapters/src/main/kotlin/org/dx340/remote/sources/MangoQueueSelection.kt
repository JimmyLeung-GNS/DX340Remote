package org.dx340.remote.sources

import org.json.JSONObject
import java.io.DataOutputStream
import java.io.OutputStream
import java.security.DigestOutputStream
import java.security.MessageDigest

/** A short-lived snapshot for one GET_QUEUE or one selection check. Never cache
 * the list or accept a media ID, title or path from the controller. */
internal class MangoQueueSelection(
    private val epoch: String,
    private val rows: List<MangoResume.Row>,
    uriAt: (Int) -> String?
) {
    companion object {
        const val MODE = "mangoMediaId"
        private val ordinal = Regex("[1-9][0-9]{0,4}")

        // A visual cue only. Metadata and the active ordinal are already in
        // the session snapshot. Never read a queue for a state notification.
        fun marker(epoch: String, track: MangoResume.Track): String? {
            if (epoch.isBlank() || track.ordinal !in 1L..QueuePages.MAX_ITEMS.toLong() ||
                track.title.isBlank() || track.artist.isBlank()) return null
            val digest = MessageDigest.getInstance("SHA-256")
            for (tag in listOf(epoch, track.ordinal.toString(), track.title.trim(),
                track.artist.trim(), track.album.trim())) {
                val bytes = tag.toByteArray(Charsets.UTF_8)
                digest.update(bytes.size.toString().toByteArray(Charsets.US_ASCII))
                digest.update(':'.code.toByte())
                digest.update(bytes)
            }
            val bytes = digest.digest()
            val hex = "0123456789abcdef"
            return buildString(32) {
                for (index in 0 until 16) {
                    val n = bytes[index].toInt() and 255
                    append(hex[n ushr 4])
                    append(hex[n and 15])
                }
            }
        }
    }

    val revision: String
    private val numbered: Boolean

    init {
        require(rows.size <= QueuePages.MAX_ITEMS) { "QUEUE_LIMIT" }
        val digest = MessageDigest.getInstance("SHA-256")
        val sink = object : OutputStream() {
            override fun write(value: Int) {}
            override fun write(bytes: ByteArray, offset: Int, length: Int) {}
        }
        // Length-prefix nullable fields. Separators and literal "null" can be real tags.
        val data = DataOutputStream(DigestOutputStream(sink, digest))
        fun field(value: String?) {
            if (value == null) { data.writeInt(-1); return }
            val bytes = value.toByteArray(Charsets.UTF_8)
            data.writeInt(bytes.size)
            data.write(bytes)
        }
        field(MangoNativePlaybackId.SCHEME)
        field(epoch)
        data.writeInt(rows.size)
        var consistent = true
        rows.forEachIndexed { index, row ->
            val n = index + 1
            if (row.id != n.toLong() || row.mediaId != "__NOW_PLAY_MUSIC__$n") consistent = false
            data.writeLong(row.id)
            field(row.mediaId)
            field(uriAt(index))
            field(row.title)
            field(row.artist)
            field(row.album)
        }
        numbered = consistent
        revision = digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
    }

    fun playable(index: Int): Boolean {
        val row = rows.getOrNull(index) ?: return false
        return numbered && !row.title.isNullOrBlank() && !row.artist.isNullOrBlank()
    }

    fun marker(index: Int): String? {
        if (!playable(index)) return null
        val row = rows[index]
        return marker(epoch, MangoResume.Track(row.id, row.title.orEmpty(), row.artist.orEmpty(), row.album.orEmpty()))
    }

    fun target(args: JSONObject, output: String): MangoNativePlaybackId.Target {
        require(args.opt("outputRevision") == output) { "OUTPUT_CHANGED" }
        require(args.length() == 4 && args.opt("mode") == MODE) { "INVALID_ARGUMENT" }
        require(args.opt("revision") == revision) { "STALE_LIBRARY" }
        val item = args.opt("item")
        require(item is String && ordinal.matches(item)) { "INVALID_ARGUMENT" }
        val index = item.toInt() - 1
        require(index in rows.indices) { "INVALID_ARGUMENT" }
        require(playable(index)) { "UNSUPPORTED_CAPABILITY" }
        val row = rows[index]
        val track = MangoResume.Track(row.id, row.title.orEmpty().trim(), row.artist.orEmpty().trim(), row.album.orEmpty().trim())
        return MangoResume.resolve(MangoNativePlaybackId.VERSION, MangoNativePlaybackId.CODE, track, row)
            ?: error("UNSUPPORTED_CAPABILITY")
    }
}
