package org.dx340.remote.sources

import java.io.DataOutputStream
import java.io.OutputStream
import java.security.DigestOutputStream
import java.security.MessageDigest

/**
 * Apple Music can remove the played prefix and reuse queue IDs starting at 0.
 * Keep only a revision for state pushes. An advertised revision is a hint to
 * reload, never proof of a selection. Dispatch always verifies live rows.
 */
internal class AppleQueue {
    data class Row(val id: Long, val mediaId: String?, val uri: String?, val title: String?,
                   val artist: String?, val album: String?)

    private var sample: Pair<String, String>? = null

    fun current(epoch: String): String? = sample?.takeIf { it.first == epoch }?.second

    fun observe(epoch: String, size: Int?, row: (Int) -> Row): Boolean {
        val before = sample
        sample = null
        if (size != null && size in 0..QueuePages.MAX_ITEMS) {
            sample = epoch to revision(epoch, size, row)
        }
        return before != sample
    }

    companion object {
        fun revision(epoch: String, size: Int, row: (Int) -> Row): String {
            require(size in 0..QueuePages.MAX_ITEMS) { "QUEUE_LIMIT" }
            val digest = MessageDigest.getInstance("SHA-256")
            val sink = object : OutputStream() {
                override fun write(value: Int) {}
                override fun write(bytes: ByteArray, offset: Int, length: Int) {}
            }
            val data = DataOutputStream(DigestOutputStream(sink, digest))
            fun field(text: String?) {
                if (text == null) return data.writeInt(-1)
                val bytes = text.toByteArray(Charsets.UTF_8)
                data.writeInt(bytes.size)
                data.write(bytes)
            }
            field("apple-queue-v1")
            field(epoch)
            data.writeInt(size)
            repeat(size) { index ->
                val item = row(index)
                data.writeLong(item.id)
                field(item.mediaId)
                field(item.uri)
                field(item.title)
                field(item.artist)
                field(item.album)
            }
            return digest.digest().joinToString("") { "%02x".format(it.toInt() and 255) }
        }
    }
}
