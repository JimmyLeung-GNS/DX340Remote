package org.dx340.remote.host

import org.dx340.remote.sources.MangoTime
import org.junit.Assert.*
import org.junit.Test

class MangoTimeFeedTest {
    private val first = MangoTime("k", "Title", "Artist", "Album", 594000)
    private var track: MangoTime? = first
    private var elapsed: Long? = 410000
    private var reads = 0
    private var afterRead = {}
    private val waiting = mutableListOf<() -> Unit>()
    private val idle = mutableSetOf("watch", "phone")
    private val sent = mutableListOf<Triple<String, String, Long>>()
    private val feed = MangoTimeFeed<String>({ track }, { reads++; afterRead(); elapsed }, { it in idle },
        { link, key, time -> sent.add(Triple(link, key, time)) }) { _, tick ->
        waiting.add(tick)
        val cancel: () -> Unit = { waiting.remove(tick) }
        cancel
    }
    private fun run() { assertEquals(1, waiting.size); waiting.removeAt(0).invoke() }

    @Test fun ackOpportunityReadsOnlyForTheBusySubscribedReaderAndNeverReplays() {
        feed.set("phone", true)
        feed.set("watch", true)
        idle.remove("watch")
        run()
        feed.lyricProgress("watch") { true }
        feed.lyricProgress("watch") { true }
        assertEquals(listOf("phone", "watch"), sent.map { it.first })
        elapsed = 414000
        feed.lyricProgress("watch") { true }
        assertEquals(Triple("watch", "k", 414000L), sent.last())
        idle.add("watch")
        run()
        assertEquals(listOf("phone", "watch", "watch", "phone"), sent.map { it.first })
        assertEquals(1, waiting.size)
    }

    @Test fun ackOpportunityRejectsSleepPauseRevocationAndTrackOrLeaseChangeDuringRead() {
        feed.set("watch", true)
        feed.lyricProgress("watch") { false }
        feed.lyricProgress("other") { true }
        track = null
        feed.lyricProgress("watch") { true }
        assertEquals(0, reads)
        track = first
        elapsed = null
        feed.lyricProgress("watch") { true }
        elapsed = 410000
        var approved = true
        afterRead = { approved = false }
        feed.lyricProgress("watch") { approved }
        afterRead = { track = first.copy(key = "other") }
        feed.lyricProgress("watch") { true }
        afterRead = { feed.set("watch", false) }
        feed.lyricProgress("watch") { true }
        feed.lyricProgress("watch") { true }
        assertEquals(4, reads)
        assertTrue(sent.isEmpty())
        assertTrue(waiting.isEmpty())
    }

    @Test fun oneReadPerTickIndependentVisibilityAndNoDuplicateSeconds() {
        feed.changed()
        assertTrue(waiting.isEmpty())
        feed.set("watch", true)
        feed.set("phone", true)
        run()
        assertEquals(1, reads)
        assertEquals(listOf("watch", "phone"), sent.map { it.first })
        assertTrue(sent.all { it.second == "k" && it.third == 410000L })
        run()
        assertEquals(2, sent.size)
        feed.set("watch", false)
        elapsed = 411000
        run()
        assertEquals("phone", sent.last().first)
        feed.set("watch", true)
        run()
        assertEquals("watch", sent.last().first)
        assertEquals(4, sent.size)
        feed.set("phone", false)
        feed.set("watch", false)
        assertTrue(waiting.isEmpty())
    }

    @Test fun noReadsBehindBusyLinksOrWhilePausedAndNoInventedTicks() {
        feed.set("phone", true)
        idle.clear()
        run()
        assertEquals(0, reads)
        idle.add("phone")
        elapsed = null
        run()
        elapsed = 410123
        run()
        elapsed = 595000
        run()
        track = null
        run()
        assertTrue(sent.isEmpty())
        assertTrue(waiting.isEmpty())
        track = first
        feed.changed()
        elapsed = 410000
        run()
        assertEquals(1, sent.size)
        elapsed = null
        run()
        assertEquals(1, sent.size)
        elapsed = 410000
        run()
        assertEquals(2, sent.size)
    }

    @Test fun rechecksIdentityAndAuthorizationAfterReading() {
        feed.set("watch", true)
        afterRead = { track = first.copy(key = "next") }
        run()
        assertTrue(sent.isEmpty())
        afterRead = { idle.remove("watch") }
        run()
        assertTrue(sent.isEmpty())
        afterRead = {}
        idle.add("watch")
        run()
        assertEquals(Triple("watch", "next", 410000L), sent.single())
    }
}
