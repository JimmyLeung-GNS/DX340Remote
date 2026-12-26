package org.dx340.remote.protocol

import java.nio.ByteBuffer
import java.util.Base64
import java.util.UUID

object Wire {
    const val SERVICE = "e7e01000-4a76-4b53-9c8f-c7a12b00d340"
    const val INFO = "e7e01001-4a76-4b53-9c8f-c7a12b00d340"
    const val RX = "e7e01002-4a76-4b53-9c8f-c7a12b00d340"
    const val TX = "e7e01003-4a76-4b53-9c8f-c7a12b00d340"
    const val CCC = "00002902-0000-1000-8000-00805f9b34fb"
    const val MAX_MESSAGE = 65536
    const val HEADER = 8
    /** Opaque per-service identity. Keep all 128 bits. A Mango second with the
     * full song key then fits one 182-byte indication, even at 24 hours. */
    fun hostEpoch(id: UUID = UUID.randomUUID()): String {
        val bytes = ByteBuffer.allocate(16).putLong(id.mostSignificantBits).putLong(id.leastSignificantBits)
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes.array())
    }

    fun frames(data: ByteArray, capacity: Int, id: Int): List<ByteArray> {
        require(data.isNotEmpty() && data.size <= MAX_MESSAGE)
        require(capacity in 9..512 && id in 0..65535)
        val width = capacity - HEADER
        val count = (data.size + width - 1) / width
        require(count <= 65535) { "TOO_MANY_CHUNKS" }
        return (0 until count).map { index ->
            val part = data.copyOfRange(index * width, minOf((index + 1) * width, data.size))
            ByteBuffer.allocate(HEADER + part.size).put(0x44).put(1).putShort(id.toShort())
                .putShort(index.toShort()).putShort(count.toShort()).put(part).array()
        }
    }
}

class Reassembler(private val now: () -> Long = { System.nanoTime() / 1_000_000 }) {
    data class Message(val bytes: ByteArray, val firstFrameAt: Long)
    private data class Partial(val count: Int, val start: Long, var lastProgress: Long, val pieces: MutableList<ByteArray>, var bytes: Int)
    private val partials = mutableMapOf<Int, Partial>()
    fun clear() = partials.clear()

    // The current host writes this envelope and key first, before any text.
    // Use only that bounded prefix to decide whether to keep waiting. This
    // neither consumes a frame nor authorizes use of the unfinished document.
    fun musicFileWaitMs(id: String, host: String, key: String, elapsedMs: Long): Long {
        if (elapsedMs !in 30_000L until 45_000L || id.isEmpty() || host.isEmpty() ||
            id.length > 64 || host.length > 128 || !key.matches(Regex("[0-9a-f]{64}"))) return 0L
        val prefix = """{"v":1,"id":"$id","hostEpoch":"$host","type":"RESULT","data":{"key":"$key",""".toByteArray()
        val time = now()
        for (p in partials.values) {
            val idle = time - p.lastProgress
            if (p.pieces.size < 2 || p.bytes < prefix.size || time - p.start !in 0L..elapsedMs ||
                idle !in 0L until 10_000L) continue
            var i = 0
            for (piece in p.pieces) {
                val n = minOf(piece.size, prefix.size - i)
                if ((0 until n).any { piece[it] != prefix[i + it] }) break
                i += n
                if (i == prefix.size) return minOf(45_000L - elapsedMs, 10_000L - idle)
            }
        }
        return 0L
    }

    fun accept(frame: ByteArray): ByteArray? = acceptTimed(frame)?.bytes
    fun acceptTimed(frame: ByteArray, time: Long = now()): Message? {
        partials.entries.removeAll { time < it.value.lastProgress || time - it.value.lastProgress >= 10000 || time - it.value.start >= 60000 }
        require(frame.size in 9..512) { "MALFORMED_FRAME" }
        val b = ByteBuffer.wrap(frame)
        require(b.get() == 0x44.toByte() && b.get() == 1.toByte()) { "INCOMPATIBLE_PROTOCOL" }
        val id = b.short.toInt() and 65535
        val index = b.short.toInt() and 65535
        val count = b.short.toInt() and 65535
        require(count in 1..65535 && index < count) { "MALFORMED_FRAME" }
        val p = partials[id] ?: run {
            require(index == 0 && partials.size < 4) { "OUT_OF_ORDER" }
            Partial(count, time, time, mutableListOf(), 0).also { partials[id] = it }
        }
        if (p.count != count || index != p.pieces.size || p.bytes + b.remaining() > Wire.MAX_MESSAGE) {
            partials.remove(id); throw IllegalArgumentException("MALFORMED_FRAME")
        }
        val piece = ByteArray(b.remaining()); b.get(piece); p.pieces.add(piece); p.bytes += piece.size
        p.lastProgress = time
        if (p.pieces.size != count) return null
        partials.remove(id)
        val result = ByteArray(p.bytes)
        var offset = 0
        p.pieces.forEach { it.copyInto(result, offset); offset += it.size }
        return Message(result, p.start)
    }
}
