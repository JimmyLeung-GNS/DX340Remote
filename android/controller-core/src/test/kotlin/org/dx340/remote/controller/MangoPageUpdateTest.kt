package org.dx340.remote.controller

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class MangoPageUpdateTest {
    private val source = "com.ibasso.music"
    private val page = JSONObject().put("scopeSource", source).put("scopeEpoch", "epoch").put("uiAssisted", true)
        .put("revision", "v1").put("parent", "mango-ui:1:scroll").put("backId", "mango-ui:1:back")
        .put("items", JSONArray().apply {
            for (i in 0..1) put(JSONObject().put("id", "mango-ui:1:$i").put("title", "Song $i"))
        })
    private fun next(n: Int) = JSONObject().put("previousRevision", "v${n - 1}").put("revision", "v$n")
        .put("parent", "mango-ui:$n:scroll").put("backId", "mango-ui:$n:back")
        .put("itemIds", JSONArray().put("mango-ui:$n:0").put("mango-ui:$n:1"))

    @Test fun multipleRenewalsKeepLabelsAndScrollButNeverAnOldAction() {
        for (n in 2..4) {
            assertTrue(MangoPageUpdate.apply(page, next(n), source, "epoch"))
            assertFalse(MangoPageUpdate.apply(page, next(n), source, "epoch"))
            assertEquals("v1", page.getString("viewRevision"))
            assertEquals("mango-ui:1:scroll", page.getString("viewParent"))
            assertEquals("v$n", page.getString("revision"))
            for (i in 0..1) {
                val item = page.getJSONArray("items").getJSONObject(i)
                assertEquals("mango-ui:$n:$i", item.getString("id"))
                assertEquals("Song $i", item.getString("title"))
            }
        }
    }

    @Test fun appleHeaderControlsAreRenewedAsOnePairDistinctFromAllRows() {
        val apple = "com.apple.android.music"
        fun appleData(input: JSONObject, n: Int) = JSONObject(input.toString().replace("mango-ui:", "ui:apple:"))
            .put("playlistPlayId", "ui:apple:$n:play").put("playlistShuffleId", "ui:apple:$n:shuffle")
        val old = appleData(page, 1).put("scopeSource", apple).put("appleLayout", "tracks")
        fun fresh() = appleData(next(2), 2)
        val before = old.toString()
        for (bad in listOf(fresh().apply { remove("playlistShuffleId") }, fresh().put("playlistPlayId", 4),
            fresh().put("playlistPlayId", "ui:apple:1:shuffle"), fresh().put("playlistShuffleId", "ui:apple:2:0"),
            fresh().put("playlistPlayId", "ui:apple:2:shuffle"), fresh().put("playlistPlayId", "ui:apple:1:back"),
            fresh().put("playlistShuffleId", "mango-ui:2:shuffle"), fresh().put("playlistShuffleId", JSONObject.NULL))) {
            assertFalse(MangoPageUpdate.apply(old, bad, apple, "epoch"))
            assertEquals(before, old.toString())
        }
        assertTrue(MangoPageUpdate.apply(old, fresh(), apple, "epoch"))
        assertEquals("ui:apple:2:play", old.getString("playlistPlayId"))
        assertEquals("ui:apple:2:shuffle", old.getString("playlistShuffleId"))
        assertFalse(MangoPageUpdate.apply(old, fresh(), apple, "epoch"))
        assertFalse(MangoPageUpdate.apply(page, next(2).put("playlistPlayId", "mango-ui:2:play")
            .put("playlistShuffleId", "mango-ui:2:shuffle"), source, "epoch"))
    }

    @Test fun badProofDoesNotPartiallyUpdateThePage() {
        val before = page.toString()
        assertFalse(MangoPageUpdate.apply(page, next(2), source, "new-epoch"))
        assertFalse(MangoPageUpdate.apply(page, next(2), "com.apple.android.music", "epoch"))
        assertFalse(MangoPageUpdate.apply(page, next(2).put("revision", 1), source, "epoch"))
        assertFalse(MangoPageUpdate.apply(page, next(2).put("itemIds", JSONArray().put("mango-ui:2:0").put(1)), source, "epoch"))
        assertEquals(before, page.toString())
        assertFalse(MangoPageUpdate.apply(page.put("invalidated", true), next(2), source, "epoch"))
    }
}
