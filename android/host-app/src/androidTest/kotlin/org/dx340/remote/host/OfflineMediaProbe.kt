package org.dx340.remote.host

import android.app.Activity
import android.app.Instrumentation
import android.content.ComponentName
import android.graphics.BitmapFactory
import android.media.session.PlaybackState
import android.os.Bundle
import android.os.PowerManager
import android.os.SystemClock
import android.util.Base64
import org.dx340.remote.protocol.AuthorizationSession
import org.dx340.remote.sources.SourceRegistry
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** Test APK only. Exercise the installed source adapters without a BLE controller.
 * No player launches, transport commands, captured screens or exported media.
 * An explicit album AND filename must match exactly to read a listed recording. */
internal class OfflineMediaProbe(private val test: Instrumentation, args: Bundle?) {
    private val album = args?.getString("mangoAlbum")
    private val file = args?.getString("mangoFile")
    private val context get() = test.targetContext
    private val power get() = context.getSystemService(PowerManager::class.java)
    private val session = AuthorizationSession()
    private val lease = session.authorize("local-instrumentation")
    private lateinit var sources: SourceRegistry

    private fun <T> main(task: () -> T): T {
        val result = AtomicReference<Result<T>>()
        test.runOnMainSync { result.set(runCatching(task)) }
        return result.get().getOrThrow()
    }

    fun run() {
        val summary = JSONObject().put("kind", "physical-paused-source-adapters-no-ble")
        val tests = JSONArray()
        var passed = false
        try {
            require((album == null) == (file == null))
            summary.put("displayInitiallyOn", power.isInteractive).put("sources", tests)
            // Mango can publish its paused session only after the browser connects.
            val browserReady = CountDownLatch(1)
            main {
                sources = SourceRegistry(context, ComponentName(context, SessionListener::class.java)) {
                    if (::sources.isInitialized && sources.sources().getJSONObject(0).optString("browser") == "CONNECTED")
                        browserReady.countDown()
                }
                sources.start()
            }
            summary.put("mangoBrowserReady", browserReady.await(12, TimeUnit.SECONDS))
            for (source in SourceRegistry.PACKAGES) {
                val row = JSONObject().put("source", source)
                tests.put(row)
                val state = main { sources.select(source); sources.state() }
                require(state.getString("source") == source)
                row.put("playbackState", state.optInt("playbackState", -1))
                row.put("paused", state.optInt("playbackState") == PlaybackState.STATE_PAUSED)
                if (!row.getBoolean("paused")) continue
                val art = state.opt("artworkKey") as? String
                row.put("cover", if (art == null) JSONObject.NULL else cover(art))
                val key = state.opt("musicLyricsKey") as? String
                row.put("localAvailable", key != null)
                if (key == null) continue
                read(key, null, row, "automatic")
                val choices = read(key, "list", row, "versions")?.optJSONArray("items")
                if (source == "com.ibasso.music" && choices != null && album != null && file != null) {
                    val index = (0 until choices.length()).singleOrNull {
                        val item = choices.getJSONObject(it)
                        item.optString("album") == album && item.optString("name") == file
                    }
                    row.put("choiceFound", index != null)
                    if (index != null) {
                        row.put("choiceRank", index + 1)
                        read(key, choices.getJSONObject(index).getString("id"), row, "chosen")
                    }
                }
                val after = main { sources.state() }
                row.put("sameSongAndPosition", listOf("source", "musicLyricsKey", "position", "playbackState")
                    .all { state.opt(it) == after.opt(it) })
            }
            passed = true
        } catch (e: Exception) {
            summary.put("failure", e.javaClass.simpleName)
        } finally {
            session.clear()
            if (::sources.isInitialized) main { sources.close() }
            summary.put("displayFinallyOn", power.isInteractive)
            test.finish(if (passed) Activity.RESULT_OK else Activity.RESULT_CANCELED,
                Bundle().apply { putString("report", summary.toString()) })
        }
    }

    private fun cover(key: String): JSONObject {
        val response = main { sources.getArtwork(key) }
        val data = Base64.decode(response.getString("base64"), Base64.NO_WRAP)
        val digest = MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it.toInt() and 255) }
        check(response.getString("key") == key && key == digest && response.getString("mime") == "image/jpeg")
        val bitmap = checkNotNull(BitmapFactory.decodeByteArray(data, 0, data.size))
        return try {
            val samples = (1..9).flatMap { y ->
                (1..9).map { x -> bitmap.getPixel(x * bitmap.width / 10, y * bitmap.height / 10) }
            }
            JSONObject().put("width", bitmap.width).put("height", bitmap.height)
                .put("bytes", data.size).put("sampleColors", samples.distinct().size).put("verified", true)
        } finally { bitmap.recycle() }
    }

    private fun read(key: String, version: String?, row: JSONObject, name: String): JSONObject? {
        val started = SystemClock.elapsedRealtime()
        val done = CountDownLatch(1)
        var result: JSONObject? = null
        var error: String? = null
        main {
            sources.lyrics(key, { session.isCurrent(lease) }, true, version, lease) { data, issue ->
                result = data
                error = issue
                done.countDown()
            }
        }
        check(done.await(30, TimeUnit.SECONDS))
        val stats = JSONObject().put("ms", SystemClock.elapsedRealtime() - started)
        row.put(name, stats)
        val value = result ?: run {
            stats.put("error", error?.takeIf { it.matches(Regex("[A-Z_]{1,64}")) } ?: "NO_RESULT")
            return null
        }
        check(error == null && value.getString("key") == key)
        if (version == "list") {
            check(value.getString("format") == "music-versions")
            stats.put("count", value.getJSONArray("items").length()).put("limited", value.getBoolean("limited"))
        } else {
            check(value.getString("format") == "music-lrc" && !value.getBoolean("excerpt"))
            if (version != null) check(value.getString("version") == version)
            val text = value.getString("text")
            val time = Regex("""\[\d{1,3}:\d{2}(?:[.:]\d+)?]""")
            stats.put("bytes", text.toByteArray().size).put("timedLines", text.lineSequence().count(time::containsMatchIn))
                .put("matched", true)
        }
        return value
    }
}
