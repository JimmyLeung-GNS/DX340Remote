package org.dx340.remote.host

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Settings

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
        if ((name == version && build == code) || (this == APPLE && name == "7.1.0" && build == 1635L)) null
        else "UI_VERSION_UNVERIFIED"

    // After an app update the user must still be able to turn the option off.
    fun canToggle(enabled: Boolean, issue: String?) = enabled || issue == null

    /** Android can retain the user's grant after stopping the service. The
     * grant alone never permits screen actions. Only a bound adapter can. */
    fun hasAccess(context: Context): Boolean {
        val service = when (this) {
            MANGO -> MangoAccessibilityService::class.java
            APPLE -> AppleMusicAccessibilityService::class.java
        }
        val expected = ComponentName(context, service)
        val enabled = try {
            Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
        } catch (_: SecurityException) {
            return false
        }
        return enabled.orEmpty().split(':').any { ComponentName.unflattenFromString(it) == expected }
    }

    // Explain a grant that is still on without changing the protocol error or
    // suggesting another Bluetooth pairing, source switch or permission grant.
    fun phoneHint(issue: String?, hasAccess: Boolean) =
        if (issue == "UI_PERMISSION_REQUIRED" && hasAccess)
            "$title browsing isn’t running. On the player, open Companion → Manage browsing."
        else explanation(issue)

    fun accessHelp(enabled: Boolean, issue: String?, granted: Boolean, bound: Boolean): String? = when {
        !enabled || issue != null || bound -> null
        granted -> "If $title browsing stays inactive, open Accessibility and turn DX340 $title browsing off and on again."
        else -> "To use $title browsing, open Accessibility and turn on DX340 $title browsing."
    }

    fun summary(enabled: Boolean, issue: String?, granted: Boolean, bound: Boolean) = when {
        !enabled -> "off"
        issue == "MISSING_SOURCE" -> "app missing"
        issue != null -> "version not verified"
        !granted -> "needs access"
        !bound -> "inactive"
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
