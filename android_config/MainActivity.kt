package com.wapp.orderdesk

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "com.wapp.orderdesk/app_updater"
        private const val THERMAL_CHANNEL = "com.wapp.orderdesk/thermal_printer"
        private const val BT_SPP_UUID = "00001101-0000-1000-8000-00805F9B34FB"
        private const val REQ_BT_CONNECT = 4102
    }

    private val btExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun hasBluetoothConnectPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun requestBluetoothConnectPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !hasBluetoothConnectPermission()) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(
                    Manifest.permission.BLUETOOTH_CONNECT,
                    Manifest.permission.BLUETOOTH_SCAN
                ),
                REQ_BT_CONNECT
            )
        }
    }

    private fun bluetoothAdapter(): BluetoothAdapter? {
        val mgr = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return mgr?.adapter
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersionInfo" -> {
                        try {
                            val pInfo = packageManager.getPackageInfo(packageName, 0)
                            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pInfo.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                pInfo.versionCode.toLong()
                            }
                            result.success(
                                mapOf(
                                    "version" to (pInfo.versionName ?: ""),
                                    "buildNumber" to versionCode.toInt()
                                )
                            )
                        } catch (e: Exception) {
                            result.error("VERSION_ERROR", e.message, null)
                        }
                    }

                    "getUpdateCacheDir" -> {
                        try {
                            val dir = File(cacheDir, "updates")
                            if (!dir.exists()) {
                                dir.mkdirs()
                            }
                            result.success(dir.absolutePath)
                        } catch (e: Exception) {
                            result.error("CACHE_DIR_ERROR", e.message, null)
                        }
                    }

                    "canRequestPackageInstalls" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }

                    "openInstallPermissionSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                )
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("PERMISSION_SETTINGS_ERROR", e.message, null)
                        }
                    }

                    "getApkVersionInfo" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(path)
                            if (!file.exists() || file.length() <= 100000L) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            @Suppress("DEPRECATION")
                            val archiveInfo = packageManager.getPackageArchiveInfo(path, 0)
                            if (archiveInfo == null) {
                                result.success(null)
                                return@setMethodCallHandler
                            }
                            val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                archiveInfo.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                archiveInfo.versionCode.toLong()
                            }
                            result.success(
                                mapOf(
                                    "packageName" to (archiveInfo.packageName ?: ""),
                                    "version" to (archiveInfo.versionName ?: ""),
                                    "buildNumber" to versionCode.toInt()
                                )
                            )
                        } catch (_: Exception) {
                            result.success(null)
                        }
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "APK path is empty", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val apkFile = File(path)
                            if (!apkFile.exists() || apkFile.length() <= 100000L) {
                                result.error("FILE_NOT_FOUND", "APK file not found", null)
                                return@setMethodCallHandler
                            }
                            val authority = "$packageName.orderdesk.fileprovider"
                            val apkUri = FileProvider.getUriForFile(this, authority, apkFile)
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, THERMAL_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getBondedPrinters" -> {
                        if (!hasBluetoothConnectPermission()) {
                            requestBluetoothConnectPermissionIfNeeded()
                            result.success(emptyList<Map<String, String>>())
                            return@setMethodCallHandler
                        }
                        try {
                            val adapter = bluetoothAdapter()
                            if (adapter == null || !adapter.isEnabled) {
                                result.success(emptyList<Map<String, String>>())
                                return@setMethodCallHandler
                            }
                            @Suppress("MissingPermission")
                            val bonded = adapter.bondedDevices ?: emptySet()
                            val list = bonded.map { dev ->
                                @Suppress("MissingPermission")
                                val name = dev.name ?: dev.address ?: "BT Printer"
                                mapOf(
                                    "name" to name,
                                    "address" to (dev.address ?: "")
                                )
                            }.filter { (it["address"] ?: "").isNotEmpty() }
                            result.success(list)
                        } catch (e: Exception) {
                            result.error("BT_SCAN_ERROR", e.message, null)
                        }
                    }

                    "printRawBytes" -> {
                        val address = call.argument<String>("address")?.trim() ?: ""
                        val payload = call.argument<ByteArray>("bytes")
                        if (address.isEmpty() || payload == null || payload.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        if (!hasBluetoothConnectPermission()) {
                            requestBluetoothConnectPermissionIfNeeded()
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        btExecutor.execute {
                            var ok = false
                            try {
                                val adapter = bluetoothAdapter()
                                if (adapter != null && adapter.isEnabled) {
                                    @Suppress("MissingPermission")
                                    val device = adapter.getRemoteDevice(address)
                                    @Suppress("MissingPermission")
                                    val socket = device.createRfcommSocketToServiceRecord(
                                        UUID.fromString(BT_SPP_UUID)
                                    )
                                    socket.use { s ->
                                        s.connect()
                                        val out = s.outputStream
                                        out.write(payload)
                                        out.flush()
                                        Thread.sleep(220)
                                        ok = true
                                    }
                                }
                            } catch (_: Exception) {
                                ok = false
                            }
                            mainHandler.post { result.success(ok) }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
