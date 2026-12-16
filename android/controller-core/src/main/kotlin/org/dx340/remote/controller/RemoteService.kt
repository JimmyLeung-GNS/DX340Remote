package org.dx340.remote.controller

import android.app.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.os.Binder
import android.os.IBinder
import android.os.Handler
import android.os.Looper
import android.os.Build

/** Owns the BLE session independently of Activity recreation; keeps no playback engine. */
class RemoteService : Service() {
    lateinit var model: RemoteModel; private set
    private val main = Handler(Looper.getMainLooper())
    private var reconciliationPending = false
    private var destroyed = false
    private var foregroundMessage: String? = null
    var onRadioReady: (() -> Unit)? = null
    private var radioReady = false
    private val radioState = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (Build.VERSION.SDK_INT >= 33 && intent.action == BluetoothDevice.ACTION_ACL_DISCONNECTED) {
                // Only the matching LE link can release a delayed retry. The GATT
                // callback alone can arrive while the old ATT channel stays open.
                if (intent.getIntExtra(BluetoothDevice.EXTRA_TRANSPORT, -1) == BluetoothDevice.TRANSPORT_LE) {
                    intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                        ?.let(model::leLinkReleased)
                }
                return
            }
            if (intent.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                // Re-check the real adapter/permission state, not intent extras.
                val ready = model.bluetoothReady
                val restored = ready && !radioReady
                radioReady = ready
                model.bluetoothAvailabilityChanged()
                if (restored) onRadioReady?.invoke()
            }
        }
    }
    inner class LocalBinder : Binder() { val service get() = this@RemoteService }
    override fun onCreate() {
        super.onCreate()
        model = RemoteModel(applicationContext)
        radioReady = model.bluetoothReady
        model.connectionObserver = ::reconcileForeground
        val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
        if (Build.VERSION.SDK_INT >= 33) filter.addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        // Bluetooth system broadcasts can originate from a privileged app UID.
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(radioState, filter, Context.RECEIVER_EXPORTED)
        else registerReceiver(radioState, filter)
    }
    private fun reconcileForeground() {
        if (destroyed || reconciliationPending) return
        reconciliationPending = true
        // Connect resets an old link before starting the new attempt; transport
        // loss similarly clears a link before choosing bounded retry or failure.
        // Judge the final state after that main-thread operation, not its reset.
        main.post {
            reconciliationPending = false
            if (destroyed || foregroundMessage == null) return@post
            if (!model.needsConnectionService) {
                releaseForeground()
            } else {
                val message = RemoteNotice.message(model.connectionSetup.getString("phase"))
                if (message != foregroundMessage) {
                    val manager = getSystemService(NotificationManager::class.java)
                    if (manager.areNotificationsEnabled()) manager.notify(341, notification(message))
                    foregroundMessage = message
                }
            }
        }
    }
    override fun onBind(intent: Intent): IBinder = LocalBinder()
    /** Explicit owner disconnect also removes foreground state while UI remains bound. */
    fun stopConnection() {
        model.disconnect()
        releaseForeground()
    }
    private fun releaseForeground() {
        foregroundMessage = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!model.bluetoothReady) { model.bluetoothAvailabilityChanged(); stopSelf(startId); return START_NOT_STICKY }
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel("remote", "DX340 connection", NotificationManager.IMPORTANCE_LOW))
        val message = RemoteNotice.message(model.connectionSetup.getString("phase"))
        startForeground(341, notification(message), android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        foregroundMessage = message
        reconcileForeground()
        return START_NOT_STICKY
    }
    private fun notification(message: String): Notification {
        val launch = packageManager.getLaunchIntentForPackage(packageName) ?: Intent()
        val open = PendingIntent.getActivity(this, 0, launch, PendingIntent.FLAG_IMMUTABLE)
        return Notification.Builder(this, "remote").setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentTitle("DX340 Remote").setContentText(message).setContentIntent(open)
            .setOnlyAlertOnce(true).setShowWhen(false).setOngoing(true).build()
    }
    override fun onDestroy() {
        destroyed = true
        foregroundMessage = null
        onRadioReady = null
        main.removeCallbacksAndMessages(null)
        unregisterReceiver(radioState)
        model.connectionObserver = null
        model.close()
        super.onDestroy()
    }
}
