package com.agile.connectum

import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import com.android.installreferrer.api.InstallReferrerClient
import com.android.installreferrer.api.InstallReferrerStateListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private val deviceSave by lazy { DeviceSave(this) }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (!deviceSave.onPermissionResult(requestCode, grantResults)) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "connectum/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "model" -> result.success(Build.MODEL)
                    "osVersion" -> result.success("Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                    "saveToDownloads" -> saveToDownloads(call.argument<String>("path"), call.argument<String>("name"), result)
                    "appVersion" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val build = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else @Suppress("DEPRECATION") info.versionCode.toLong()
                        result.success("${info.versionName} ($build)")
                    }
                    "mapsKeyPresent" -> result.success(mapsKey().isNotEmpty())
                    "mapsAccess" -> mapsAccess(result)
                    "installReferrer" -> readInstallReferrer(result)
                    "openSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    }
                    else -> if (!deviceSave.handle(call, result)) result.notImplemented()
                }
            }
    }

    private fun mapsKey(): String {
        val info = packageManager.getApplicationInfo(packageName, PackageManager.GET_META_DATA)
        return info.metaData?.getString("com.google.android.geo.API_KEY")?.trim().orEmpty()
    }

    // The Maps key and what Google's key restriction checks in a web call:
    // the package and the certificate this install is signed with.
    private fun mapsAccess(result: MethodChannel.Result) {
        try {
            result.success(mapOf("key" to mapsKey(), "package" to packageName, "certSha1" to signingSha1()))
        } catch (e: Exception) {
            result.error("maps_access_failed", e.javaClass.simpleName, null)
        }
    }

    @Suppress("DEPRECATION")
    private fun signingSha1(): String {
        val signer = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                .signingInfo?.apkContentsSigners?.firstOrNull()
        } else {
            packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES).signatures?.firstOrNull()
        } ?: return ""
        return MessageDigest.getInstance("SHA-1").digest(signer.toByteArray())
            .joinToString("") { "%02X".format(it) }
    }

    // Android 10+: a new file in the public Downloads folder through
    // MediaStore (no storage permission). Older versions answer "unsupported"
    // and Dart falls back to the system file picker.
    private fun saveToDownloads(path: String?, name: String?, result: MethodChannel.Result) {
        if (path == null || name == null) return result.error("bad_args", null, null)
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return result.success("unsupported")
        try {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "text/plain")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: return result.error("insert_failed", null, null)
            resolver.openOutputStream(uri)?.use { out -> File(path).inputStream().use { it.copyTo(out) } }
                ?: return result.error("open_failed", null, null)
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
            result.success("saved")
        } catch (e: Exception) {
            result.error("save_failed", e.javaClass.simpleName, null)
        }
    }

    // One read per call: {status, referrer?}. Status is the client's answer.
    private fun readInstallReferrer(result: MethodChannel.Result) {
        var isDone = false
        fun finish(status: String, referrer: String? = null) {
            if (isDone) return
            isDone = true
            result.success(mapOf("status" to status, "referrer" to referrer))
        }
        val client = try {
            InstallReferrerClient.newBuilder(this).build()
        } catch (e: Exception) {
            finish("error")
            return
        }
        try {
            client.startConnection(object : InstallReferrerStateListener {
                override fun onInstallReferrerSetupFinished(code: Int) {
                    when (code) {
                        InstallReferrerClient.InstallReferrerResponse.OK -> try {
                            finish("ok", client.installReferrer.installReferrer)
                        } catch (e: Exception) {
                            finish("error")
                        }
                        InstallReferrerClient.InstallReferrerResponse.FEATURE_NOT_SUPPORTED -> finish("unsupported")
                        InstallReferrerClient.InstallReferrerResponse.SERVICE_UNAVAILABLE -> finish("unavailable")
                        InstallReferrerClient.InstallReferrerResponse.DEVELOPER_ERROR -> finish("developer_error")
                        else -> finish("error")
                    }
                    try { client.endConnection() } catch (e: Exception) {}
                }

                override fun onInstallReferrerServiceDisconnected() = finish("disconnected")
            })
        } catch (e: Exception) {
            finish("error")
        }
    }
}
