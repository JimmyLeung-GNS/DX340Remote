package org.dx340.remote.protocol

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class MangoRenewalTest {
    @Test fun sharedRenewalValidation() {
        fun frame(o: JSONObject): MangoRenewal.Frame {
            val ids = o.getJSONArray("ids")
            return MangoRenewal.Frame(o.getString("revision"), o.getString("parent"), o.getString("back"),
                (0 until ids.length()).map { ids.getString(it) }, o.opt("previousId") as? String)
        }
        val cases = JSONArray(javaClass.getResource("/mango-renewal.json")!!.readText())
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            assertEquals(c.getString("name"), c.getBoolean("valid"), MangoRenewal.valid(c.getString("source"),
                c.getString("previous"), frame(c.getJSONObject("old")), frame(c.getJSONObject("fresh"))))
        }
    }
}
