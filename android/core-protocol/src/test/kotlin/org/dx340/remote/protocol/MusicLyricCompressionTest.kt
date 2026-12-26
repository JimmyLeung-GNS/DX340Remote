package org.dx340.remote.protocol

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.util.Base64

class MusicLyricCompressionTest {
    private val fixture = JSONObject(requireNotNull(javaClass.getResourceAsStream("/music-lyrics-zlib.json"))
        .bufferedReader().use { it.readText() })

    @Test fun handlesUnicodeAndEveryByteAtTheFileLimit() {
        assertEquals(fixture.getString("text"), MusicLyricCompression.unpack(fixture.getString("encoded")))
        val full = "a".repeat(40_960)
        assertEquals(full, MusicLyricCompression.unpack(fixture.getString("maximum")))
        assertEquals(full, MusicLyricCompression.unpack(MusicLyricCompression.pack(full)!!))
        assertNull(MusicLyricCompression.pack(full + "a"))
        assertNull(MusicLyricCompression.unpack(fixture.getString("overLimit")))
    }

    @Test fun onlyWorthwhileFilesArePacked() {
        val line = fixture.getString("text")
        assertNull(MusicLyricCompression.pack(line))
        assertNull(MusicLyricCompression.pack("a".repeat(1023)))
        val song = line.repeat(150)
        val packed = MusicLyricCompression.pack(song)!!
        assertTrue(packed.length < song.toByteArray().size / 2)
        assertEquals(song, MusicLyricCompression.unpack(packed))
        val random = java.util.Random(814)
        val noise = CharArray(1500) { (33 + random.nextInt(92)).toChar() }.concatToString()
        assertNull(MusicLyricCompression.pack(noise))
    }

    @Test fun rejectBrokenOrCombinedStreamsAndExtraBytes() {
        val payload = fixture.getString("encoded")
        val bytes = Base64.getDecoder().decode(payload)
        fun base64(value: ByteArray) = Base64.getEncoder().encodeToString(value)
        for (bad in listOf("", "!!!!", payload.dropLast(1), payload.dropLast(4),
            payload + "\n", fixture.getString("invalidUtf8"), base64(bytes + bytes),
            base64(bytes + 0.toByte()), "AA==".repeat(10241),
            base64(bytes.clone().also { it[6] = (it[6].toInt() xor 1).toByte() }))) {
            assertNull(MusicLyricCompression.unpack(bad))
        }
    }
}
