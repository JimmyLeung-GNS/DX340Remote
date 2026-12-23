package org.dx340.remote.host

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Build
import android.util.Base64
import android.view.Display
import org.dx340.remote.sources.ApplePlaylistLayout
import org.dx340.remote.sources.ApplePlaylistLayout.Area
import org.dx340.remote.sources.ParsedAppleUi
import org.dx340.remote.sources.UiNode
import org.dx340.remote.sources.UiWindow
import org.dx340.remote.sources.UiWindowGuard
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.security.MessageDigest

/** Opt-in, player-side thumbnail crops only. The original buffer is never
 * encoded, saved, or transmitted. Do not request a capture outside Apple Music. */
internal object AppleCovers {
    private const val OPTION = "appleCoverPreviews"
    private fun options(c: Context) = c.getSharedPreferences("library-options", Context.MODE_PRIVATE)
    fun enabled(c: Context) = options(c).getBoolean(OPTION, false)
    fun set(c: Context, enabled: Boolean) = options(c).edit().putBoolean(OPTION, enabled).apply()
    fun supported(c: Context) = runCatching {
        c.packageManager.getPackageInfo(AppleMusicAccessibilityService.PACKAGE, 0).let {
            it.versionName == "7.1.0" && it.longVersionCode == 1635L
        }
    }.getOrDefault(false)

    private fun Rect.area() = Area(left, top, right, bottom)
    private val display = Area(0, 0, 1080, 2160)
    fun plan(service: AppleMusicAccessibilityService, window: Int, parsed: ParsedAppleUi,
             nodes: List<UiNode>, boxes: Map<String, Rect>): List<ApplePlaylistLayout.Crop> {
        if (!enabled(service) || parsed.downloadedRoot || !supported(service) || service.readiness() != null ||
            service.resources.displayMetrics.densityDpi != 420) return emptyList()
        val root = service.rootInActiveWindow ?: return emptyList()
        if (root.windowId != window || root.packageName?.toString() != AppleMusicAccessibilityService.PACKAGE ||
            !root.isVisibleToUser || root.isPassword || root.isEditable) return emptyList()
        val windows = service.windows
        if (!UiWindowGuard.permits(window, windows.map { UiWindow(it.id, it.type, it.layer, it.isActive, it.isFocused) }))
            return emptyList()
        val own = windows.singleOrNull { it.id == window && it.isFocused } ?: return emptyList()
        if (own.displayId != Display.DEFAULT_DISPLAY || Rect().also(own::getBoundsInScreen).area() != display)
            return emptyList()
        val blocked = windows.filter { it.layer > own.layer && it.displayId == own.displayId }
            .map { Rect().also(it::getBoundsInScreen).area() }
        return ApplePlaylistLayout.plan(nodes, parsed.rows, parsed.title, boxes.mapValues { it.value.area() }, display, blocked)
    }

    fun capture(service: AppleMusicAccessibilityService, window: Int, plan: List<ApplePlaylistLayout.Crop>,
                data: JSONObject, known: Set<String>, confirm: () -> Boolean, finish: (String) -> Unit) {
        val capture = ApplePreviewCapture(
            clock = android.os.SystemClock::elapsedRealtime,
            later = { delay, task -> android.os.Handler(service.mainLooper).postDelayed(task, delay) },
            confirm = confirm, finish = finish)
        val callback = object : AccessibilityService.TakeScreenshotCallback {
            override fun onFailure(errorCode: Int) =
                capture.failed(errorCode == AccessibilityService.ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT,
                    "unavailable-$errorCode")
            override fun onSuccess(screenshot: AccessibilityService.ScreenshotResult) {
                val buffer = screenshot.hardwareBuffer
                var result = "unverified"
                try {
                    if (buffer.width != display.width || buffer.height != display.height || !confirm()) return
                    val hardware = Bitmap.wrapHardwareBuffer(buffer, screenshot.colorSpace) ?: return
                    try {
                        result = "finished"
                        val items = data.getJSONArray("items")
                        val included = mutableSetOf<String>()
                        val budget = ApplePreviewBudget(data.toString().toByteArray().size, plan.size,
                            plan.any { it.index == ApplePlaylistLayout.HEADER })
                        for (crop in plan) {
                            if (budget.full) break
                            val a = crop.area
                            val part = Bitmap.createBitmap(hardware, a.x, a.y, a.width, a.height)
                            val header = crop.index == ApplePlaylistLayout.HEADER
                            val (jpeg, base64) = try { encode(part, crop.side, budget, header) } finally { part.recycle() } ?: continue
                            val hash = MessageDigest.getInstance("SHA-256").digest(jpeg).joinToString("") { "%02x".format(it.toInt() and 255) }
                            val keyOnly = hash.take(16) in known || hash in included
                            if (!budget.reserve(if (keyOnly) "" else base64, header)) continue
                            val row = if (crop.index == ApplePlaylistLayout.HEADER) data else items.getJSONObject(crop.index)
                            row.put("thumbKey", hash)
                            if (!keyOnly) {
                                row.put("thumb", base64)
                                included += hash
                            }
                        }
                    } finally { hardware.recycle() }
                } catch (_: Exception) {
                    // Optional previews cannot make a verified text page fail.
                    result = "unavailable"
                } finally {
                    buffer.close()
                    finish(result)
                }
            }
        }
        capture.start {
            if (Build.VERSION.SDK_INT >= 34) service.takeScreenshotOfWindow(window, service.mainExecutor, callback)
            else service.takeScreenshot(Display.DEFAULT_DISPLAY, service.mainExecutor, callback)
        }
    }

    private fun encode(part: Bitmap, side: Int, budget: ApplePreviewBudget, header: Boolean): Pair<ByteArray, String>? {
        val pixels = part.copy(Bitmap.Config.ARGB_8888, false) ?: return null
        try {
            // Reject solid placeholders without encoding them. Test the interior
            // as well as the diagonal so a dark or letterboxed cover can pass.
            val first = pixels.getPixel(pixels.width / 2, pixels.height / 2)
            if ((1..7).all { y -> (1..7).all { x ->
                pixels.getPixel(pixels.width * x / 8, pixels.height * y / 8) == first
            } }) return null
            val out = ByteArrayOutputStream()
            // A detailed photo can exceed a small budget even at quality 12.
            // A smaller image at a useful quality is preferable to a blank row.
            val sizes = when {
                side > 100 -> intArrayOf(side, 88, 68, 54, 40, 32, 24, 16)
                side >= 80 -> intArrayOf(side, 64, 48, 32, 24, 16)
                else -> intArrayOf(side, 42, 32, 24, 16)
            }
            val limit = if (side > 100) 2300 else if (side >= 80) 1340 else 1060
            for (width in sizes) {
                val small = Bitmap.createScaledBitmap(pixels, width, width, true)
                try {
                    for (quality in intArrayOf(70, 43, 25, 16)) {
                        out.reset()
                        if (small.compress(Bitmap.CompressFormat.JPEG, quality, out) && out.size() in 1..limit) {
                            val jpeg = out.toByteArray()
                            val base64 = Base64.encodeToString(jpeg, Base64.NO_WRAP)
                            if (budget.fitsImage(base64, header)) return jpeg to base64
                        }
                    }
                } finally { if (small !== pixels) small.recycle() }
            }
            return null
        } finally { pixels.recycle() }
    }
}
