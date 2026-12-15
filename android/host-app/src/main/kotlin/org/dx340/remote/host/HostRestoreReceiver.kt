package org.dx340.remote.host

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** Never start pairing, launch a source, or infer enablement from saved approvals. */
class HostRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val control = HostControlStore(context)
        val action = when (intent.action) {
            Intent.ACTION_MY_PACKAGE_REPLACED -> "RESTORE"
            Intent.ACTION_BOOT_COMPLETED -> if (control.resumeAtBoot) "BOOT" else return
            else -> return
        }
        if (!control.enabled || !HostControlStore.permissionsGranted(context)) return
        try {
            context.startForegroundService(Intent(context, HostService::class.java).setAction(action))
        } catch (e: RuntimeException) {
            // A vendor/OS restriction leaves local Enable available; never retry or open pairing.
            Log.w("DX340Remote", "Saved control restoration unavailable; open Companion", e)
        }
    }
}
