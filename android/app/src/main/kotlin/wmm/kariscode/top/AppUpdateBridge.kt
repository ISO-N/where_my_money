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
        channel.setMethodCallHandler(null)
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        executor.execute {
            try {
                val value: Any? = when (call.method) {
                    "info" -> mapOf(
                        "version" to metadata.getString("wmm.update.version"),
                        "build" to metadata.get("wmm.update.build").toString().toLong(),
                        "abis" to Build.SUPPORTED_ABIS.toList(),
                        "canInstall" to installable,
                        "debug" to !installable,
                    )
                    "readCache" -> prefs.getString("releaseCache", null)
                    "writeCache" -> {
                        if (!prefs.edit().putString("releaseCache", call.arguments as String).commit()) {
                            throw UpdateFailure("更新信息已获取，但本机缓存保存失败")
                        }
                        null
                    }
                    "task" -> queryTask()
                    "download" -> { startDownload(JSONObject(call.arguments as Map<*, *>)); null }
                    "cancel" -> { cancel(); null }
                    "verify" -> { verify(); null }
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
                    else -> { main.post { result.notImplemented() }; return@execute }
                }
                main.post { result.success(value) }
            } catch (error: Exception) {
                val message = (error as? UpdateFailure)?.message ?: "更新操作失败，请检查网络与存储空间后重试"
                main.post { result.error("update_failed", message, null) }
            }
        }
    }

    private fun launch(intent: Intent, result: MethodChannel.Result, value: Any?) {
        main.post {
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

    private fun savedTask(): JSONObject? = prefs.getString("task", null)?.let { JSONObject(it) }
    private fun saveTask(task: JSONObject) {
        if (!prefs.edit().putString("task", task.toString()).commit()) throw UpdateFailure("下载任务保存失败，请重试")
    }

    private fun taskFile(task: JSONObject): File {
        val name = task.getString("fileName")
        if (!Regex("[0-9]+-[0-9]+\\.apk").matches(name)) throw UpdateFailure("下载文件信息无效，请重新下载")
        return File(directory, name)
    }

    private fun expectedCode(task: JSONObject): Long {
        val offset = when (task.getString("abi")) {
            "armeabi-v7a" -> 1000L
            "arm64-v8a" -> 2000L
            // Flutter reserves 3000 for the removed 32-bit x86 architecture.
            "x86_64" -> 4000L
            else -> throw UpdateFailure("此设备架构暂不支持应用内更新")
        }
        val build = task.getLong("build")
        if (build <= 0 || build + offset > Int.MAX_VALUE) throw UpdateFailure("安装包构建号无效")
        return build + offset
    }

    private fun startDownload(task: JSONObject) {
        requireInstallable()
        if (savedTask() != null) throw UpdateFailure("请先取消已有下载或删除已有安装包")
        val version = task.getString("version")
        val tag = task.getString("tag")
        val abi = task.getString("abi")
        val url = Uri.parse(task.getString("url"))
        if (!Regex("(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)").matches(version) ||
            tag != "v$version+${task.getLong("build")}" ||
            abi != Build.SUPPORTED_ABIS.firstOrNull() ||
            task.getString("name") != "app-$abi-release.apk" ||
            task.getLong("size") <= 0 || task.getLong("assetId") <= 0 ||
            url.scheme != "https" || url.host != "github.com" || url.userInfo != null ||
            url.pathSegments != listOf("ISO-N", "where_my_money", "releases", "download", tag, "app-$abi-release.apk")) {
            throw UpdateFailure("安装包来源或版本信息无效，请重新检查更新")
        }
        if (expectedCode(task) <= versionCode(pm.getPackageInfo(packageName, 0))) {
            throw UpdateFailure("该安装包的构建号不能用于升级当前应用，请查看 Release 页面")
        }
        val digest = task.optString("digest").takeUnless { it.isEmpty() || it == "null" }
        if (digest != null && !Regex("sha256:[a-fA-F0-9]{64}").matches(digest)) throw UpdateFailure("安装包校验信息无效")
        task.put("fileName", "${task.getLong("assetId")}-${task.getLong("build")}.apk")
        val file = taskFile(task)
        if (file.exists() && !file.delete()) throw UpdateFailure("无法清理旧安装包，请检查存储空间")
        val request = DownloadManager.Request(url)
            .setTitle("Where My Money $version")
            .setDescription("正在下载安装包，可继续记账")
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
            .setAllowedOverMetered(true)
            .setAllowedOverRoaming(false)
            .setDestinationUri(Uri.fromFile(file))
        val id = manager.enqueue(request)
        task.put("id", id)
        try { saveTask(task) } catch (error: Exception) { manager.remove(id); file.delete(); throw error }
    }

    private fun queryTask(): Map<String, Any?>? {
        val task = savedTask() ?: return null
        var status = "failed"
        var received = 0L
        var total = task.getLong("size")
        var reason: String? = "系统下载任务已移除，请重新下载"
        manager.query(DownloadManager.Query().setFilterById(task.getLong("id"))).use { cursor ->
            if (cursor.moveToFirst()) {
                fun number(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
                received = number(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR).coerceAtLeast(0)
                total = number(DownloadManager.COLUMN_TOTAL_SIZE_BYTES).takeIf { it > 0 } ?: total
                reason = null
                status = when (number(DownloadManager.COLUMN_STATUS).toInt()) {
                    DownloadManager.STATUS_PENDING -> "queued"
                    DownloadManager.STATUS_RUNNING -> "running"
                    DownloadManager.STATUS_PAUSED -> {
                        reason = when (number(DownloadManager.COLUMN_REASON).toInt()) {
                            DownloadManager.PAUSED_WAITING_FOR_NETWORK -> "等待网络恢复后继续下载"
                            DownloadManager.PAUSED_QUEUED_FOR_WIFI -> "等待 Wi-Fi 后继续下载"
                            else -> "系统正在等待重试下载"
                        }
                        "waiting"
                    }
                    DownloadManager.STATUS_SUCCESSFUL -> when {
                        !taskFile(task).isFile -> { reason = "安装包已丢失，请重新下载"; "failed" }
                        task.has("failure") -> { reason = task.getString("failure"); "failed" }
                        task.optBoolean("verified") && taskFile(task).length() == task.getLong("size") -> "ready"
                        else -> "complete"
                    }
                    else -> {
                        reason = when (number(DownloadManager.COLUMN_REASON).toInt()) {
                            DownloadManager.ERROR_INSUFFICIENT_SPACE -> "存储空间不足，请清理后重新下载"
                            DownloadManager.ERROR_CANNOT_RESUME -> "系统无法续传，请重新下载"
                            else -> "下载失败，请检查网络后重新下载"
                        }
                        "failed"
                    }
                }
            }
        }
        return mapOf("id" to task.getLong("id"), "tag" to task.getString("tag"),
            "status" to status, "received" to received, "total" to total, "reason" to reason)
    }

    @Suppress("DEPRECATION")
    private fun versionCode(info: PackageInfo): Long = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signerSet(info: PackageInfo): Set<String> = if (Build.VERSION.SDK_INT >= 28) {
        info.signingInfo?.apkContentsSigners?.map { it.toCharsString() }?.toSet() ?: emptySet()
    } else info.signatures?.map { it.toCharsString() }?.toSet() ?: emptySet()

    private fun verify(): File {
        requireInstallable()
        val task = savedTask() ?: throw UpdateFailure("没有可安装的更新，请先下载")
        try {
            val file = taskFile(task)
            if (queryTask()?.get("status") !in listOf("complete", "ready")) throw UpdateFailure("安装包尚未下载完成或已失效，请重新下载")
            if (!file.isFile || file.length() != task.getLong("size")) throw UpdateFailure("安装包不完整，请重新下载")
            val digest = task.optString("digest").takeUnless { it.isEmpty() || it == "null" }
            if (digest != null) {
                val sha = MessageDigest.getInstance("SHA-256")
                file.inputStream().buffered().use { input ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) { val count = input.read(buffer); if (count < 0) break; sha.update(buffer, 0, count) }
                }
                val actual = sha.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
                if (!actual.equals(digest.removePrefix("sha256:"), ignoreCase = true)) throw UpdateFailure("安装包校验失败，请重新下载")
            }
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
            if (archive.packageName != packageName) throw UpdateFailure("安装包不属于当前应用，请重新下载")
            if (archive.versionName != task.getString("version") || versionCode(archive) != expectedCode(task)) throw UpdateFailure("安装包与发布版本不一致，请查看 Release 页面")
            if (versionCode(archive) <= versionCode(current)) throw UpdateFailure("安装包版本不能用于升级当前应用")
            if (signerSet(archive).isEmpty() || signerSet(archive) != signerSet(current)) throw UpdateFailure("安装包签名与当前应用不一致，请查看 Release 页面")
            ZipFile(file).use { zip ->
                if (zip.getEntry("lib/${task.getString("abi")}/libflutter.so") == null) throw UpdateFailure("安装包架构与当前设备不一致")
            }
            task.remove("failure")
            task.put("verified", true)
            saveTask(task)
            return file
        } catch (error: Exception) {
            task.put("verified", false)
            task.put("failure", (error as? UpdateFailure)?.message ?: "安装包校验失败，请重新下载")
            saveTask(task)
            throw UpdateFailure(task.getString("failure"))
        }
    }

    private fun cancel() {
        val task = savedTask() ?: return
        manager.remove(task.getLong("id"))
        val file = taskFile(task)
        if (file.exists() && !file.delete()) throw UpdateFailure("无法删除安装包，请重试")
        if (!prefs.edit().remove("task").commit()) throw UpdateFailure("无法清理下载任务，请重试")
    }

    private class UpdateFailure(override val message: String) : Exception(message)
}
