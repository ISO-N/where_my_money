package com.example.where_my_money

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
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
    }

    private data class PendingRequest(
        val requestCode: Int,
        val result: MethodChannel.Result,
        val sourcePath: String? = null,
        val targetPath: String? = null,
        val maxBytes: Long? = null,
    )

    private class FileTooLargeException(message: String) : Exception(message)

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
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            request.result.success(mapOf("status" to "cancelled"))
            return
        }
        ioExecutor.execute {
            try {
                val response = when (requestCode) {
                    requestSave -> saveToUri(uri, request.sourcePath!!)
                    requestPick -> pickToPrivateFile(
                        uri,
                        request.targetPath!!,
                        request.maxBytes,
                    )
                    else -> error("Unknown request")
                }
                runOnUiThread { request.result.success(response) }
            } catch (error: Throwable) {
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
        val displayName = uri.lastPathSegment
            ?.substringAfterLast('/')
            ?.substringAfterLast(':')
            ?.takeIf { it.isNotBlank() }
            ?: target.name
        return mapOf(
            "status" to "completed",
            "displayName" to displayName,
        )
    }

    private fun platformErrorCode(error: Throwable): String {
        if (error is SecurityException) return "permission_denied"
        if (error is FileTooLargeException) return "too_large"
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
        pendingRequest?.result?.success(mapOf("status" to "cancelled"))
        pendingRequest = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
