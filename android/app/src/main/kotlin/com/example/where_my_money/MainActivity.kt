package com.example.where_my_money

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val channelName = "where_my_money/platform_files"
        private const val requestPick = 4201
        private const val requestSave = 4202
        private const val requestPickImages = 4203
        private const val requestCaptureImage = 4204
    }

    private data class PendingRequest(
        val requestCode: Int,
        val result: MethodChannel.Result,
        val sourcePath: String? = null,
        val targetPath: String? = null,
        val maxBytes: Long? = null,
        val tempDirectoryPath: String? = null,
        val maxCount: Int? = null,
    )

    private class FileTooLargeException(message: String) : Exception(message)
    private class TooManyImagesException(message: String) : Exception(message)

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingRequest: PendingRequest? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveFile" -> startSave(
                        call.argument<String>("sourcePath"),
                        call.argument<String>("suggestedName"),
                        call.argument<String>("mimeType"),
                        result,
                    )
                    "pickFile" -> startPick(
                        call.argument<String>("targetPath"),
                        call.argument<String>("mimeType"),
                        call.argument<Number>("maxBytes")?.toLong(),
                        result,
                    )
                    "pickImages" -> startPickImages(
                        call.argument<String>("tempDirPath"),
                        call.argument<Number>("maxBytes")?.toLong(),
                        call.argument<Number>("maxCount")?.toInt(),
                        result,
                    )
                    "captureImage" -> startCaptureImage(
                        call.argument<String>("targetPath"),
                        call.argument<Number>("maxBytes")?.toLong(),
                        result,
                    )
                    "shareFile" -> shareFile(
                        call.argument<String>("sourcePath"),
                        call.argument<String>("suggestedName"),
                        call.argument<String>("mimeType"),
                        call.argument<String>("subject"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun startSave(
        sourcePath: String?,
        suggestedName: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (pendingRequest != null) {
            result.error("unavailable", "Another system file operation is active.", null)
            return
        }
        val source = sourcePath?.let(::File)
        if (source == null || !source.isFile || suggestedName.isNullOrBlank()) {
            result.error("storage_io", "The private file to save is missing.", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType ?: "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, suggestedName)
        }
        try {
            pendingRequest = PendingRequest(
                requestCode = requestSave,
                result = result,
                sourcePath = source.path,
            )
            startActivityForResult(intent, requestSave)
        } catch (error: ActivityNotFoundException) {
            pendingRequest = null
            result.error("unavailable", "No document provider is available.", null)
        } catch (error: SecurityException) {
            pendingRequest = null
            result.error("permission_denied", error.message, null)
        }
    }

    private fun startPick(
        targetPath: String?,
        mimeType: String?,
        maxBytes: Long?,
        result: MethodChannel.Result,
    ) {
        if (pendingRequest != null) {
            result.error("unavailable", "Another system file operation is active.", null)
            return
        }
        if (targetPath.isNullOrBlank()) {
            result.error("storage_io", "A private target path is required.", null)
            return
        }
        if (maxBytes != null && maxBytes <= 0) {
            result.error("storage_io", "The maximum file size must be positive.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeType ?: "*/*"
        }
        try {
            pendingRequest = PendingRequest(
                requestCode = requestPick,
                result = result,
                targetPath = targetPath,
                maxBytes = maxBytes,
            )
            startActivityForResult(intent, requestPick)
        } catch (error: ActivityNotFoundException) {
            pendingRequest = null
            result.error("unavailable", "No document provider is available.", null)
        } catch (error: SecurityException) {
            pendingRequest = null
            result.error("permission_denied", error.message, null)
        }
    }

    private fun startPickImages(
        tempDirPath: String?,
        maxBytes: Long?,
        maxCount: Int?,
        result: MethodChannel.Result,
    ) {
        if (pendingRequest != null) {
            result.error("unavailable", "Another system file operation is active.", null)
            return
        }
        if (tempDirPath.isNullOrBlank()) {
            result.error("storage_io", "A private temporary directory is required.", null)
            return
        }
        if (maxBytes != null && maxBytes <= 0) {
            result.error("storage_io", "The maximum image size must be positive.", null)
            return
        }
        if (maxCount == null || maxCount < 1) {
            result.error("too_many", "The maximum image count must be positive.", null)
            return
        }
        val directory = try {
            requireCachePath(File(tempDirPath))
        } catch (error: SecurityException) {
            result.error("permission_denied", error.message, null)
            return
        }
        if (!directory.exists() && !directory.mkdirs()) {
            result.error("storage_io", "The private temporary directory is unavailable.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("image/png", "image/jpeg", "image/webp"),
            )
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            pendingRequest = PendingRequest(
                requestCode = requestPickImages,
                result = result,
                tempDirectoryPath = directory.path,
                maxBytes = maxBytes,
                maxCount = maxCount,
            )
            startActivityForResult(intent, requestPickImages)
        } catch (error: ActivityNotFoundException) {
            pendingRequest = null
            result.error("unavailable", "No image picker is available.", null)
        } catch (error: SecurityException) {
            pendingRequest = null
            result.error("permission_denied", error.message, null)
        }
    }

    private fun startCaptureImage(
        targetPath: String?,
        maxBytes: Long?,
        result: MethodChannel.Result,
    ) {
        if (pendingRequest != null) {
            result.error("unavailable", "Another system file operation is active.", null)
            return
        }
        if (targetPath.isNullOrBlank()) {
            result.error("storage_io", "A private camera target is required.", null)
            return
        }
        if (maxBytes != null && maxBytes <= 0) {
            result.error("storage_io", "The maximum image size must be positive.", null)
            return
        }
        val target = try {
            requireCachePath(File(targetPath))
        } catch (error: SecurityException) {
            result.error("permission_denied", error.message, null)
            return
        }
        try {
            if (target.isDirectory) {
                throw IllegalArgumentException("The camera target is a directory.")
            }
            target.parentFile?.let { parent ->
                if (!parent.exists() && !parent.mkdirs()) {
                    throw IllegalStateException("Cannot create the camera temp directory.")
                }
            }
            if (target.exists()) target.delete()
            if (!target.createNewFile()) {
                throw IllegalStateException("Cannot create the camera temp file.")
            }
        } catch (error: Exception) {
            target.delete()
            result.error("storage_io", error.message ?: "Cannot prepare camera storage.", null)
            return
        }
        val uri = try {
            FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                target,
            )
        } catch (error: IllegalArgumentException) {
            target.delete()
            result.error("storage_io", error.message, null)
            return
        }
        val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
            putExtra(MediaStore.EXTRA_OUTPUT, uri)
            clipData = ClipData.newUri(contentResolver, "camera", uri)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            pendingRequest = PendingRequest(
                requestCode = requestCaptureImage,
                result = result,
                targetPath = target.path,
                maxBytes = maxBytes,
            )
            startActivityForResult(intent, requestCaptureImage)
        } catch (error: ActivityNotFoundException) {
            target.delete()
            pendingRequest = null
            result.error("unavailable", "No camera app is available.", null)
        } catch (error: SecurityException) {
            target.delete()
            pendingRequest = null
            result.error("permission_denied", error.message, null)
        }
    }

    private fun shareFile(
        sourcePath: String?,
        suggestedName: String?,
        mimeType: String?,
        subject: String?,
        result: MethodChannel.Result,
    ) {
        val source = sourcePath?.let(::File)
        if (source == null || !source.isFile) {
            result.error("storage_io", "The private file to share is missing.", null)
            return
        }
        val shareDirectory = File(cacheDir, "shared_files").apply { mkdirs() }
        val safeName = File(suggestedName ?: source.name).name.ifBlank { source.name }
        val handoff = File(shareDirectory, safeName)
        try {
            source.inputStream().use { input ->
                FileOutputStream(handoff).use { output ->
                    input.copyTo(output, 64 * 1024)
                }
            }
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                handoff,
            )
            val send = Intent(Intent.ACTION_SEND).apply {
                type = mimeType ?: "application/octet-stream"
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!subject.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                clipData = ClipData.newUri(contentResolver, handoff.name, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val chooser = Intent.createChooser(send, subject).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                clipData = send.clipData
            }
            val cutoff = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
            shareDirectory.listFiles()?.forEach { candidate ->
                if (candidate != handoff && candidate.lastModified() < cutoff) {
                    candidate.delete()
                }
            }
            startActivity(chooser)
            result.success(mapOf("status" to "completed"))
        } catch (error: ActivityNotFoundException) {
            handoff.delete()
            result.error("unavailable", "No application can receive the shared file.", null)
        } catch (error: SecurityException) {
            handoff.delete()
            result.error("permission_denied", error.message, null)
        } catch (error: Exception) {
            handoff.delete()
            result.error("storage_io", error.message, null)
        }
    }

    @Deprecated("Uses the Activity result callback required by FlutterActivity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val request = pendingRequest ?: return
        if (request.requestCode != requestCode) return
        pendingRequest = null
        if (requestCode == requestCaptureImage) {
            handleCaptureResult(request, resultCode)
            return
        }
        val uris = try {
            if (requestCode == requestPickImages) {
                collectSelectedImageUris(data, request.maxCount ?: 10)
            } else {
                listOfNotNull(data?.data)
            }
        } catch (error: Throwable) {
            cleanupRequestFiles(request)
            request.result.error(
                platformErrorCode(error),
                error.message ?: "The selected images are invalid.",
                null,
            )
            return
        }
        if (resultCode != Activity.RESULT_OK || uris.isEmpty()) {
            cleanupRequestFiles(request)
            request.result.success(mapOf("status" to "cancelled"))
            return
        }
        ioExecutor.execute {
            try {
                val response = when (requestCode) {
                    requestSave -> saveToUri(uris.single(), request.sourcePath!!)
                    requestPick -> pickToPrivateFile(
                        uris.single(),
                        request.targetPath!!,
                        request.maxBytes,
                    )
                    requestPickImages -> pickImagesToPrivateDirectory(
                        uris,
                        File(request.tempDirectoryPath!!),
                        request.maxBytes,
                        request.maxCount ?: uris.size,
                    )
                    else -> error("Unknown request")
                }
                runOnUiThread { request.result.success(response) }
            } catch (error: Throwable) {
                cleanupRequestFiles(request)
                runOnUiThread {
                    request.result.error(
                        platformErrorCode(error),
                        error.message ?: "The system file operation failed.",
                        null,
                    )
                }
            }
        }
    }

    private fun handleCaptureResult(request: PendingRequest, resultCode: Int) {
        val target = File(request.targetPath!!)
        if (resultCode != Activity.RESULT_OK) {
            target.delete()
            request.result.success(mapOf("status" to "cancelled"))
            return
        }
        ioExecutor.execute {
            try {
                if (!target.isFile || target.length() <= 0L) {
                    throw FileNotFoundException("The camera did not write an image.")
                }
                if (request.maxBytes != null && target.length() > request.maxBytes) {
                    throw FileTooLargeException(
                        "The captured image exceeds the ${request.maxBytes} byte limit.",
                    )
                }
                runOnUiThread {
                    request.result.success(
                        mapOf(
                            "status" to "completed",
                            "path" to target.path,
                            "displayName" to "camera-${System.currentTimeMillis()}",
                        ),
                    )
                }
            } catch (error: Throwable) {
                target.delete()
                runOnUiThread {
                    request.result.error(
                        platformErrorCode(error),
                        error.message ?: "The camera failed to create an image.",
                        null,
                    )
                }
            }
        }
    }

    private fun saveToUri(uri: Uri, sourcePath: String): Map<String, String> {
        val source = File(sourcePath)
        if (!source.isFile) {
            throw FileNotFoundException("The private source file is missing.")
        }
        try {
            contentResolver.openOutputStream(uri, "w")?.use { output ->
                source.inputStream().use { input ->
                    input.copyTo(output, 64 * 1024)
                }
            } ?: throw FileNotFoundException("The selected destination is unavailable.")
        } catch (error: Throwable) {
            try {
                if (DocumentsContract.isDocumentUri(this, uri)) {
                    DocumentsContract.deleteDocument(contentResolver, uri)
                }
            } catch (_: Exception) {
            }
            throw error
        }
        return mapOf("status" to "completed")
    }

    private fun pickToPrivateFile(
        uri: Uri,
        targetPath: String,
        maxBytes: Long?,
    ): Map<String, String> {
        val target = File(targetPath)
        copyUriToPrivateFile(uri, target, maxBytes)
        val displayName = resolveDisplayName(uri)
            ?.takeIf { it.isNotBlank() }
            ?: target.name
        return mapOf(
            "status" to "completed",
            "displayName" to displayName,
        )
    }

    private fun pickImagesToPrivateDirectory(
        uris: List<Uri>,
        tempDirectory: File,
        maxBytes: Long?,
        maxCount: Int,
    ): Map<String, Any> {
        if (uris.size > maxCount) {
            throw TooManyImagesException("Too many images were selected.")
        }
        val directory = requireCachePath(tempDirectory)
        if (!directory.exists() && !directory.mkdirs()) {
            throw FileNotFoundException("The private temporary directory is unavailable.")
        }
        try {
            val files = mutableListOf<Map<String, String>>()
            uris.forEachIndexed { index, uri ->
                val target = File(directory, "image-$index.part")
                copyUriToPrivateFile(uri, target, maxBytes)
                val displayName = resolveDisplayName(uri)
                    ?.takeIf { it.isNotBlank() }
                    ?: "image-${index + 1}"
                files.add(
                    mapOf(
                        "path" to target.path,
                        "displayName" to displayName,
                    ),
                )
            }
            return mapOf("status" to "completed", "files" to files)
        } catch (error: Throwable) {
            directory.listFiles()?.forEach { it.deleteRecursively() }
            throw error
        }
    }

    private fun copyUriToPrivateFile(uri: Uri, target: File, maxBytes: Long?) {
        try {
            target.parentFile?.mkdirs()
            contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(target).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        if (maxBytes != null && total > maxBytes) {
                            throw FileTooLargeException(
                                "The selected file exceeds the $maxBytes byte limit.",
                            )
                        }
                        output.write(buffer, 0, read)
                    }
                }
            } ?: throw FileNotFoundException("The selected document cannot be read.")
        } catch (error: Throwable) {
            target.delete()
            throw error
        }
    }

    private fun collectSelectedImageUris(data: Intent?, maxCount: Int): List<Uri> {
        val uris = mutableListOf<Uri>()
        val clip = data?.clipData
        if (clip != null) {
            for (index in 0 until clip.itemCount) {
                val uri = clip.getItemAt(index).uri ?: continue
                if (uris.none { it == uri }) uris.add(uri)
            }
        } else {
            data?.data?.let { uris.add(it) }
        }
        if (uris.size > maxCount) {
            throw TooManyImagesException("Too many images were selected.")
        }
        return uris
    }

    private fun resolveDisplayName(uri: Uri): String? {
        try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) return cursor.getString(index)
                }
            }
        } catch (_: Exception) {
        }
        return uri.lastPathSegment
            ?.substringAfterLast('/')
            ?.substringAfterLast(':')
    }

    private fun requireCachePath(file: File): File {
        val canonical = file.canonicalFile
        val cacheRoot = cacheDir.canonicalFile
        if (canonical.path != cacheRoot.path &&
            !canonical.path.startsWith(cacheRoot.path + File.separator)
        ) {
            throw SecurityException("Temporary images must stay inside the app cache directory.")
        }
        return canonical
    }

    private fun cleanupRequestFiles(request: PendingRequest) {
        when (request.requestCode) {
            requestCaptureImage -> request.targetPath?.let { File(it).delete() }
            requestPickImages -> request.tempDirectoryPath?.let { path ->
                File(path).listFiles()?.forEach { it.deleteRecursively() }
            }
        }
    }

    private fun platformErrorCode(error: Throwable): String {
        if (error is SecurityException) return "permission_denied"
        if (error is FileTooLargeException) return "too_large"
        if (error is TooManyImagesException) return "too_many"
        val message = error.message?.lowercase().orEmpty()
        if (error is FileNotFoundException &&
            (message.contains("eacces") ||
                message.contains("eperm") ||
                message.contains("permission denied"))
        ) {
            return "permission_denied"
        }
        return "storage_io"
    }

    override fun onDestroy() {
        pendingRequest?.let { request ->
            cleanupRequestFiles(request)
        }
        pendingRequest?.result?.success(mapOf("status" to "cancelled"))
        pendingRequest = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
