package org.dx340.remote.host

import android.app.Activity
import android.os.Bundle
import android.text.InputFilter
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.widget.*
import org.dx340.remote.sources.VolumeSample

/** The two wheel confirmations only observe levels. No setup data is written to disk. */
class VolumeCheckActivity : Activity() {
    private lateinit var body: LinearLayout
    private lateinit var summary: TextView
    private lateinit var step: TextView
    private lateinit var level: TextView
    private lateinit var range: TextView
    private lateinit var guide: TextView
    private lateinit var message: TextView
    private lateinit var output: EditText
    private lateinit var ceiling: Button
    private lateinit var enable: Button
    private lateinit var begin: Button
    private lateinit var heardDown: Button
    private lateinit var returnStep: Button
    private lateinit var heardUp: Button
    private lateinit var cancel: Button
    private lateinit var more: Button
    private lateinit var options: LinearLayout
    private lateinit var rename: LinearLayout
    private lateinit var sources: List<Button>
    private var expanded = false
    private var suggestion = "Player output"
    private var suggestedFor: String? = null
    private var wasReady = false
    private var displayed: VolumeSample? = null
    private var displayedCheck = ""
    private val control get() = HostService.instance?.sources?.outputVolume?.control
    private val poll = object : Runnable {
        override fun run() {
            // Wheel turns can arrive without a media-session callback.
            if (control?.check == null || control?.check?.phase == "wheel") refresh()
            body.postDelayed(this, 500)
        }
    }

    private fun dp(n: Int) = (n * resources.displayMetrics.density).toInt()
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "Phone volume"
        expanded = savedInstanceState?.getBoolean("expanded") == true
        body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(16), dp(20), dp(24))
        }
        setContentView(ScrollView(this).apply {
            addView(body)
            setOnApplyWindowInsetsListener { view, insets ->
                val bars = insets.getInsets(WindowInsets.Type.systemBars())
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
                insets
            }
        })
        text("Phone volume", 28f).setAccessibilityHeading(true)
        summary = text("", 16f)
        step = text("", 20f).apply {
            setPadding(0, dp(20), 0, dp(4))
            setAccessibilityHeading(true)
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        level = text("", 32f).apply { fontFeatureSettings = "tnum" }
        range = text("", 18f).apply { fontFeatureSettings = "tnum" }
        guide = text("")
        ceiling = button("Use current volume as maximum", guardLevel = true, primary = true) {
            run {
                control?.chooseCeiling(outputName(), current())
                expanded = false
            }
        }
        enable = button("Enable phone control", guardLevel = true, primary = true) {
            run { control?.confirmWheelRange(displayedCheck, current().current) }
        }
        message = text("").apply { accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE }
        heardDown = button("I heard the quieter step") { run { control?.confirmDown(displayedCheck) } }
        returnStep = button("Return to starting volume") { run { control?.returnStep(displayedCheck, ::complete) } }
        heardUp = button("I heard the return · enable this range") { run { control?.confirmReturn(displayedCheck) } }
        cancel = button("Cancel setup") {
            run {
                val current = control ?: error("VOLUME_SOURCE_NOT_READY")
                val pending = current.check?.takeIf { it.id == displayedCheck } ?: error("EXPIRED_VOLUME_CHECK")
                if (pending.phase == "wheel") current.cancelWheelCheck(pending.id) else current.reset()
                message.setText(R.string.volume_setup_cancelled)
            }
        }
        more = button("More options") { expanded = !expanded; refresh() }
        options = group()
        rename = group(options)
        val nameLabel = text("Output name (optional)", 16f, rename)
        output = EditText(this).apply {
            id = View.generateViewId()
            nameLabel.labelFor = id
            hint = "Player output"
            minHeight = dp(48)
            setSingleLine()
            filters = arrayOf(InputFilter.LengthFilter(80))
            setText(savedInstanceState?.getString("outputLabel").orEmpty())
        }
        rename.addView(output)
        button("Refresh level", parent = options) { refresh() }
        sources = listOf("Mango Player" to "com.ibasso.music", "Apple Music" to "com.apple.android.music").map { (name, pkg) ->
            button("Choose $name", parent = options) { run { HostService.instance?.sources?.select(pkg) } }
        }
        begin = button("Alternative · test one step quieter", guardLevel = true, parent = options) {
            run {
                control?.begin(outputName(), current(), ::complete)
                expanded = false
            }
        }
        button("Use normal volume · clear all limits", parent = options) {
            run {
                control?.reset()
                message.setText(R.string.volume_ranges_cleared)
                expanded = false
            }
        }
        button("Back to Companion") { finish() }
        text("Check the level after changing headphones, amp or gain. Optional limits apply until the output changes or Companion restarts.", 15f)
        refresh()
    }

    private fun outputName() = volumeName(output.text.toString(), suggestion)
    private fun current() = displayed ?: error("VOLUME_SOURCE_NOT_READY")
    private fun group(parent: LinearLayout = body) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
    }.also { parent.addView(it, LinearLayout.LayoutParams(-1, -2)) }
    private fun text(value: String, size: Float = 17f, parent: LinearLayout = body) = TextView(this).apply {
        text = value; textSize = size; setPadding(0, dp(4), 0, dp(8))
    }.also { parent.addView(it) }

    private fun button(value: String, guardLevel: Boolean = false, primary: Boolean = false,
                       parent: LinearLayout = body, action: () -> Unit): Button {
        // Observe the level at touch-down, leaving click dispatch (including accessibility)
        // to the platform Button. OutputVolume also re-reads the level at confirmation.
        var atTouch: Pair<VolumeSample?, String>? = null
        val button = if (!guardLevel) Button(this) else object : Button(
            this@VolumeCheckActivity, null,
            if (primary) 0 else android.R.attr.buttonStyle,
            if (primary) android.R.style.Widget_Material_Button_Colored else 0
        ) {
            override fun dispatchTouchEvent(event: MotionEvent): Boolean {
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> atTouch = displayed to displayedCheck
                    MotionEvent.ACTION_CANCEL -> atTouch = null
                }
                val handled = super.dispatchTouchEvent(event)
                if (event.actionMasked == MotionEvent.ACTION_UP) {
                    // A release outside the button may not produce a click.
                    val released = atTouch
                    post { if (atTouch === released) atTouch = null }
                }
                return handled
            }
        }
        button.text = value
        button.isAllCaps = false
        button.minHeight = dp(52)
        button.setOnClickListener {
            val captured = atTouch
            atTouch = null
            if (captured != null && captured != (displayed to displayedCheck)) complete("STALE_VOLUME")
            else action()
        }
        parent.addView(button)
        return button
    }

    private fun run(action: () -> Unit) {
        try { message.text = ""; action(); refresh() }
        catch (e: Exception) { complete(e.message ?: "VOLUME_NOT_OBSERVED") }
    }
    private fun complete(error: String?) {
        message.text = when (error) {
            null -> "Player level updated. Confirm only what you heard."
            "STALE_VOLUME", "VOLUME_PROFILE_CHANGED" -> "The output or level changed. Check it before continuing."
            else -> "Check interrupted. Check the level before trying again."
        }
        refresh()
    }
    private fun View.show(visible: Boolean) {
        visibility = if (visible) View.VISIBLE else View.GONE
    }
    private fun TextView.display(value: String) {
        if (text.toString() != value) text = value
    }

    private fun refresh() {
        val registry = HostService.instance?.sources
        val volume = registry?.outputVolume
        val active = volume?.control
        val sample = runCatching { active?.sample() }.getOrNull()
        val check = active?.check
        val busy = active?.busy == true
        val proof = sample?.let { active?.proof(it) }
        val initial = check == null && proof == null
        val ready = sample?.ready == true
        val name = if (registry?.selected == "com.ibasso.music") "Mango Player" else "Apple Music"
        val unavailable = when {
            registry == null -> "Start phone control in Companion."
            sample == null -> "Volume is unavailable. Check the player output."
            else -> "Play a song in $name. Pause other music apps and use an adjustable output."
        }
        if (sample != null && volume != null && (suggestedFor != sample.key || ready && !wasReady)) {
            val replace = (suggestedFor != null && suggestedFor != sample.key) ||
                output.text.isBlank() || output.text.toString() == suggestion
            suggestion = volume.suggestedLabel(sample)
            if (replace) output.setText(suggestion)
            suggestedFor = sample.key
        }
        wasReady = ready
        val state = if (initial && !expanded && !busy) {
            val direct = sample?.let { active?.levelToken(it) } != null
            if (direct) WheelSetup("Ready for phone control",
                "On your phone, drag the volume slider or tap − or +. You can also use the wheel.")
            else WheelSetup("Volume unavailable", unavailable)
        } else wheelSetup(sample, check, proof, busy, unavailable)
        displayed = sample
        displayedCheck = check?.id.orEmpty()
        summary.display(if (registry == null) "Companion is off" else "$name · ${check?.label ?: proof?.label ?: outputName()}")
        step.display(state.title)
        level.show(sample != null)
        level.display("Volume ${sample?.current ?: "—"}")
        range.show(state.range != null)
        range.display(state.range.orEmpty())
        guide.display(state.instruction)
        ceiling.show(initial && state.action != null)
        enable.show(check?.phase == "wheel" && state.action != null)
        ceiling.isEnabled = initial && state.allowed
        enable.isEnabled = check?.phase == "wheel" && state.allowed
        if (initial) state.action?.let { ceiling.display(it) }
        heardDown.show(!busy && check?.phase == "down")
        returnStep.show(!busy && check?.phase == "return")
        heardUp.show(!busy && check?.phase == "up")
        cancel.show(check != null)
        cancel.isEnabled = !busy
        cancel.display(if (check?.phase == "wheel") "Cancel setup" else "Cancel and clear ranges")
        more.show(check == null && !busy)
        more.display(if (expanded) "Hide options" else "Optional volume limits and sources")
        options.show(check == null && expanded && !busy)
        rename.show(initial)
        sources.forEach { it.show(initial && registry != null) }
        begin.show(initial)
        begin.isEnabled = initial && state.allowed
        message.show(message.text.isNotEmpty())
    }

    override fun onResume() {
        super.onResume()
        HostService.instance?.observer = { runOnUiThread { refresh() } }
        refresh(); body.postDelayed(poll, 500)
    }
    override fun onPause() {
        body.removeCallbacks(poll)
        HostService.instance?.observer = null
        super.onPause()
    }
    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean("expanded", expanded)
        if (outputName() != suggestion) outState.putString("outputLabel", output.text.toString())
        super.onSaveInstanceState(outState)
    }
}
