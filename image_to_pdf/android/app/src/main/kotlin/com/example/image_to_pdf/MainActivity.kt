package com.example.image_to_pdf

import android.Manifest
import android.annotation.TargetApi
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Hosts the Flutter app and copies finished PDFs into the phone's public
 * Downloads folder, where file managers and other apps can find them.
 *
 * Android 10 and newer: written through MediaStore, no permission needed.
 * Android 9 and older: written straight to the folder, which needs the
 * storage permission; it is asked for the first time a PDF is saved.
 */
class MainActivity : FlutterActivity() {
    private class SaveRequest(val source: File, val name: String)

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** A save waiting for the user to answer the permission prompt. */
    private var waiting: Pair<SaveRequest, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveToDownloads") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (path == null || name == null) {
                    result.error("bad_args", "path and name are required.", null)
                    return@setMethodCallHandler
                }
                val request = SaveRequest(File(path), name)
                if (!needsPermission()) {
                    save(request, result)
                } else if (waiting != null) {
                    result.error("busy", "Already waiting for permission.", null)
                } else {
                    waiting = request to result
                    requestPermissions(
                        arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        PERMISSION_REQUEST,
                    )
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        val (request, result) = waiting ?: return
        waiting = null
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            save(request, result)
        } else {
            result.error("permission_denied", "Storage permission was denied.", null)
        }
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private fun needsPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED

    /** Copies off the main thread; answers Flutter on the main thread. */
    private fun save(request: SaveRequest, result: MethodChannel.Result) {
        io.execute {
            try {
                if (!request.source.isFile) throw IOException("The PDF file is missing.")
                val savedName = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveWithMediaStore(request)
                } else {
                    saveToFolder(request)
                }
                main.post { result.success(savedName) }
            } catch (e: Exception) {
                main.post {
                    result.error("save_failed", e.message ?: "Could not save the file.", null)
                }
            }
        }
    }

    /** Returns the name the file got: Android adds " (1)" if it is taken. */
    @TargetApi(Build.VERSION_CODES.Q)
    private fun saveWithMediaStore(request: SaveRequest): String {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, request.name)
            put(MediaStore.MediaColumns.MIME_TYPE, PDF)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            // Hidden from other apps until the copy is complete.
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val uri = resolver.insert(collection, values)
            ?: throw IOException("Could not create the file in Downloads.")
        try {
            val out = resolver.openOutputStream(uri)
                ?: throw IOException("Could not write to Downloads.")
            out.use { stream -> request.source.inputStream().use { it.copyTo(stream) } }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
        resolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor -> if (cursor.moveToFirst()) return cursor.getString(0) }
        return request.name
    }

    @Suppress("DEPRECATION")
    private fun saveToFolder(request: SaveRequest): String {
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!dir.isDirectory && !dir.mkdirs()) throw IOException("Could not open Downloads.")
        val base = request.name.removeSuffix(".pdf")
        var target = File(dir, request.name)
        var i = 1
        while (target.exists()) {
            target = File(dir, "$base ($i).pdf")
            i++
        }
        request.source.copyTo(target)
        // Lets file managers and the Downloads app see it straight away.
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), arrayOf(PDF), null)
        return target.name
    }

    companion object {
        private const val CHANNEL = "image_to_pdf/downloads"
        private const val PERMISSION_REQUEST = 4711
        private const val PDF = "application/pdf"
    }
}
