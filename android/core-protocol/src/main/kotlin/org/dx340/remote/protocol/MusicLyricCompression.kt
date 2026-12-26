package org.dx340.remote.protocol

import java.nio.ByteBuffer
import java.util.Base64
import java.util.zip.DataFormatException
import java.util.zip.Deflater
import java.util.zip.Inflater

/** One complete, checksum-protected zlib stream. Never expand past the Music file limit. */
object MusicLyricCompression {
    const val CAPABILITY = "musicLyricsZlib"
    const val FORMAT = "music-lrc-zlib"
    private const val MAX_BYTES = 40_960

    // Keep small files and poorly compressible content in the v1 text format.
    fun pack(text: String): String? {
        val raw = text.toByteArray(Charsets.UTF_8)
        if (raw.size !in 1_024..MAX_BYTES) return null
        val stream = Deflater()
        try {
            stream.setInput(raw)
            stream.finish()
            val output = ByteArray(raw.size)
            val count = stream.deflate(output)
            if (!stream.finished()) return null
            val encoded = Base64.getEncoder().encodeToString(output.copyOf(count))
            // Leave room for representation overhead, including JSON-escaped slashes.
            return encoded.takeIf { it.length + it.count { ch -> ch == '/' } + 64 < raw.size }
        } finally {
            stream.end()
        }
    }

    fun unpack(value: String): String? {
        if (value.length !in 4..MAX_BYTES || value.length % 4 != 0) return null
        val compressed = try {
            Base64.getDecoder().decode(value)
        } catch (_: IllegalArgumentException) {
            return null
        }
        if (Base64.getEncoder().encodeToString(compressed) != value) return null
        val stream = Inflater()
        try {
            stream.setInput(compressed)
            val output = ByteArray(MAX_BYTES + 1)
            val count = stream.inflate(output)
            if (count !in 1..MAX_BYTES || !stream.finished() || stream.remaining != 0) return null
            return Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(output, 0, count)).toString()
        } catch (_: DataFormatException) {
            return null
        } catch (_: java.nio.charset.CharacterCodingException) {
            return null
        } finally {
            stream.end()
        }
    }
}
