package org.dx340.remote.host

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.pm.PackageManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.dx340.remote.protocol.PeerAdmission

internal data class ApprovedControllerState(val address: String, val label: String, val connection: String)
internal data class PendingControllerState(val address: String, val label: String, val bonded: Boolean)
internal data class ControllerAccessState(val approved: List<ApprovedControllerState>, val pending: PendingControllerState?, val windowOpen: Boolean, val hostEpoch: String?)

/** Local owner controls only; never exposed as a command on the BLE protocol. */
@SuppressLint("MissingPermission")
class ControllerManagementPanel(context: Context, private val changed: () -> Unit,
    private val store: ControllerApprovalStore = ControllerApprovalStore(context),
    private val runningService: () -> HostService? = { HostService.instance }) : LinearLayout(context) {
    private var rendered = ""
    private var showApproved = false
    internal val reviewingAccess get() = showApproved || previous?.pending != null
    private var previous: ControllerAccessState? = null
    private var requestNotice: String? = null
    init { orientation = VERTICAL }
    private fun caption(text: String, heading: Boolean = false) {
        addView(TextView(context).apply { this.text = text; textSize = if (heading) 22f else 16f; useCompanionPrimaryText(); if (heading) setAccessibilityHeading(true) })
    }
    private fun action(text: String, enabled: Boolean = true, run: () -> Unit) {
        addView(Button(context).apply { this.text = text; isAllCaps = false; isEnabled = enabled; minHeight = (48 * resources.displayMetrics.density).toInt(); setOnClickListener { run(); changed() } })
    }
    private fun label(address: String, device: BluetoothDevice?): String {
        val name = runCatching { device?.name }.getOrNull()?.replace(Regex("[\\p{Cntrl}\u202A-\u202E\u2066-\u2069]"), "")?.trim()?.take(60)?.takeIf { it.isNotEmpty() } ?: "Controller"
        return "$name · ${address.takeLast(8)}"
    }
    fun render(service: HostService?) {
        val ids = store.identities().sorted()
        val canReadBluetooth = context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
        val bonded = if (canReadBluetooth) runCatching {
            context.getSystemService(BluetoothManager::class.java).adapter?.takeIf { it.isEnabled }?.bondedDevices?.associateBy { it.address }
        }.getOrNull() else null
        val pending = service?.pending?.takeIf { canReadBluetooth }
        val pendingBonded = canReadBluetooth && runCatching { pending?.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(false)
        val labels = ids.associateWith { label(it, bonded?.get(it)) }
        val current = service?.activeControllers.orEmpty().map { it.controller }.toSet()
        val approved = ids.map { address ->
            val display = labels.getValue(address).let { if (labels.values.count { value -> value == it } > 1) "$it · $address" else it }
            val connection = when { address in current -> "Connected"; bonded == null -> "Bluetooth status unavailable"; address in bonded -> "Paired"; else -> "Pair again to reconnect" }
            ApprovedControllerState(address, display, connection)
        }
        renderSnapshot(ControllerAccessState(approved,
            pending?.let { PendingControllerState(it.address, label(it.address, if (canReadBluetooth) it else null), pendingBonded) },
            service != null && service.pairingRemainingMs > 0, service?.epoch))
    }
    /** Also used by the isolated debug fixture, whose service provider cannot approve live devices. */
    internal fun renderSnapshot(state: ControllerAccessState) {
        val oldPending = previous?.pending
        if (oldPending != null && state.pending == null) requestNotice =
            if (state.approved.any { it.address == oldPending.address }) "Approved. Waiting for the phone to finish connecting."
            else "Request ended. Tap Connect again on the phone."
        if (state.pending != null || state.approved.any { it.connection == "Connected" }) requestNotice = null
        previous = state
        val key = "$state:$showApproved:$requestNotice"
        if (key == rendered) return
        rendered = key; removeAllViews()
        caption(if (state.pending != null) "Phone request" else "Controller access", true)
        val pending = state.pending
        if (pending == null) {
            requestNotice?.let { caption(it) }
            if (state.approved.any { it.connection == "Connected" }) {
                caption("Approved phones and watches can control together. To pair a new remote, disconnect all active remotes first.")
            }
        }
        else {
            caption("Requesting access: ${pending.label}")
            if (!pending.bonded) caption("Complete Bluetooth pairing on both devices first.")
            else if (!state.windowOpen) caption("Reopen phone setup above before approving.")
            else if (state.approved.size >= PeerAdmission.MAX_CONTROLLERS && state.approved.none { it.address == pending.address }) caption("Revoke an unused controller before adding another.")
            else caption("Check that this is your phone, then approve it here.")
            action("Approve ${pending.label}", pending.bonded && state.windowOpen && (state.approved.size < PeerAdmission.MAX_CONTROLLERS || state.approved.any { it.address == pending.address })) {
                runningService()?.takeIf { it.epoch == state.hostEpoch }?.approve(pending.address)
            }
        }
        if (state.approved.isEmpty()) caption("No approved controllers yet.")
        else action("${if (showApproved) "Hide" else "Show"} approved controllers (${state.approved.size})") { showApproved = !showApproved }
        if (showApproved) {
            caption("Revoking access disconnects that controller; music keeps playing.")
            state.approved.forEach { controller ->
                caption("${controller.label}\n${controller.connection}")
                action("Revoke access for ${controller.label}") {
                    android.app.AlertDialog.Builder(context)
                        .setTitle("Remove this controller?")
                        .setMessage("${controller.label} will need approval again. Music keeps playing.")
                        .setNegativeButton(android.R.string.cancel, null)
                        .setPositiveButton("Remove access") { _, _ ->
                            val running = runningService()
                            if (running != null) running.revokeController(controller.address) else store.revoke(controller.address)
                            changed()
                        }.show()
                }
            }
        }
    }
}
