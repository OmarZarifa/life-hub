package com.omarzarifa.life_hub

import android.app.Activity
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Picks PDFs and images via Android's document picker and copies them into
 * the user-visible Documents/LifeHub folder (via MediaStore on Android 10+).
 */
class Attachments(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val REQUEST_PICK = 2001
        const val REQUEST_CAPTURE = 2002
        private const val FOLDER = "LifeHub"
    }

    private val channel = MethodChannel(messenger, "lifehub/attachments")
    private var pendingPick: MethodChannel.Result? = null
    private var pendingPhoto: File? = null
    private var pendingPrivate = false

    init {
        File(activity.cacheDir, "trash").deleteRecursively()
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> startPick(result, call.argument<Boolean>("private") ?: false)
                "capture" -> startCapture(result, call.argument<Boolean>("private") ?: false)
                "open" -> {
                    val path = call.argument<String>("path")
                    val mime = call.argument<String>("mime") ?: "*/*"
                    result.success(open(path, mime))
                }
                "delete" -> {
                    val path = call.argument<String>("path")
                    result.success(delete(path))
                }
                "trash" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name")
                    val mime = call.argument<String>("mime")
                    result.success(trash(path, name, mime))
                }
                "restore" -> {
                    val trashPath = call.argument<String>("trashPath")
                    val name = call.argument<String>("name")
                    val mime = call.argument<String>("mime")
                    val isPrivate = call.argument<Boolean>("private") ?: false
                    result.success(restore(trashPath, name, mime, isPrivate))
                }
                "purgeTrash" -> {
                    val paths = call.argument<List<String>>("paths")
                    result.success(purgeTrash(paths))
                }
                "folder" -> result.success("${Environment.DIRECTORY_DOCUMENTS}/$FOLDER")
                else -> result.notImplemented()
            }
        }
    }

    private fun startPick(result: MethodChannel.Result, isPrivate: Boolean) {
        pendingPick?.success(null)
        pendingPick = result
        pendingPrivate = isPrivate
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/*"))
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: Exception) {
            pendingPick = null
            result.error("pick_failed", e.message, null)
        }
    }

    /** Opens the camera app; the photo lands in cache, then gets copied to storage. */
    private fun startCapture(result: MethodChannel.Result, isPrivate: Boolean) {
        pendingPick?.success(null)
        pendingPick = result
        pendingPrivate = isPrivate
        try {
            val dir = File(activity.cacheDir, "camera").apply { mkdirs() }
            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
            val photo = File(dir, "LifeHub_photo_$stamp.jpg")
            pendingPhoto = photo
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", photo)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("", uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CAPTURE)
        } catch (e: Exception) {
            pendingPick = null
            pendingPhoto = null
            result.error("camera_failed", e.message, null)
        }
    }

    private fun finishCapture(resultCode: Int) {
        val result = pendingPick ?: return
        val isPrivate = pendingPrivate
        pendingPick = null
        pendingPrivate = false
        val photo = pendingPhoto
        pendingPhoto = null
        if (resultCode != Activity.RESULT_OK || photo == null || !photo.exists() || photo.length() == 0L) {
            photo?.delete()
            result.success(null)
            return
        }
        try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", photo)
            val saved = if (isPrivate) {
                copyToPrivate(uri, photo.name, "image/jpeg")
            } else {
                copyToDocuments(uri, photo.name, "image/jpeg")
            }
            result.success(saved)
        } catch (e: Exception) {
            result.error("save_failed", e.message, null)
        } finally {
            photo.delete()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQUEST_CAPTURE) {
            finishCapture(resultCode)
            return true
        }
        if (requestCode != REQUEST_PICK) return false
        val result = pendingPick ?: return true
        val isPrivate = pendingPrivate
        pendingPick = null
        pendingPrivate = false
        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null)
            return true
        }
        val source = data.data!!
        try {
            val saved = if (isPrivate) copyToPrivate(source) else copyToDocuments(source)
            result.success(saved)
        } catch (e: Exception) {
            result.error("save_failed", e.message, null)
        }
        return true
    }

    private fun copyToDocuments(
        source: Uri,
        knownName: String? = null,
        knownMime: String? = null,
    ): Map<String, Any> {
        val resolver = activity.contentResolver
        var rawName: String? = knownName
        if (rawName == null) resolver.query(source, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) rawName = c.getString(idx)
            }
        }
        val mime = knownMime ?: resolver.getType(source) ?: guessMime(rawName)
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
            ?: if (mime == "application/pdf") "pdf" else "bin"
        val cleanName = sanitizeName(rawName, ext)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, cleanName)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOCUMENTS}/$FOLDER")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val target = resolver.insert(collection, values)
                ?: throw IllegalStateException("Could not create file in Documents/$FOLDER")
            var bytes = 0L
            try {
                openSource(source).use { input ->
                    resolver.openOutputStream(target)?.use { output ->
                        bytes = input.copyTo(output)
                    } ?: throw IllegalStateException("Could not open destination stream")
                }
                val ready = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                resolver.update(target, ready, null, null)
            } catch (e: Exception) {
                resolver.delete(target, null, null)
                throw e
            }
            return mapOf(
                "name" to cleanName,
                "mime" to mime,
                "path" to target.toString(),
                "size" to bytes,
            )
        }

        // Android 8-9 fallback
        val dir = try {
            @Suppress("DEPRECATION")
            File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS), FOLDER)
                .apply { mkdirs() }
        } catch (_: Exception) {
            File(activity.getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS), FOLDER)
                .apply { mkdirs() }
        }
        val file = uniqueFile(dir, cleanName)
        var bytes = 0L
        openSource(source).use { input ->
            file.outputStream().use { output ->
                bytes = input.copyTo(output)
            }
        }
        return mapOf(
            "name" to file.name,
            "mime" to mime,
            "path" to Uri.fromFile(file).toString(),
            "size" to bytes,
        )
    }

    private fun copyToPrivate(
        source: Uri,
        knownName: String? = null,
        knownMime: String? = null,
    ): Map<String, Any> {
        val resolver = activity.contentResolver
        var rawName: String? = knownName
        if (rawName == null) resolver.query(source, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) rawName = c.getString(idx)
            }
        }
        val mime = knownMime ?: resolver.getType(source) ?: guessMime(rawName)
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
            ?: if (mime == "application/pdf") "pdf" else "bin"
        val cleanName = sanitizeName(rawName, ext)
        val dir = File(activity.filesDir, "vault_files").apply { mkdirs() }
        val file = uniqueFile(dir, cleanName)
        var bytes = 0L
        openSource(source).use { input ->
            file.outputStream().use { output ->
                bytes = input.copyTo(output)
            }
        }
        return mapOf(
            "name" to file.name,
            "mime" to mime,
            "path" to Uri.fromFile(file).toString(),
            "size" to bytes,
        )
    }

    private fun openSource(source: Uri) =
        if (source.scheme == "file" && source.path != null) {
            File(source.path!!).inputStream()
        } else {
            activity.contentResolver.openInputStream(source)
                ?: throw IllegalStateException("Could not open source file")
        }

    private fun open(path: String?, mime: String): Boolean {
        if (path.isNullOrBlank()) return false
        return try {
            val rawUri = Uri.parse(path)
            val viewUri = if (rawUri.scheme == "file" && rawUri.path != null) {
                FileProvider.getUriForFile(activity, "${activity.packageName}.files", File(rawUri.path!!))
            } else {
                rawUri
            }
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(viewUri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun delete(path: String?): Boolean {
        if (path.isNullOrBlank()) return false
        return try {
            val uri = Uri.parse(path)
            if (uri.scheme == "content") {
                activity.contentResolver.delete(uri, null, null) > 0
            } else {
                File(uri.path ?: path).delete()
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun trash(path: String?, name: String?, mime: String?): String? {
        if (path.isNullOrBlank()) return null
        return try {
            val uri = Uri.parse(path)
            val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
                ?: if (mime == "application/pdf") "pdf" else "bin"
            val dir = File(activity.cacheDir, "trash").apply { mkdirs() }
            val backup = File(dir, "${System.currentTimeMillis()}_${sanitizeName(name, ext)}")
            openSource(uri).use { input ->
                backup.outputStream().use { output -> input.copyTo(output) }
            }
            delete(path)
            backup.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun restore(
        trashPath: String?,
        name: String?,
        mime: String?,
        isPrivate: Boolean = false,
    ): Map<String, Any>? {
        if (trashPath.isNullOrBlank()) return null
        val backup = File(trashPath)
        if (!backup.exists()) return null
        return try {
            if (isPrivate) {
                copyToPrivate(Uri.fromFile(backup), knownName = name, knownMime = mime)
            } else {
                copyToDocuments(Uri.fromFile(backup), knownName = name, knownMime = mime)
            }
        } catch (_: Exception) {
            null
        } finally {
            backup.delete()
        }
    }

    private fun purgeTrash(paths: List<String>?): Boolean {
        if (paths == null) {
            return File(activity.cacheDir, "trash").deleteRecursively()
        }
        var ok = true
        for (p in paths) {
            if (!File(p).delete()) ok = false
        }
        return ok
    }

    private fun sanitizeName(raw: String?, ext: String): String {
        val base = (raw ?: "").replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]+"), "_").trim()
        if (base.isNotEmpty()) return base
        return "lifehub_${System.currentTimeMillis()}.$ext"
    }

    private fun guessMime(name: String?): String {
        val ext = name?.substringAfterLast('.', "")?.lowercase().orEmpty()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: if (ext == "pdf") "application/pdf" else "application/octet-stream"
    }

    private fun uniqueFile(dir: File, name: String): File {
        var candidate = File(dir, name)
        if (!candidate.exists()) return candidate
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var i = 1
        while (candidate.exists()) {
            candidate = File(dir, "${stem}_$i$ext")
            i++
        }
        return candidate
    }

    fun close() {
        pendingPick?.success(null)
        pendingPick = null
        pendingPhoto?.delete()
        pendingPhoto = null
        channel.setMethodCallHandler(null)
    }
}
