package org.dx340.remote.host

import android.content.Context
import android.content.pm.PackageManager

/** Only the screen-based adapters depend on this exact UI version. Playback
 * controls and a native media browser remain independent capabilities. */
internal enum class AssistedSource(
    val preferences: String,
    val packageId: String,
    private val title: String,
    private val version: String,
    private val code: Long
) {
    MANGO("mango-ui", MangoAccessibilityService.PACKAGE, "Mango", "4.1.37", 240L),
    APPLE("apple-ui", AppleMusicAccessibilityService.PACKAGE, "Apple Music", "6.5.3", 1599L);

    fun installationIssue(context: Context): String? = try {
        val info = context.packageManager.getPackageInfo(packageId, 0)
        checkVersion(info.versionName, info.longVersionCode)
    } catch (_: PackageManager.NameNotFoundException) {
        "MISSING_SOURCE"
    } catch (_: SecurityException) {
        "UI_VERSION_UNVERIFIED"
    }

    fun checkVersion(name: String?, build: Long): String? =
        if (name == version && build == code) null else "UI_VERSION_UNVERIFIED"

    // After an app update the user must still be able to turn the option off.
    fun canToggle(enabled: Boolean, issue: String?) = enabled || issue == null

    fun summary(enabled: Boolean, issue: String?, granted: Boolean, bound: Boolean) = when {
        !enabled -> "off"
        issue == "MISSING_SOURCE" -> "app missing"
        issue != null -> "version not verified"
        !granted -> "on · Accessibility access needed"
        !bound -> "on · access not ready"
        else -> "on"
    }

    fun explanation(issue: String?) = when (issue) {
        null -> "Keep the player awake and unlocked."
        "MISSING_SOURCE" -> "$title is unavailable on the player."
        "UI_VERSION_UNVERIFIED" -> "This $title version hasn’t been verified for assisted browsing. Use Player for available controls."
        "UI_PERMISSION_REQUIRED" -> "Check $title browsing access in Companion on the player."
        "UI_SCREEN_UNLOCK_REQUIRED" -> "Wake and unlock the player to use this option."
        "UI_MODE_DISABLED" -> "Optional $title browsing is off."
        else -> "Check $title browsing in Companion on the player."
    }
}
