package org.dx340.remote.host

import android.accessibilityservice.AccessibilityService
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.view.Gravity
import android.widget.TextView
import java.util.UUID

/** Short-lived, non-exported bridge to Android's screen APIs. No overlay, credentials,
 * lock setting changes or permanent wake lock. Only a live user request can start it. */
internal object LibraryWake {
    private const val OPTION = "allowScreenForLibrary"
    private val main by lazy { Handler(Looper.getMainLooper()) }
    private data class Request(val id: String, val expires: Long, val allowed: () -> Boolean,
                               val done: (String?) -> Unit, val opening: Boolean, var activity: Activity? = null)
    private var pending: Request? = null
    private fun prefs(c: Context) = c.getSharedPreferences("library-options", Context.MODE_PRIVATE)
    fun enabled(c: Context) = prefs(c).getBoolean(OPTION, false)
    fun set(c: Context, enabled: Boolean) {
        prefs(c).edit().putBoolean(OPTION, enabled).apply()
        if (!enabled) cancel()
    }
    fun cancel() { pending?.let { finish(it.id, "UI_ACTION_INTERRUPTED") } }
    fun awake(c: Context): Boolean {
        val lock = c.getSystemService(KeyguardManager::class.java)
        return c.getSystemService(PowerManager::class.java).isInteractive && !lock.isKeyguardLocked && !lock.isDeviceLocked
    }
    fun permitted(c: Context): Boolean {
        val lock = c.getSystemService(KeyguardManager::class.java)
        return allowed(enabled(c), lock.isDeviceSecure, lock.isKeyguardSecure, lock.isDeviceLocked)
    }
    fun allowed(optIn: Boolean, deviceSecure: Boolean, keyguardSecure: Boolean, locked: Boolean) =
        optIn && !deviceSecure && !keyguardSecure && !locked
    fun prepare(service: AccessibilityService, authorized: () -> Boolean, done: (String?) -> Unit) {
        if (!authorized()) return done("AUTHORIZATION_DENIED")
        if (awake(service)) return done(null)
        if (!permitted(service)) return done("UI_SCREEN_UNLOCK_REQUIRED")
        start(service, authorized, false, done)
    }

    // A separate opaque, non-exported Activity lets Android deliver the
    // first stop/start before we hand out controls. It never wakes a display
    // or dismisses a lock. Finish returns naturally to the visible app.
    fun openingApple(service: AccessibilityService, authorized: () -> Boolean, done: (String?) -> Unit) {
        if (!authorized() || !permitted(service) || !awake(service)) return done("UI_ACTION_INTERRUPTED")
        start(service, authorized, true, done)
    }

    private fun start(service: AccessibilityService, authorized: () -> Boolean, opening: Boolean,
                      done: (String?) -> Unit) {
        if (pending != null) return done("UI_BUSY")
        val id = UUID.randomUUID().toString()
        pending = Request(id, SystemClock.elapsedRealtime() + 2300, authorized, done, opening)
        val failure = if (opening) "UI_ACTION_INTERRUPTED" else "UI_SCREEN_UNLOCK_REQUIRED"
        main.postDelayed({ finish(id, failure) }, 2300)
        val screen = if (opening) AppleOpeningActivity::class.java else LibraryWakeActivity::class.java
        try {
            service.startActivity(Intent(service, screen)
                .putExtra("request", id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION or
                    Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS))
        } catch (_: Exception) { finish(id, failure) }
    }
    fun valid(c: Context, id: String): Boolean {
        val request = pending ?: return false
        return request.id == id && request.expires >= SystemClock.elapsedRealtime() &&
            request.allowed() && permitted(c) && (!request.opening || awake(c))
    }
    fun attach(activity: Activity, id: String): Boolean {
        val request = pending ?: return false
        if (request.opening != (activity is AppleOpeningActivity) || !valid(activity, id) ||
            request.activity != null) return false
        request.activity = activity
        return true
    }
    fun finish(id: String, issue: String?) {
        val request = pending?.takeIf { it.id == id } ?: return
        pending = null
        val screen = request.activity
        screen?.finish()
        if (issue != null || screen == null) request.done(issue ?: "UI_SCREEN_UNLOCK_REQUIRED")
        else main.postDelayed({
            request.done(when {
                !request.allowed() -> "AUTHORIZATION_DENIED"
                !enabled(screen) || !awake(screen) -> "UI_SCREEN_UNLOCK_REQUIRED"
                else -> null
            })
        }, 200)
    }
}

class AppleOpeningActivity : Activity() {
    private val id by lazy { intent?.getStringExtra("request").orEmpty() }
    private var started = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!LibraryWake.attach(this, id)) { finish(); return }
        setContentView(TextView(this).apply {
            gravity = Gravity.CENTER
            textSize = 18f
            setText(R.string.opening_apple_music)
        })
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (isFinishing || isDestroyed || started || !hasFocus) return
        started = true
        window.decorView.postDelayed({
            if (!isFinishing && !isDestroyed)
                LibraryWake.finish(id, if (hasWindowFocus() && LibraryWake.valid(this, id)) null
                    else "UI_ACTION_INTERRUPTED")
        }, 470)
    }

    override fun onPause() {
        super.onPause()
        if (!isFinishing) LibraryWake.finish(id, "UI_ACTION_INTERRUPTED")
    }
}

class LibraryWakeActivity : Activity() {
    private val id by lazy { intent?.getStringExtra("request").orEmpty() }
    private var asked = false
    private var readySince = 0L
    private var resumed = 0L
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (!LibraryWake.attach(this, id)) { finish(); return }
        setShowWhenLocked(true)
        setTurnScreenOn(true)
    }
    override fun onResume() {
        super.onResume()
        if (!isFinishing && resumed == 0L) {
            resumed = SystemClock.elapsedRealtime()
            window.decorView.postDelayed({ checkScreen() }, 100)
        }
    }
    private fun checkScreen() {
        if (isDestroyed || isFinishing) return
        if (!LibraryWake.valid(this, id)) { LibraryWake.finish(id, "UI_SCREEN_UNLOCK_REQUIRED"); return }
        val lock = getSystemService(KeyguardManager::class.java)
        val now = SystemClock.elapsedRealtime()
        // The display can become interactive before the swipe screen is drawn.
        // Let Android settle before dismissing it and before handing focus back.
        if (LibraryWake.awake(this) && hasWindowFocus()) {
            if (readySince == 0L) readySince = now
            if (now - readySince >= 420 && now - resumed >= 650) { LibraryWake.finish(id, null); return }
        } else readySince = 0L
        if (!asked && now - resumed >= 300 && hasWindowFocus() && lock.isKeyguardLocked && !lock.isDeviceSecure && !lock.isKeyguardSecure && !lock.isDeviceLocked) {
            asked = true
            lock.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissCancelled() = LibraryWake.finish(id, "UI_SCREEN_UNLOCK_REQUIRED")
                override fun onDismissError() = LibraryWake.finish(id, "UI_SCREEN_UNLOCK_REQUIRED")
            })
        }
        window.decorView.postDelayed({ checkScreen() }, 80)
    }
}
