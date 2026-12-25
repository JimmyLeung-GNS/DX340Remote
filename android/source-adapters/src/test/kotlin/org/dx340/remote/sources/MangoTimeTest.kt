package org.dx340.remote.sources

import org.junit.Assert.*
import org.junit.Test

class MangoTimeTest {
    private val song = MangoTime("key", "Title", "Singer", "Night 2", 594_000)
    private fun read(elapsed: String? = "06:50", total: String? = "09:54", name: String? = "Title",
                     artist: String? = "Singer", album: String? = "Night 2") =
        song.read(elapsed, total, name, artist, album)

    @Test fun displayComesOnlyFromTheElapsedLabel() {
        assertEquals(410_000L, read())
        assertEquals(0L, read("0:00"))
        assertEquals(17_000L, read("00:17", name = " title ", album = null))
        assertEquals(504_000L, read("08:24", artist = null))
        assertEquals(410_000L, song.copy(duration = 594_999).read("06:50", "09:54", "Title", "Singer", null))
        assertEquals(3_784_000L, song.copy(duration = 6_480_000).read("1:03:04", "1:48:00", "Title", "Singer", null))
    }

    @Test fun staleOrAmbiguousTrackCannotReportTime() {
        assertNull(read(name = "Previous"))
        assertNull(read(name = null))
        assertNull(read(album = "Night 1"))
        assertNull(read(artist = "Other"))
        assertNull(read(artist = "", album = null))
        assertNull(read(total = "09:53"))
        assertNull(read(total = null))
        assertNull(read("09:55"))
    }

    @Test fun rejectUnknownRemainingAndMalformedTimes() {
        for (label in listOf(null, "", "0", "-3:04", "9:60", "4:0", "6:50 / 9:54",
            "00:08x", "1:60:00", "700000000000000:01", "1.00")) {
            assertNull(read(label))
        }
    }
}
