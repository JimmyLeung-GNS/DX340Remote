package org.dx340.remote.host

import org.junit.Assert.*
import org.junit.Test

class PhoneMusicSourceTest {
    private val packages = listOf("mango", "apple")
    private val installed = packages.toMutableSet()
    private var saved: String? = null
    private val queries = mutableListOf<String>()
    private val changes = mutableListOf<String>()
    private var writes = 0
    private fun choice() = PhoneMusicSource(packages,
        { queries += it; it in installed }, { saved }, { writes++; saved = it })

    @Test fun restartRestoresOnlyTheExplicitTargetWithoutReplayingTheCommand() {
        assertEquals("mango", choice().initial())
        choice().choose("apple") { changes += it }
        repeat(3) { assertEquals("apple", choice().initial()) }
        assertEquals(listOf("apple"), changes)
        assertEquals(1, writes)
        choice().choose("mango") { changes += it }
        assertEquals("mango", choice().initial())
        assertEquals(2, writes)
    }

    @Test fun removedOrDisabledAppFallsBackWithoutOverwritingPreviousChoice() {
        saved = "apple"
        installed.remove("apple")
        assertEquals("mango", choice().initial())
        installed.clear()
        assertEquals("mango", choice().initial())
        installed.add("apple")
        assertEquals("apple", choice().initial())
        saved = null
        assertEquals("apple", choice().initial())
        assertEquals(0, writes)
    }

    @Test fun unknownIdsNeverReachPackageManagerAndUnavailableChoicesCannotReplaceATarget() {
        saved = "unknown"
        assertEquals("mango", choice().initial())
        saved = "mango"
        installed.remove("apple")
        for (pkg in listOf("unknown", "", "apple")) {
            val error = assertThrows(IllegalArgumentException::class.java) {
                choice().choose(pkg) { changes += it }
            }
            assertEquals("MISSING_SOURCE", error.message)
        }
        assertTrue(queries.all { it in packages })
        assertEquals("mango", saved)
        assertTrue(changes.isEmpty())
        assertEquals(0, writes)
    }

    @Test fun rejectedSelectionDoesNotChangeThePreference() {
        assertThrows(IllegalStateException::class.java) { choice().choose("apple") { error("rejected") } }
        assertNull(saved)
        assertEquals(0, writes)
    }

    @Test fun storageFailuresLeaveAnAppliedSelectionUsable() {
        val broken = PhoneMusicSource(packages, { true }, { error("read") }, { error("write") })
        assertEquals("mango", broken.initial())
        broken.choose("apple") { changes += it }
        assertEquals(listOf("apple"), changes)
        val hidden = PhoneMusicSource(packages, { throw SecurityException() }, { "apple" }, {})
        assertEquals("mango", hidden.initial())
    }
}
