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
    private val stamps = mutableListOf<Long>()
    private var now = 0L
    private var delay = 0L
    private val feed = MangoTimeFeed<String>({ track }, { reads++; afterRead(); elapsed }, { it in idle },
        { now }, { link, key, time, observed -> sent.add(Triple(link, key, time)); stamps += observed },
        matches = { _, _ -> true }) { ms, tick ->
        delay = ms
        waiting.add(tick)
        val cancel: () -> Unit = { waiting.remove(tick) }
        cancel
    }
    private fun run() { assertEquals(1, waiting.size); waiting.removeAt(0).invoke() }

    @Test fun earlyZeroIsNotConsumedBeforeTheNewRecordingReachesEachReader() {
        val known = mutableMapOf("phone" to "k", "watch" to "old")
        val accepted = mutableListOf<String>()
        var task: (() -> Unit)? = null
        val clock = MangoTimeFeed<String>({ first }, { reads++; 0L }, { true }, { now },
            { link, _, _, _ -> accepted.add(link) },
            matches = { link, key -> known[link] == key }) { _, tick ->
            task = tick
            val cancel: () -> Unit = { task = null }; cancel
        }
        clock.set("phone", true)
        clock.set("watch", true)
        clock.lyricProgress("watch") { true }
        assertEquals(0, reads)
        task!!.invoke()
        assertEquals(listOf("phone"), accepted)
        known["watch"] = "k"
        task!!.invoke()
        assertEquals(listOf("phone", "watch"), accepted)
        clock.lyricProgress("watch") { true }
        assertEquals(2, accepted.size)
    }

    @Test fun changedDeliveryDuringWindowReadCannotAuthorizeAnInterleavedClock() {
        var key = "k"
        var deliveries = 0
        val clock = MangoTimeFeed<String>({ first }, { key = "other"; 0L }, { true }, { now },
            { _, _, _, _ -> deliveries++ }, matches = { _, candidate -> key == candidate }) { _, _ -> {} }
        clock.set("reader", true)
        clock.lyricProgress("reader") { true }
        assertEquals(0, deliveries)
    }

    @Test fun allReadersCountTheCostOfTheSameWindowRead() {
        feed.set("phone", true)
        feed.set("watch", true)
        now = 300
        afterRead = { now += 430 }
        run()
        assertEquals(listOf(300L, 300L), stamps)
        elapsed = 411000
        feed.lyricProgress("watch") { true }
        assertEquals(730L, stamps.last())
        assertEquals(2, reads)
    }

    @Test fun aSlowWindowReadDoesNotAddAnotherFullDelayOrCauseCatchUpReads() {
        feed.set("phone", true)
        afterRead = { now += 120 }
        run()
        assertEquals(280L, delay)
        afterRead = { now += 590 }
        elapsed = 411000
        run()
        assertEquals(200L, delay)
        assertEquals(listOf(0L, 120L), stamps)
        elapsed = null
        run()
        assertEquals(1500L, delay)
        assertEquals(3, reads)
    }

    @Test fun sleepStopsReadsAndWakeReplacesBackoffWithoutAssumingAnUnlockedWindow() {
        feed.set("watch", true)
        run()
        feed.displayChanged(false)
        feed.changed()
        feed.set("phone", true)
        feed.lyricProgress("watch") { true }
        assertEquals(1, reads)
        assertTrue(waiting.isEmpty())
        elapsed = null
        feed.displayChanged(true)
        assertEquals(200L, delay)
        run()
        assertEquals(1_500L, delay)
        assertEquals(1, sent.size)
        feed.displayChanged(true)
        assertEquals(200L, delay)
        elapsed = 410000
        run()
        assertEquals(listOf("watch", "watch", "phone"), sent.map { it.first })
        feed.displayChanged(true)
        run()
        assertEquals(3, sent.size)
        feed.set("watch", false)
        feed.set("phone", false)
        feed.displayChanged(true)
        assertTrue(waiting.isEmpty())
    }

    @Test fun screenOffDuringAReadCannotSendOrRestartTheTimer() {
        feed.set("watch", true)
        afterRead = { feed.displayChanged(false) }
        run()
        assertTrue(sent.isEmpty())
        assertTrue(waiting.isEmpty())
    }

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
