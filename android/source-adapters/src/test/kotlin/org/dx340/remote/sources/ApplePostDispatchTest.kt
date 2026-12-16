package org.dx340.remote.sources

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ApplePostDispatchTest {
    private fun dialog(): List<UiNode> {
        val rows = JSONObject(javaClass.getResource("/apple-offline-dialog.json")!!.readText()).getJSONArray("nodes")
        return (0 until rows.length()).map { rows.getJSONObject(it).let { n ->
            val path = n.getString("path")
            UiNode(path, path.substringBeforeLast('.', "").takeIf(String::isNotEmpty), n.getString("id"),
                n.getString("text"), n.getString("description"), n.getString("class"), n.getBoolean("clickable"), n.getBoolean("selected"))
        } }
    }
    @Test fun capturedSourceErrorIsReportedWithoutRequiringItsEnglishTextOrErrorNumber() {
        assertEquals("UI_UNEXPECTED_SCREEN", AppleUiModel.postDispatchFailure(dialog()))
        val localized = dialog().map { if (it.text.isNotEmpty()) it.copy(text = "Localized source message") else it }
        assertEquals("UI_UNEXPECTED_SCREEN", AppleUiModel.postDispatchFailure(localized))
    }
    @Test fun titlelessRegionNoticeStopsWithoutSelectingAnyAction() {
        val message = UiNode("0.0", "0", "com.apple.android.music:id/message",
            "This item is not currently available in your country or region.",
            className = "android.widget.TextView", clickable = true)
        val button = UiNode("0.1", "0", text = "OK", className = "android.widget.Button", clickable = true)
        val root = UiNode("0", null, className = "android.widget.FrameLayout")
        val dialog = listOf(root, message, button)
        assertEquals("APPLE_REGION_NOTICE", AppleUiModel.postDispatchFailure(dialog))
        assertEquals("APPLE_REGION_NOTICE", assertThrows(IllegalArgumentException::class.java) {
            AppleUiModel.parse(dialog, true)
        }.message)
        for (other in listOf(button.copy(text = "Accept"), button.copy(enabled = false),
            button.copy(parent = "2"), button.copy(clickable = false))) {
            assertNull(AppleUiModel.postDispatchFailure(listOf(root, message, other)))
        }
        assertNull(AppleUiModel.postDispatchFailure(listOf(root, message.copy(text = "Are you sure?"), button)))
        assertNull(AppleUiModel.postDispatchFailure(dialog + button.copy(path = "0.2", text = "Cancel")))
    }
    @Test fun normalLibraryRowsOrUnrelatedMessagesAreNotSourceErrorDialogs() {
        val nodes = dialog()
        val tab = UiNode("0.9", "0", "com.apple.android.music:id/action_library", description = "Library", selected = true)
        assertNull(AppleUiModel.postDispatchFailure(nodes + tab))
        assertNull(AppleUiModel.postDispatchFailure(nodes.filterNot { it.id.endsWith("/message") }))
        assertNull(AppleUiModel.postDispatchFailure(nodes.map { if (it.className == "android.widget.Button") it.copy(parent = "9") else it }))
        assertNull(AppleUiModel.postDispatchFailure(emptyList()))
        assertThrows(IllegalArgumentException::class.java) { AppleUiModel.postDispatchFailure(nodes + nodes.first()) }
    }
    private class Harness {
        var clock = 0L
        var issue: String? = null
        var sampleIssue: String? = null
        var samples = 0
        var lostReads = 0
        val callbacks = mutableListOf<Pair<Long, () -> Unit>>()
        val results = mutableListOf<String?>()
        val check = UiPostDispatchCheck({ clock }, { delay, task -> callbacks.add(clock + delay to task) },
            { issue }, { samples++; if (lostReads-- > 0) error("UI_TREE_CHANGED"); sampleIssue }, { results.add(it) })
        fun tick(at: Long? = null): () -> Unit {
            val (due, task) = callbacks.removeAt(0)
            clock = at ?: due; task(); return task
        }
    }
    @Test fun immediateFailureCompletesOnceAndLateCallbacksCannotReadOrReplaceIt() {
        val h = Harness(); h.sampleIssue = "UI_UNEXPECTED_SCREEN"; h.check.start()
        val late = h.tick(); h.sampleIssue = null; late(); h.check.cancel("STALE_LIBRARY")
        assertEquals(listOf("UI_UNEXPECTED_SCREEN"), h.results); assertEquals(1, h.samples)
        assertTrue(h.callbacks.isEmpty())
    }
    @Test fun oneMissingAndroidTreeCanOnlyRepeatAReadBeforeTheOriginalDeadline() {
        val soon = Harness(); soon.lostReads = 1; soon.check.start(); soon.tick()
        soon.sampleIssue = "UI_UNEXPECTED_SCREEN"; soon.tick()
        assertEquals(listOf("UI_UNEXPECTED_SCREEN"), soon.results)
        val ok = Harness(); ok.lostReads = 2; ok.check.start(); repeat(8) { ok.tick() }
        assertEquals(listOf<String?>(null), ok.results); assertEquals(1200L, ok.clock)
        val late = Harness(); late.lostReads = 1; late.check.start(); late.tick(); late.tick(1300)
        assertEquals(listOf("UI_TREE_CHANGED"), late.results)
        val lost = Harness(); lost.lostReads = 3; lost.check.start(); repeat(3) { lost.tick() }
        assertEquals(listOf("UI_TREE_CHANGED"), lost.results)
        assertTrue(lost.callbacks.isEmpty())
        val denied = Harness(); denied.lostReads = 1; denied.check.start(); denied.tick()
        denied.issue = "AUTHORIZATION_DENIED"; denied.tick()
        assertEquals(1, denied.samples); assertEquals(listOf("AUTHORIZATION_DENIED"), denied.results)
    }
    @Test fun cleanWindowFinishesAtOriginalBoundWithDispatchOnlyResult() {
        val h = Harness(); h.check.start()
        repeat(8) { h.tick() }
        assertEquals(1200L, h.clock); assertEquals(8, h.samples)
        assertEquals(listOf<String?>(null), h.results); assertTrue(h.callbacks.isEmpty())
        val delayed = Harness(); delayed.check.start(); delayed.tick(5000)
        assertEquals(0, delayed.samples); assertEquals(listOf<String?>(null), delayed.results)
    }
    @Test fun lostAuthorizationAndLifecycleCancellationStopSamplingWithoutReplayingAnAction() {
        val denied = Harness(); denied.check.start(); denied.issue = "AUTHORIZATION_DENIED"; denied.tick()
        assertEquals(listOf("AUTHORIZATION_DENIED"), denied.results); assertEquals(0, denied.samples)
        for (issue in listOf("UI_PERMISSION_REQUIRED", "UI_ACTION_INTERRUPTED", "STALE_LIBRARY")) {
            val h = Harness(); h.check.start(); h.check.cancel(issue); h.tick()
            assertEquals(listOf(issue), h.results); assertEquals(0, h.samples); assertTrue(h.callbacks.isEmpty())
        }
    }
    @Test fun backwardsClockStopsInsteadOfRenewingObservation() {
        val h = Harness(); h.clock = 100; h.check.start(); h.tick(99)
        assertEquals(listOf("UI_ACTION_INTERRUPTED"), h.results); assertEquals(0, h.samples)
        assertTrue(h.callbacks.isEmpty())
    }
}
