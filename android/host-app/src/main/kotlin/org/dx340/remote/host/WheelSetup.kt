package org.dx340.remote.host

import org.dx340.remote.sources.VolumeCheck
import org.dx340.remote.sources.VolumeProof
import org.dx340.remote.sources.VolumeSample

/** Presentation only. OutputVolume rechecks the actual sample on both taps. */
internal data class WheelSetup(
    val title: String,
    val instruction: String,
    val action: String? = null,
    val allowed: Boolean = false,
    val range: String? = null,
)

internal fun wheelSetup(
    sample: VolumeSample?,
    check: VolumeCheck?,
    proof: VolumeProof?,
    busy: Boolean,
    unavailable: String,
): WheelSetup {
    if (busy) return WheelSetup("Checking volume", "Wait for the player to report the level.")
    if (proof != null) return WheelSetup("Phone volume enabled",
        "Use Volume down or Volume up on your phone while music plays. Each tap moves one step.",
        range = "Range ${proof.low}–${proof.high}")
    if (check != null) {
        when (check.phase) {
            "down" -> return WheelSetup("Listen for the change", "Did the one-step decrease sound quieter?")
            "return" -> return WheelSetup("Check the starting level", "Return only to the level at the start of this check.")
            "up" -> return WheelSetup("Confirm the return", "Did you hear the return to the starting level?")
            "wheel" -> Unit
            else -> return WheelSetup("Check interrupted", "Cancel and start again.")
        }
        val before = check.sample
        val high = before.current
        val valid = sample != null && sample.ready && sample.key == before.key &&
            sample.minimum == before.minimum && sample.maximum == before.maximum
        val below = valid && sample.current in before.minimum until high
        val hint = when {
            sample == null || !sample.ready -> unavailable
            !valid -> "The output changed. Cancel and choose the levels again."
            !below -> "Turn the wheel down to the quietest level you want to use."
            else -> "Keep turning down if needed. Enable only after hearing both levels."
        }
        return WheelSetup("Step 2 of 2 · Minimum", hint, "Enable phone control", below,
            if (below) "Range ${sample?.current}–$high" else "Maximum $high")
    }
    val allowed = sample != null && sample.ready && sample.minimum >= 0 &&
        sample.current > sample.minimum && sample.current <= sample.maximum
    val hint = when {
        sample == null || !sample.ready -> unavailable
        !allowed -> "Choose a comfortable level above the minimum so you can turn it down next."
        else -> "Use the wheel to choose the loudest level you’re comfortable with."
    }
    return WheelSetup("Step 1 of 2 · Maximum", hint,
        if (sample == null) "Use current volume as maximum" else "Use ${sample.current} as maximum", allowed)
}

internal fun volumeName(typed: String, suggested: String): String =
    typed.trim().ifEmpty { suggested.trim().ifEmpty { "Player output" } }
