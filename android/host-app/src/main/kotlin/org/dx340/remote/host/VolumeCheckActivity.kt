package org.dx340.remote.host

import android.app.Activity
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.widget.*
import org.dx340.remote.sources.VolumeSample

/** The wheel flow only observes the two levels the listener chooses. Nothing is saved to disk. */
class VolumeCheckActivity : Activity() {
    private lateinit var body: LinearLayout
    private lateinit var summary: TextView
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
    private lateinit var sources: List<Button>
    private var displayed: VolumeSample? = null
    private var displayedCheck = ""
    private val control get() = HostService.instance?.sources?.outputVolume?.control
    private val poll = object : Runnable {
        override fun run() {
            // Some players report wheel moves without a media-session callback.
            if (control?.check == null || control?.check?.phase == "wheel") refresh()
            body.postDelayed(this, 600)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "Phone volume"
        val margin = (20 * resources.displayMetrics.density).toInt()
        body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(margin, margin, margin, margin)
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
        summary = text("", 22f)
        guide = text("")
        output = EditText(this).apply {
            hint = "Output name, e.g. AMP15 wired"
            setSingleLine()
            setText(savedInstanceState?.getString("outputLabel") ?: "")
        }
        body.addView(output)
        ceiling = button("Use current level as maximum", guardLevel = true) {
            run { control?.chooseCeiling(output.text.toString(), current()) }
        }
        enable = button("Confirm range", guardLevel = true) {
            run { control?.confirmWheelRange(displayedCheck, current().current) }
        }
        message = text("").apply { accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE }
        heardDown = button("I heard the quieter step") { run { control?.confirmDown(displayedCheck) } }
        returnStep = button("Return to starting volume") { run { control?.returnStep(displayedCheck, ::complete) } }
        heardUp = button("I heard the return · enable this range") { run { control?.confirmReturn(displayedCheck) } }
        cancel = button("Clear range") {
            run { control?.reset(); message.text = "Range cleared. The level stays where you left it." }
        }
        button("Refresh level") { refresh() }
        button("Back to Companion") { finish() }
        text("Use one music app at a time", 20f).setAccessibilityHeading(true)
        sources = listOf("Mango Player" to "com.ibasso.music", "Apple Music" to "com.apple.android.music").map { (name, pkg) ->
            button("Choose $name") { run { HostService.instance?.sources?.select(pkg) } }
        }
        text("An output change or service restart clears the range. Check it again after changing headphones, amp or gain. Some switches aren’t detected.")
        begin = button("Alternative · test one step quieter", guardLevel = true) {
            run { control?.begin(output.text.toString(), current(), ::complete) }
        }
        refresh()
    }
    private fun current() = displayed ?: error("VOLUME_SOURCE_NOT_READY")
    private fun text(value: String, size: Float = 17f) = TextView(this).apply {
        text = value; textSize = size; setPadding(0, 10, 0, 10)
    }.also { body.addView(it) }
    private fun button(value: String, guardLevel: Boolean = false, action: () -> Unit): Button =
        Button(this).apply {
        // The wheel may move while a finger is down. A refreshed label is not
        // consent to accept a different maximum, minimum or test level.
        var atTouch: Pair<VolumeSample?, String>? = null
        text = value; isAllCaps = false; minHeight = (50 * resources.displayMetrics.density).toInt()
        if (guardLevel) setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> atTouch = displayed to displayedCheck
                MotionEvent.ACTION_CANCEL -> atTouch = null
            }
            false
        }
        setOnClickListener {
            val captured = atTouch
            atTouch = null
            if (captured != null && captured != (displayed to displayedCheck)) complete("STALE_VOLUME")
            else action()
        }
    }.also { body.addView(it) }
    private fun run(action: () -> Unit) {
        try { message.text = ""; action(); refresh() }
        catch (e: Exception) { complete(e.message ?: "VOLUME_NOT_OBSERVED") }
    }
    private fun complete(error: String?) {
        message.text = when (error) {
            null -> "Player level updated. Confirm only what you heard."
            "OUTPUT_LABEL_REQUIRED" -> "Name this output first."
            "STALE_VOLUME", "VOLUME_PROFILE_CHANGED" -> "The output or level changed. Check it before continuing."
            else -> "Check interrupted. Refresh the level. No automatic adjustment was sent."
        }
        refresh()
    }
    private fun refresh() {
        val registry = HostService.instance?.sources
        val sample = runCatching { control?.sample() }.getOrNull()
        val data = registry?.outputVolume?.state(sample)
        val check = control?.check
        val busy = control?.busy == true
        val proof = sample?.let { control?.proof(it) }
        displayed = sample; displayedCheck = check?.id ?: ""
        val name = if (registry?.selected == "com.ibasso.music") "Mango Player" else "Apple Music"
        val level = sample?.current
        val high = check?.sample?.current
        val ready = !busy && sample?.ready == true
        summary.text = if (registry == null) "Start phone control in Companion." else
            "$name · ${level ?: "—"}" + if (proof != null) "\n${proof.label} · ${proof.low}–${proof.high}" else ""
        guide.text = when {
            busy -> "Checking the new level…"
            check?.phase == "wheel" -> "Maximum $high. Turn the wheel down to the quietest level you want to use. Confirm only after hearing both levels. Your phone will change one step per tap."
            check?.phase == "down" -> "Did the one-step decrease sound quieter?"
            check?.phase == "return" -> "Return only to the level at the start of this check."
            check?.phase == "up" -> "Did you hear the return to the initial level?"
            proof != null -> "Use Volume down and Volume up on the phone while playing. Clear the range to choose new limits."
            !ready -> data?.optString("reason") ?: "Play the selected app first."
            else -> "1. Use the wheel to choose a comfortable maximum. Name the output and confirm this level. The phone will never request a higher level."
        }
        if (check != null && output.text.toString() != check.label) output.setText(check.label)
        val initial = check == null && proof == null
        sources.forEach { it.isEnabled = initial && !busy && registry != null }
        output.visibility = if (initial) View.VISIBLE else View.GONE
        output.isEnabled = initial && !busy
        ceiling.visibility = if (initial) View.VISIBLE else View.GONE
        ceiling.isEnabled = ready && sample.current > sample.minimum
        ceiling.text = if (level == null) "Use current level as maximum" else "Use $level as maximum"
        enable.visibility = if (check?.phase == "wheel") View.VISIBLE else View.GONE
        enable.isEnabled = ready && check != null && sample.key == check.sample.key &&
            sample.current in sample.minimum until check.sample.current
        enable.text = if (enable.isEnabled) "I heard both · enable $level–$high" else "Turn the wheel down"
        begin.visibility = ceiling.visibility
        begin.isEnabled = ceiling.isEnabled
        heardDown.visibility = if (check?.phase == "down") View.VISIBLE else View.GONE
        returnStep.visibility = if (check?.phase == "return") View.VISIBLE else View.GONE
        heardUp.visibility = if (check?.phase == "up") View.VISIBLE else View.GONE
        cancel.text = if (check == null) "Clear all volume ranges" else "Cancel and clear ranges"
        listOf(heardDown, returnStep, heardUp, cancel).forEach { it.isEnabled = !busy && registry != null }
    }
    override fun onResume() {
        super.onResume()
        HostService.instance?.observer = { runOnUiThread { refresh() } }
        refresh(); body.postDelayed(poll, 600)
    }
    override fun onPause() {
        body.removeCallbacks(poll)
        HostService.instance?.observer = null
        super.onPause()
    }
    override fun onSaveInstanceState(outState: Bundle) {
        outState.putString("outputLabel", output.text.toString())
        super.onSaveInstanceState(outState)
    }
}
