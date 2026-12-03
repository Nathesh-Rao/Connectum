package com.agile.connectum

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.concurrent.thread

// "Save to device": pictures to Pictures/Connectum, other files to
// Download/Connectum. Android 10+ writes through MediaStore and needs no
// permission; older versions ask for the storage permission for this only.
// The file is copied from its path in a stream, off the main thread.
class DeviceSave(private val activity: Activity) {
    private var waiting: MethodChannel.Result? = null

    // False when the call is not one of these.
    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "prepareSave" -> prepare(result)
            "savedNames" -> background(result) { names(call.argument<String>("folder")) }
            "saveFile" -> background(result) {
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (path == null || name == null || name.contains('/') || name.startsWith(".")) {
                    mapOf("status" to "failed")
                } else {
                    save(
                        File(path),
                        name,
                        call.argument<String>("mime") ?: "application/octet-stream",
                        call.argument<String>("folder"),
                    )
                }
            }
            "openSaved" -> result.success(open(call.argument<String>("uri"), call.argument<String>("mime")))
            else -> return false
        }
        return true
    }

    fun onPermissionResult(requestCode: Int, grants: IntArray): Boolean {
        if (requestCode != REQUEST) return false
        waiting?.success(grants.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        waiting = null
        return true
    }

    private fun prepare(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ||
            activity.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED
        ) {
            return result.success(true)
        }
        if (waiting != null) return result.success(false)
        waiting = result
        activity.requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), REQUEST)
    }

    private fun background(result: MethodChannel.Result, work: () -> Any) {
        thread {
            try {
                val value = work()
                activity.runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                // The kind only: the message can name the file.
                activity.runOnUiThread { result.error("save_failed", e.javaClass.simpleName, null) }
            }
        }
    }

    private fun isPictures(folder: String?) = folder == "pictures"

    private fun root(folder: String?) =
        if (isPictures(folder)) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS

    private fun collection(folder: String?): Uri =
        if (isPictures(folder)) {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }

    @Suppress("DEPRECATION")
    private fun legacyDirectory(folder: String?) =
        File(Environment.getExternalStoragePublicDirectory(root(folder)), SUBFOLDER)

    private fun names(folder: String?): List<String> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return legacyDirectory(folder).list()?.toList() ?: emptyList()
        }
        val found = mutableListOf<String>()
        activity.contentResolver.query(
            collection(folder),
            arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
            "${MediaStore.MediaColumns.RELATIVE_PATH} = ?",
            arrayOf("${root(folder)}/$SUBFOLDER/"),
            null,
        )?.use { rows ->
            while (rows.moveToNext()) rows.getString(0)?.let { found.add(it) }
        }
        return found
    }

    private fun save(source: File, name: String, mime: String, folder: String?): Map<String, String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveScoped(source, name, mime, folder)
        } else {
            saveLegacy(source, name, mime, folder)
        }

    private fun saveScoped(source: File, name: String, mime: String, folder: String?): Map<String, String> {
        val resolver = activity.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "${root(folder)}/$SUBFOLDER")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        // MediaStore gives a new name rather than overwrite another app's file.
        val uri = resolver.insert(collection(folder), values) ?: return mapOf("status" to "failed")
        try {
            val out = resolver.openOutputStream(uri) ?: throw IllegalStateException("no stream")
            out.use { target -> source.inputStream().use { it.copyTo(target) } }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        return mapOf("status" to "saved", "uri" to uri.toString())
    }

    private fun saveLegacy(source: File, name: String, mime: String, folder: String?): Map<String, String> {
        val directory = legacyDirectory(folder)
        if (!directory.isDirectory && !directory.mkdirs()) return mapOf("status" to "failed")
        val target = File(directory, name)
        if (target.parentFile?.canonicalPath != directory.canonicalPath || !target.createNewFile()) {
            return mapOf("status" to "failed")
        }
        try {
            FileOutputStream(target).use { out -> source.inputStream().use { it.copyTo(out) } }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        // The scan gives the content address "Open" needs.
        val lock = Object()
        var scanned: Uri? = null
        var isDone = false
        MediaScannerConnection.scanFile(activity.applicationContext, arrayOf(target.path), arrayOf(mime)) { _, uri ->
            synchronized(lock) {
                scanned = uri
                isDone = true
                lock.notifyAll()
            }
        }
        synchronized(lock) { if (!isDone) lock.wait(3000) }
        return mapOf("status" to "saved", "uri" to (scanned?.toString() ?: ""))
    }

    private fun open(uri: String?, mime: String?): Boolean {
        if (uri.isNullOrEmpty() || !uri.startsWith("content:")) return false
        return try {
            activity.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(Uri.parse(uri), mime)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private companion object {
        const val SUBFOLDER = "Connectum"
        const val REQUEST = 4207
    }
}
