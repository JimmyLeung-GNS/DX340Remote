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
