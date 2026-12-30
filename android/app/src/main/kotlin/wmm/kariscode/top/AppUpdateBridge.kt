package wmm.kariscode.top

import android.app.Activity
import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.zip.ZipFile

/** Owns only update metadata and files. No accounting database access. */
class AppUpdateBridge(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "wmm.kariscode.top/app_update")
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val prefs = activity.getSharedPreferences("app_updates", Context.MODE_PRIVATE)
    private val manager = activity.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
    private val pm = activity.packageManager
    private val packageName = activity.packageName
    private val lifecycle = UpdateTaskLifecycle()
    private val metadata get() = pm.getApplicationInfo(packageName, PackageManager.GET_META_DATA).metaData
    private val installable get() = metadata.getBoolean("wmm.update.enabled", false) &&
        activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0
    private val directory: File get() {
        val root = activity.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
            ?: throw UpdateFailure("无法访问更新目录，请检查可用存储空间")
        return File(root, "updates").also {
            if (!it.isDirectory && !it.mkdirs()) throw UpdateFailure("无法创建更新目录")
        }
    }

    init { channel.setMethodCallHandler(this) }

    fun close() {
        if (!lifecycle.close()) return
        channel.setMethodCallHandler(null)
        // Queued verification jobs drain through finally to release their shared
        // reservation. Running hashes stop when they observe the closed state.
        executor.shutdown()
    }

    private fun postIfActive(action: () -> Unit) {
        main.post { if (lifecycle.isActive) action() }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (!lifecycle.isActive) {
            result.error("update_closed", "更新页面已关闭", null)
            return
        }
        executor.execute {
            if (!lifecycle.isActive) return@execute
            try {
                val value: Any? = when (call.method) {
                    "info" -> appInfo()
                    "readCache" -> prefs.getString("releaseCache", null)
                    "writeCache" -> lifecycle.mutate {
                        if (!prefs.edit().putString("releaseCache", call.arguments as String).commit()) {
                            throw UpdateFailure("更新信息已获取，但本机缓存保存失败")
                        }
                        null
                    }
                    "task" -> queryTask()
                    "download" -> { startDownload(JSONObject(call.arguments as Map<*, *>)); null }
                    "cancel" -> { cancel(); null }
                    "install" -> {
                        requireInstallable()
                        if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
                            false
                        } else {
                            val file = verify()
                            val uri = FileProvider.getUriForFile(activity, "$packageName.update.files", file)
                            val intent = Intent(Intent.ACTION_VIEW)
                                .setDataAndType(uri, "application/vnd.android.package-archive")
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            launch(intent, result, true)
                            return@execute
                        }
                    }
                    "openInstallSettings" -> {
                        val intent = if (Build.VERSION.SDK_INT >= 26) {
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                        } else Intent(Settings.ACTION_SECURITY_SETTINGS)
                        launch(intent, result, null)
                        return@execute
                    }
                    else -> { postIfActive { result.notImplemented() }; return@execute }
                }
                postIfActive { result.success(value) }
            } catch (error: Exception) {
                val message = (error as? UpdateFailure)?.message ?: "更新操作失败，请检查网络与存储空间后重试"
                postIfActive { result.error("update_failed", message, null) }
            }
        }
    }

    private fun launch(intent: Intent, result: MethodChannel.Result, value: Any?) {
        postIfActive {
            try {
                activity.startActivity(intent)
                result.success(value)
            } catch (error: Exception) {
                result.error("install_unavailable", "无法打开系统安装或授权页面，请稍后重试", null)
            }
        }
    }

    private fun requireInstallable() {
        if (!installable) throw UpdateFailure("调试版仅支持查看更新，请前往 Release 下载正式版")
    }

    private fun appInfo(): Map<String, Any> {
        val version = metadata.getString("wmm.update.version")
            ?: throw UpdateFailure("无法读取应用版本信息")
        val build = metadata.get("wmm.update.build")?.toString()?.toLongOrNull()
            ?: throw UpdateFailure("无法读取应用版本信息")
        return mapOf(
            "version" to version,
            "build" to build,
            "abis" to Build.SUPPORTED_ABIS.toList(),
            "canInstall" to installable,
            "debug" to !installable,
        )
    }

    private fun savedTask(): JSONObject? = prefs.getString("task", null)?.let { JSONObject(it) }
    private fun saveTask(task: JSONObject) {
        if (!prefs.edit().putString("task", task.toString()).commit()) throw UpdateFailure("下载任务保存失败，请重试")
    }

    private fun taskFile(task: JSONObject): File {
        val name = try {
            fileIdentity(task.getLong("assetId"), task.getLong("build"))
        } catch (error: IllegalArgumentException) {
            throw UpdateFailure(error.message ?: "下载文件信息无效，请重新下载")
        }
        return File(directory, name)
    }

    private fun expectedCode(task: JSONObject): Long {
        return try {
            releaseVersionCode(task.getLong("build"), task.getString("abi"))
        } catch (error: IllegalArgumentException) {
            throw UpdateFailure(error.message ?: "安装包构建号无效")
        }
    }

    private fun startDownload(task: JSONObject) = lifecycle.mutate {
        requireInstallable()
        if (savedTask() != null) throw UpdateFailure("请先取消已有下载或删除已有安装包")
        val request = try {
            validateReleaseRequest(
                ReleaseRequest(
                    tag = task.getString("tag"),
                    version = task.getString("version"),
                    build = task.getLong("build"),
                    abi = task.getString("abi"),
                    assetId = task.getLong("assetId"),
                    url = task.getString("url"),
                    assetName = task.getString("name"),
                    size = task.getLong("size"),
                    digest = task.optString("digest").takeUnless { it.isEmpty() || it == "null" },
                ),
                supportedAbis = Build.SUPPORTED_ABIS.toList(),
                packageName = packageName,
            )
        } catch (error: IllegalArgumentException) {
            throw UpdateFailure(error.message ?: "安装包来源或版本信息无效，请重新检查更新")
        }
        val version = request.version
        val url = Uri.parse(request.url)
        val expected = releaseVersionCode(request.build, request.abi)
        if (expected <= versionCode(pm.getPackageInfo(packageName, 0))) {
            throw UpdateFailure("该安装包的构建号不能用于升级当前应用，请查看 Release 页面")
        }
        task.put("fileName", fileIdentity(request.assetId, request.build))
        val file = taskFile(task)
        if (file.exists() && !file.delete()) throw UpdateFailure("无法清理旧安装包，请检查存储空间")
        val download = DownloadManager.Request(url)
            .setTitle("Where My Money $version")
            .setDescription("正在下载安装包，可继续记账")
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(false)
            .setDestinationUri(Uri.fromFile(file))
        val id = manager.enqueue(download)
        task.put("id", id)
        try { saveTask(task) } catch (error: Exception) { manager.remove(id); file.delete(); throw error }
    }

    private fun queryTask(): Map<String, Any?>? {
        val task = lifecycle.mutate { savedTask() } ?: return null
        val id = task.getLong("id")
        if (lifecycle.isVerifying(id)) {
            return mapOf(
                "id" to id,
                "tag" to task.getString("tag"),
                "status" to TaskStatus.VERIFYING.wireValue,
                "received" to task.getLong("size"),
                "total" to task.getLong("size"),
                "reason" to null,
            )
        }
        if (!installable) return taskResult(task, TaskStatus.FAILED, 0, task.getLong("size"), "调试版仅支持查看更新，请前往 Release 下载正式版")
        var status = TaskStatus.FAILED
        var received = 0L
        var total = task.getLong("size")
        var reason: String? = "系统下载任务已移除，请重新下载"
        manager.query(DownloadManager.Query().setFilterById(task.getLong("id"))).use { cursor ->
            if (cursor.moveToFirst()) {
                fun number(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
                received = number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR).coerceAtLeast(0)
                total = number(DownloadManager.COLUMN_TOTAL_SIZE_BYTES).takeIf { it > 0 } ?: total
                val outcome = when (number(DownloadManager.COLUMN_STATUS).toInt()) {
                    DownloadManager.STATUS_PENDING -> DownloadOutcome.PENDING
                    DownloadManager.STATUS_RUNNING -> DownloadOutcome.RUNNING
                    DownloadManager.STATUS_PAUSED -> DownloadOutcome.PAUSED
                    DownloadManager.STATUS_SUCCESSFUL -> DownloadOutcome.SUCCESSFUL
                    else -> DownloadOutcome.FAILED
                }
                val pauseCause = queryPauseCause(number(DownloadManager.COLUMN_REASON).toInt())
                val downloadFailure = queryDownloadFailure(number(DownloadManager.COLUMN_REASON).toInt())
                val file = taskFile(task)
                val resolved = resolveSystemDownload(
                    outcome = outcome,
                    fileExists = file.isFile,
                    fileLength = file.length(),
                    expectedSize = task.getLong("size"),
                    verified = task.optBoolean("verified", false),
                    failureReason = task.optString("failure").takeUnless { it.isEmpty() || !task.has("failure") },
                    pauseCause = pauseCause,
                    downloadFailure = downloadFailure,
                )
                status = resolved.status
                reason = resolved.reason
            }
        }
        val resolution = resolveTaskUpdate(
            id = task.getLong("id"),
            tag = task.getString("tag"),
            received = received,
            total = total,
            system = ResolvedTaskStatus(status, reason),
            verifying = lifecycle.isVerifying(task.getLong("id")),
        )
        status = resolution.task.status
        reason = resolution.task.reason
        if (resolution.shouldVerify) {
            val id = resolution.task.id
            verifyAsync(id)
        }
        return mapOf("id" to resolution.task.id, "tag" to resolution.task.tag,
            "status" to status.wireValue, "received" to received, "total" to total, "reason" to reason)
    }

    private fun taskResult(
        task: JSONObject,
        status: TaskStatus,
        received: Long,
        total: Long,
        reason: String?,
    ) = mapOf(
        "id" to task.getLong("id"),
        "tag" to task.getString("tag"),
        "status" to status.wireValue,
        "received" to received,
        "total" to total,
        "reason" to reason,
    )

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signerSet(info: PackageInfo): Set<String> = if (Build.VERSION.SDK_INT >= 28) {
        // Android 10 can populate only the legacy signatures even when both
        // package manager flags are requested. Never fall back to history,
        // which could accept an older certificate instead of the current one.
        val certificates = info.signingInfo?.apkContentsSigners?.takeIf { it.isNotEmpty() }
            ?: info.signatures
            ?: emptyArray()
        certificates.map { formatCertificateSha256(MessageDigest.getInstance("SHA-256").digest(it.toByteArray())) }.toSet()
    } else {
        info.signatures?.map {
            formatCertificateSha256(MessageDigest.getInstance("SHA-256").digest(it.toByteArray()))
        }?.toSet() ?: emptySet()
    }

    private fun verify(requireReady: Boolean = true, expectedId: Long? = null): File {
        lifecycle.requireActive()
        requireInstallable()
        val original = lifecycle.mutate { prefs.getString("task", null) }
            ?: throw UpdateFailure("没有可安装的更新，请先下载")
        val task = JSONObject(original)
        if (expectedId != null && task.getLong("id") != expectedId) {
            throw UpdateFailure("下载任务已变化，请重新检查")
        }
        val file = try {
            val file = taskFile(task)
            val fileExists = file.isFile
            val fileLength = file.length()
            val resolved = resolveSystemDownload(
                outcome = DownloadOutcome.SUCCESSFUL,
                fileExists = fileExists,
                fileLength = fileLength,
                expectedSize = task.getLong("size"),
                verified = task.optBoolean("verified", false),
                failureReason = task.optString("failure").takeUnless { it.isEmpty() || !task.has("failure") },
            )
            if (requireReady && resolved.status != TaskStatus.READY &&
                resolved.status != TaskStatus.COMPLETE
            ) {
                throw UpdateFailure("安装包尚未下载完成或已失效，请重新下载")
            }
            if (!file.isFile || file.length() != task.getLong("size")) throw UpdateFailure("安装包不完整，请重新下载")
            val digest = task.optString("digest").takeUnless { it.isEmpty() || it == "null" }
            val digestMatches = digest == null ||
                sha256(file).equals(digest.removePrefix("sha256:"), ignoreCase = true)
            if (!digestMatches) {
                throw UpdateFailure("安装包校验失败，请重新下载")
            }
            lifecycle.requireActive()
            // Some Android 10 package managers need both flags to populate
            // archive signingInfo. API 28+ still compares the current signers.
            @Suppress("DEPRECATION")
            val flags = if (Build.VERSION.SDK_INT >= 28) {
                PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES
            } else {
                PackageManager.GET_SIGNATURES
            }
            val archive = pm.getPackageArchiveInfo(file.path, flags) ?: throw UpdateFailure("无法识别安装包，请重新下载")
            val current = pm.getPackageInfo(packageName, flags)
            val expectedCode = expectedCode(task)
            val abiEntryExists = ZipFile(file).use { zip ->
                zip.getEntry("lib/${task.getString("abi")}/libflutter.so") != null
            }
            val outcome = resolveVerification(
                archivePackageName = archive.packageName,
                expectedPackageName = packageName,
                archiveVersionName = archive.versionName.orEmpty(),
                expectedVersionName = task.getString("version"),
                archiveVersionCode = versionCode(archive),
                expectedVersionCode = expectedCode,
                installedVersionCode = versionCode(current),
                archiveSigners = signerSet(archive),
                installedSigners = signerSet(current),
                abiEntryExists = abiEntryExists,
                fileLength = file.length(),
                expectedSize = task.getLong("size"),
                digestMatches = digestMatches,
            )
            if (!outcome.verified) {
                throw UpdateFailure(outcome.failure ?: "安装包校验失败，请重新下载")
            }
            file
        } catch (error: Exception) {
            task.put("verified", false)
            task.put("failure", (error as? UpdateFailure)?.message ?: "安装包校验失败，请重新下载")
            publishVerification(original, task)
            throw UpdateFailure(task.getString("failure"))
        }
        task.remove("failure")
        task.put("verified", true)
        publishVerification(original, task)
        return file
    }

    private fun publishVerification(original: String, task: JSONObject) {
        if (!lifecycle.publishIfCurrent(
                original,
                { prefs.getString("task", null) },
                { saveTask(task) },
            )
        ) {
            throw UpdateFailure("下载任务已取消或更换，请重新检查")
        }
    }

    private fun sha256(file: File): String {
        val sha = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                lifecycle.requireActive()
                val count = input.read(buffer)
                if (count < 0) break
                sha.update(buffer, 0, count)
            }
        }
        return formatCertificateSha256(sha.digest())
    }

    private fun verifyAsync(expectedId: Long) {
        if (!lifecycle.beginVerification(expectedId)) return
        try {
            executor.execute {
                try {
                    verify(requireReady = false, expectedId = expectedId)
                } catch (_: Exception) {
                    // Current-task failures are persisted; stale work cannot publish.
                } finally {
                    lifecycle.finishVerification(expectedId)
                }
            }
        } catch (_: RejectedExecutionException) {
            lifecycle.finishVerification(expectedId)
        }
    }

    private fun cancel() = lifecycle.mutate {
        val task = savedTask() ?: return@mutate
        manager.remove(task.getLong("id"))
        val file = taskFile(task)
        if (file.exists() && !file.delete()) throw UpdateFailure("无法删除安装包，请重试")
        if (!prefs.edit().remove("task").commit()) throw UpdateFailure("无法清理下载任务，请重试")
    }

    private class UpdateFailure(override val message: String) : Exception(message)
}
