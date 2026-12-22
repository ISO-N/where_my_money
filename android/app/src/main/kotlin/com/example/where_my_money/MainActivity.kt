package com.example.where_my_money

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.FileProvider
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.InvalidKeyException
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import java.util.concurrent.Executors
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONObject

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val channelName = "where_my_money/platform_files"
        private const val appLockChannelName = "where_my_money/app_lock"
        private const val requestPick = 4201
        private const val requestSave = 4202
        private const val requestPickImages = 4203
        private const val requestCaptureImage = 4204
        private const val appLockKeyAlias = "where_my_money_app_lock_v1"
        private const val appLockEnvelopeVersion = 1
        private const val appLockPayloadLimitBytes = 64 * 1024
        private const val appLockEnvelopeLimitBytes = 192 * 1024
        private const val appLockGcmTagBits = 128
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
    private class AppLockChannelException(
        val code: String,
        message: String,
    ) : Exception(message)

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingRequest: PendingRequest? = null
    private var pendingBiometricResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, appLockChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readConfig" -> readAppLockConfig(result)
                    "writeConfig" -> writeAppLockConfig(
                        call.argument<String>("payload"),
                        result,
                    )
                    "deleteConfig" -> deleteAppLockConfig(result)
                    "biometricAvailability" -> result.success(biometricAvailability())
                    "authenticate" -> authenticateBiometric(call, result)
                    "setSecureScreen" -> setSecureScreen(
                        call.argument<Boolean>("enabled"),
                        result,
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun setSecureScreen(enabled: Boolean?, result: MethodChannel.Result) {
        val secure = enabled ?: true
        try {
            if (secure) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        } catch (error: Exception) {
            result.error("storage_io", "Cannot update FLAG_SECURE.", null)
        }
    }

    private fun readAppLockConfig(result: MethodChannel.Result) {
        try {
            val file = appLockFile()
            if (!file.exists()) {
                result.success(null)
                return
            }
            if (!file.isFile || file.length() > appLockEnvelopeLimitBytes) {
                throw AppLockChannelException(
                    "keystore_corrupt",
                    "Encrypted app lock storage is invalid.",
                )
            }
            val envelope = FileInputStream(file).bufferedReader(Charsets.UTF_8).use {
                it.readText()
            }
            result.success(decryptAppLockEnvelope(envelope))
        } catch (error: AppLockChannelException) {
            result.error(error.code, error.message, null)
        } catch (error: IOException) {
            result.error("storage_io", "Cannot read encrypted app lock storage.", null)
        } catch (error: Exception) {
            result.error("keystore_corrupt", "Encrypted app lock storage is corrupt.", null)
        }
    }

    private fun writeAppLockConfig(
        payload: String?,
        result: MethodChannel.Result,
    ) {
        if (payload.isNullOrEmpty() ||
            payload.toByteArray(Charsets.UTF_8).size > appLockPayloadLimitBytes
        ) {
            result.error("invalid_payload", "App lock payload is invalid.", null)
            return
        }
        try {
            val encrypted = encryptAppLockPayload(payload)
            val directory = File(noBackupFilesDir, "app_lock")
            if (!directory.exists() && !directory.mkdirs()) {
                throw IOException("Cannot create private app lock storage.")
            }
            val target = File(directory, "state.v1.json")
            val temp = File(directory, ".state.v1.json.${System.nanoTime()}.tmp")
            try {
                FileOutputStream(temp).use { output ->
                    output.write(encrypted.toByteArray(Charsets.UTF_8))
                    output.flush()
                    output.fd.sync()
                }
                if (!temp.renameTo(target)) {
                    throw IOException("Cannot atomically replace app lock storage.")
                }
            } finally {
                if (temp.exists()) temp.delete()
            }
            result.success(null)
        } catch (error: AppLockChannelException) {
            result.error(error.code, error.message, null)
        } catch (error: IOException) {
            result.error("storage_io", "Cannot persist encrypted app lock storage.", null)
        } catch (error: GeneralSecurityException) {
            result.error("keystore_unavailable", "Android Keystore is unavailable.", null)
        } catch (error: Exception) {
            result.error("storage_io", "Cannot persist encrypted app lock storage.", null)
        }
    }

    private fun deleteAppLockConfig(result: MethodChannel.Result) {
        try {
            val directory = File(noBackupFilesDir, "app_lock")
            val target = File(directory, "state.v1.json")
            if (target.exists() && !target.delete()) {
                throw IOException("Cannot remove encrypted app lock storage.")
            }
            directory.listFiles()?.forEach { candidate ->
                if (candidate.name.startsWith(".state.v1.json.")) {
                    candidate.delete()
                }
            }
            result.success(null)
        } catch (error: IOException) {
            result.error("storage_io", "Cannot remove encrypted app lock storage.", null)
        }
    }

    private fun appLockFile(): File =
        File(File(noBackupFilesDir, "app_lock"), "state.v1.json")

    private fun appLockAad(): ByteArray =
        "wmm-app-lock-v1:$appLockKeyAlias".toByteArray(Charsets.UTF_8)

    private fun getOrCreateAppLockKey(): SecretKey {
        val keyStore = try {
            KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        } catch (error: IOException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        }
        try {
            val existing = keyStore.getEntry(appLockKeyAlias, null)
            if (existing is KeyStore.SecretKeyEntry) return existing.secretKey
        } catch (error: UnrecoverableKeyException) {
            throw AppLockChannelException(
                "keystore_key_invalidated",
                "Android Keystore key was invalidated.",
            )
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        }
        try {
            val generator = KeyGenerator.getInstance(
                KeyProperties.KEY_ALGORITHM_AES,
                "AndroidKeyStore",
            )
            val spec = KeyGenParameterSpec.Builder(
                appLockKeyAlias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .setRandomizedEncryptionRequired(true)
                .build()
            generator.init(spec)
            return generator.generateKey()
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        }
    }

    private fun encryptAppLockPayload(payload: String): String {
        val key = getOrCreateAppLockKey()
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key)
            cipher.updateAAD(appLockAad())
            val ciphertext = cipher.doFinal(payload.toByteArray(Charsets.UTF_8))
            return JSONObject()
                .put("version", appLockEnvelopeVersion)
                .put("alias", appLockKeyAlias)
                .put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
                .put(
                    "ciphertext",
                    Base64.encodeToString(ciphertext, Base64.NO_WRAP),
                )
                .toString()
        } catch (error: InvalidKeyException) {
            throw AppLockChannelException(
                "keystore_key_invalidated",
                "Android Keystore key was invalidated.",
            )
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore encryption failed.",
            )
        }
    }

    private fun decryptAppLockEnvelope(envelopeText: String): String {
        val envelope = try {
            JSONObject(envelopeText)
        } catch (error: Exception) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope is corrupt.",
            )
        }
        if (envelope.optInt("version", -1) != appLockEnvelopeVersion ||
            envelope.optString("alias") != appLockKeyAlias
        ) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope metadata is invalid.",
            )
        }
        val iv = decodeEnvelopeField(envelope, "iv")
        val ciphertext = decodeEnvelopeField(envelope, "ciphertext")
        if (iv.size != 12 || ciphertext.isEmpty()) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope fields are invalid.",
            )
        }
        val keyStore = try {
            KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        } catch (error: Exception) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        }
        val key = try {
            (keyStore.getEntry(appLockKeyAlias, null) as? KeyStore.SecretKeyEntry)
                ?.secretKey
                ?: throw AppLockChannelException(
                    "keystore_key_invalidated",
                    "Android Keystore key is missing.",
                )
        } catch (error: AppLockChannelException) {
            throw error
        } catch (error: UnrecoverableKeyException) {
            throw AppLockChannelException(
                "keystore_key_invalidated",
                "Android Keystore key was invalidated.",
            )
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_unavailable",
                "Android Keystore is unavailable.",
            )
        }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE,
                key,
                GCMParameterSpec(appLockGcmTagBits, iv),
            )
            cipher.updateAAD(appLockAad())
            return String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        } catch (error: KeyPermanentlyInvalidatedException) {
            throw AppLockChannelException(
                "keystore_key_invalidated",
                "Android Keystore key was permanently invalidated.",
            )
        } catch (error: AEADBadTagException) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock payload failed authentication.",
            )
        } catch (error: InvalidKeyException) {
            throw AppLockChannelException(
                "keystore_key_invalidated",
                "Android Keystore key is invalid.",
            )
        } catch (error: GeneralSecurityException) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock payload cannot be decrypted.",
            )
        } catch (error: IllegalArgumentException) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope parameters are invalid.",
            )
        }
    }

    private fun decodeEnvelopeField(envelope: JSONObject, key: String): ByteArray {
        val encoded = envelope.optString(key)
        if (encoded.isEmpty()) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope field is missing.",
            )
        }
        return try {
            Base64.decode(encoded, Base64.NO_WRAP)
        } catch (error: IllegalArgumentException) {
            throw AppLockChannelException(
                "keystore_corrupt",
                "Encrypted app lock envelope encoding is invalid.",
            )
        }
    }

    private fun biometricAvailability(): String {
        return try {
            when (
                BiometricManager.from(this).canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK,
                )
            ) {
                BiometricManager.BIOMETRIC_SUCCESS -> "available"
                BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> "notEnrolled"
                else -> "notSupported"
            }
        } catch (error: Exception) {
            "notSupported"
        }
    }

    private fun authenticateBiometric(
        call: io.flutter.plugin.common.MethodCall,
        result: MethodChannel.Result,
    ) {
        if (pendingBiometricResult != null) {
            result.error("busy", "Another biometric prompt is active.", null)
            return
        }
        val availability = biometricAvailability()
        if (availability != "available") {
            result.success(
                mapOf(
                    "status" to if (availability == "notEnrolled") {
                        "notEnrolled"
                    } else {
                        "notAvailable"
                    },
                ),
            )
            return
        }
        val title = call.argument<String>("title")
            ?.takeIf { it.isNotBlank() }
            ?: "生物识别验证"
        val subtitle = call.argument<String>("subtitle")
            ?.takeIf { it.isNotBlank() }
            ?: "验证后继续使用应用"
        val negativeButtonText = call.argument<String>("negativeButtonText")
            ?.takeIf { it.isNotBlank() }
            ?: "使用 PIN 码"
        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    authResult: BiometricPrompt.AuthenticationResult,
                ) {
                    completeBiometric(mapOf("status" to "authenticated"))
                }

                override fun onAuthenticationError(
                    errorCode: Int,
                    errString: CharSequence,
                ) {
                    completeBiometric(
                        mapOf("status" to mapBiometricError(errorCode)),
                    )
                }

                override fun onAuthenticationFailed() {
                }
            },
        )
        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setNegativeButtonText(negativeButtonText)
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_WEAK,
            )
            .build()
        pendingBiometricResult = result
        try {
            prompt.authenticate(promptInfo)
        } catch (error: Exception) {
            completeBiometric(mapOf("status" to "failed"))
        }
    }

    private fun completeBiometric(response: Map<String, String>) {
        val pending = pendingBiometricResult ?: return
        pendingBiometricResult = null
        pending.success(response)
    }

    private fun mapBiometricError(errorCode: Int): String = when (errorCode) {
        BiometricPrompt.ERROR_CANCELED,
        BiometricPrompt.ERROR_NEGATIVE_BUTTON,
        BiometricPrompt.ERROR_USER_CANCELED,
        -> "cancelled"
        BiometricPrompt.ERROR_LOCKOUT,
        BiometricPrompt.ERROR_LOCKOUT_PERMANENT,
        -> "lockout"
        BiometricPrompt.ERROR_NO_BIOMETRICS -> "notEnrolled"
        BiometricPrompt.ERROR_HW_NOT_PRESENT,
        BiometricPrompt.ERROR_HW_UNAVAILABLE,
        -> "notAvailable"
        else -> "failed"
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
        pendingBiometricResult?.success(mapOf("status" to "cancelled"))
        pendingBiometricResult = null
        pendingRequest?.let { request ->
            cleanupRequestFiles(request)
        }
        pendingRequest?.result?.success(mapOf("status" to "cancelled"))
        pendingRequest = null
        ioExecutor.shutdownNow()
        super.onDestroy()
    }
}
