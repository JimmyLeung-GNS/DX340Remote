package org.dx340.remote.dx340_phone

import android.Manifest
import android.content.*
import android.content.pm.PackageManager
import android.os.IBinder
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.dx340.remote.controller.RemoteModel
import org.dx340.remote.controller.RemoteService
import org.json.JSONArray
import org.json.JSONObject

/** UI bridge only: the bound native service owns the connection, epochs and retries. */
class MainActivity : FlutterActivity(), EventChannel.StreamHandler {
    private var model: RemoteModel? = null
    private var connectionService: RemoteService? = null
    private var sink: EventChannel.EventSink? = null
    private var bound = false
    private var visible = false
    private val resumeSaved = {
        if (visible && permissionReply == null) model?.resumeSavedPlayer {
            startForegroundService(Intent(this, RemoteService::class.java))
        }
        Unit
    }
    private var exportingDiagnostics = false
    private var permissionReply: MethodChannel.Result? = null
    private val operations = setOf("GET_STATE", "GET_QUEUE", "SET_PLAYING", "NEXT", "PREVIOUS", "PLAY_ADJACENT", "SEEK", "SELECT_SOURCE", "PLAY_ITEM", "PLAY_QUEUE_ITEM", "ADJUST_VOLUME")
    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName, binder: IBinder) {
            connectionService = (binder as RemoteService.LocalBinder).service
            model = connectionService?.model
            model?.observer = ::emit
            connectionService?.onRadioReady = resumeSaved
            model?.remoteVisibilityChanged(visible)
            resumeSaved()
            emit()
        }
        override fun onServiceDisconnected(name: ComponentName) {
            model?.cancelLyrics()
            model?.observer = null; model = null; connectionService = null
            sink?.error("SERVICE_LOST", "Connection service stopped. Reopen the remote.", null)
        }
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        EventChannel(engine.dartExecutor.binaryMessenger, "org.dx340.remote/events").setStreamHandler(this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "org.dx340.remote/commands").setMethodCallHandler { call, result ->
            try {
                if (call.method == "permissions") {
                    if (permissionReply != null) { result.error("BUSY", "Permission request already open.", null); return@setMethodCallHandler }
                    if (hasBluetoothAccess()) { result.success(true); return@setMethodCallHandler }
                    permissionReply = result
                    val permissions = mutableListOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
                    if (android.os.Build.VERSION.SDK_INT >= 33) permissions += Manifest.permission.POST_NOTIFICATIONS
                    requestPermissions(permissions.toTypedArray(), 340)
                    return@setMethodCallHandler
                }
                if (call.method == "snapshot") { result.success(snapshot()); return@setMethodCallHandler }
                if (call.method == "captureTab") { result.success(if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) intent.getStringExtra("captureTab") else null); return@setMethodCallHandler }
                if (call.method == "coverCacheDirectory") {
                    result.success(java.io.File(cacheDir, "DX340Covers").absolutePath)
                    return@setMethodCallHandler
                }
                val remote = model ?: error("Bluetooth service is starting. Try again in a moment.")
                when (call.method) {
                    "diagnostics" -> { result.success(remote.diagnostics()); return@setMethodCallHandler }
                    "exportDiagnostics" -> {
                        if (exportingDiagnostics) { result.error("BUSY", "A connection report is already being prepared.", null); return@setMethodCallHandler }
                        val report = remote.diagnostics()
                        val ownApk = applicationInfo.sourceDir
                        exportingDiagnostics = true
                        // Snapshot on main; file I/O never delays BLE callbacks or source controls.
                        Thread {
                            try {
                                val location = ConnectionReportExport.save(contentResolver, report, ownApk)
                                runOnUiThread { exportingDiagnostics = false; result.success("Saved to $location") }
                            } catch (_: Exception) {
                                runOnUiThread { exportingDiagnostics = false; result.error("REPORT_SAVE", "Could not save the connection report. Check storage space and try again.", null) }
                            }
                        }.start()
                        return@setMethodCallHandler
                    }
                    "scan" -> { requireBluetoothPermission(); remote.scan() }
                    "connectPlayer" -> {
                        requireBluetoothPermission()
                        if (remote.bluetoothReady) startForegroundService(Intent(this, RemoteService::class.java))
                        remote.connectPlayer()
                    }
                    "searchPlayers" -> { requireBluetoothPermission(); remote.searchPlayers() }
                    "enableBluetooth" -> {
                        requireBluetoothPermission()
                        if (!remote.bluetoothReady) {
                            try {
                                startActivity(Intent(android.bluetooth.BluetoothAdapter.ACTION_REQUEST_ENABLE))
                            } catch (_: SecurityException) {
                                remote.refreshOnForeground()
                                error("Allow Nearby Devices access in Setup.")
                            } catch (_: ActivityNotFoundException) {
                                startActivity(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS))
                            }
                        }
                    }
                    "bluetoothSettings" -> startActivity(Intent(android.provider.Settings.ACTION_BLUETOOTH_SETTINGS))
                    "appSettings" -> startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName")))
                    "connect" -> {
                        requireBluetoothPermission()
                        require(remote.bluetoothReady) { "Turn on Bluetooth before connecting." }
                        val device = remote.found.firstOrNull { it.address == call.argument<String>("id") } ?: error("Search for your player again before connecting.")
                        startForegroundService(Intent(this, RemoteService::class.java))
                        remote.connect(device)
                    }
                    "disconnect" -> checkNotNull(connectionService) { "Connection service is not available." }.stopConnection()
                    "authorize" -> { requireBluetoothPermission(); remote.authorize() }
                    "requestControl" -> { requireBluetoothPermission(); remote.requestControl() }
                    "lyrics" -> {
                        if (!visible) { result.success(null); return@setMethodCallHandler }
                        remote.readLyrics(call.argument<String>("key").orEmpty()) { result.success(it.toString()) }
                        return@setMethodCallHandler
                    }
                    "cancelLyrics" -> remote.cancelLyrics()
                    "resume" -> remote.refreshOnForeground()
                    "browse" -> remote.browse(call.argument<String>("parent"), (call.argument<Number>("page")?.toInt() ?: 0).also { require(it in 0..100000) },
                        call.argument<String>("section"), call.argument<List<String>>("knownCovers"), call.argument<String>("songQuery"))
                    "send" -> {
                        val type = call.argument<String>("type") ?: error("Missing command.")
                        require(type in operations) { "Unsupported bridge command." }
                        val args = call.argument<Map<String, Any?>>("args") ?: emptyMap()
                        remote.send(type, JSONObject(args))
                    }
                    else -> { result.notImplemented(); return@setMethodCallHandler }
                }
                emit(); result.success(null)
            } catch (error: Exception) { result.error("NATIVE_ACTION", error.message ?: "Bluetooth action failed.", null) }
        }
        bound = bindService(Intent(this, RemoteService::class.java), serviceConnection, BIND_AUTO_CREATE)
    }
    private fun hasBluetoothAccess() = checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED &&
        checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
    private fun requireBluetoothPermission() {
        require(hasBluetoothAccess()) { "Allow Nearby Devices access in Setup." }
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 340) {
            permissionReply?.success(hasBluetoothAccess())
            permissionReply = null
        }
    }
    private fun snapshot(): String {
        val remote = model
        val devices = JSONArray()
        remote?.found?.forEach { device ->
            val name = if (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED) {
                try { device.name?.takeIf { it.isNotBlank() } ?: "Player" } catch (_: SecurityException) { "Player" }
            } else "Player"
            devices.put(JSONObject().put("id", device.address).put("name", name))
        }
        return JSONObject().put("bridgeVersion", 1).put("status", remote?.status ?: "Preparing Bluetooth remote…")
            .put("authorized", remote?.authorized ?: false).put("mutationPending", remote?.mutationPending ?: false)
            .put("controlRequestAvailable", remote?.canRequestControl ?: false)
            .put("connectionSetup", remote?.connectionSetup ?: JSONObject().put("phase", "preparing"))
            .put("mangoStopped", remote?.mangoStopped ?: false)
            .put("state", remote?.state ?: JSONObject()).put("sources", remote?.sources ?: JSONArray())
            .put("stateSampleId", remote?.stateSampleId ?: "").put("stateAgeMs", remote?.stateAgeMs ?: JSONObject.NULL)
            .put("library", remote?.library ?: JSONObject()).put("queue", remote?.queue ?: JSONArray())
            .put("queueRevision", remote?.queueRevision ?: "").put("queuePage", remote?.queuePage ?: JSONObject())
            .put("queueLoading", remote?.queueLoading ?: false).put("devices", devices)
            .put("artworkBase64", remote?.artworkBytes?.let { Base64.encodeToString(it, Base64.NO_WRAP) } ?: JSONObject.NULL).toString()
    }
    private fun emit() { sink?.success(snapshot()) }
    override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events; emit() }
    override fun onCancel(arguments: Any?) { sink = null }
    override fun onResume() {
        super.onResume()
        visible = true
        model?.remoteVisibilityChanged(true)
        resumeSaved()
    }
    override fun onPause() {
        visible = false
        if (connectionService?.onRadioReady === resumeSaved) {
            model?.cancelLyrics()
            model?.remoteVisibilityChanged(false)
        }
        super.onPause()
    }
    override fun onDestroy() {
        permissionReply?.error("ACTIVITY_CLOSED", "Permission request interrupted.", null); permissionReply = null
        if (connectionService?.onRadioReady === resumeSaved) {
            connectionService?.onRadioReady = null
            model?.observer = null
        }
        sink = null
        if (bound) unbindService(serviceConnection)
        super.onDestroy()
    }
}
