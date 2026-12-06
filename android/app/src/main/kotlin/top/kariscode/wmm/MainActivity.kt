package top.kariscode.wmm

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.TimeZone

/**
 * Exposes the application private directories, the system IANA time zone and
 * the package identity to the Dart ledger, plus the two calls the update page
 * needs to hand a downloaded APK to the system installer.
 */
class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "where_my_money/platform"
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"

        /**
         * Matches the `FileProvider` authority in AndroidManifest.xml. It is
         * derived from the application id, so a debug build shares its own
         * private directory with its own installer only.
         */
        const val UPDATE_PROVIDER_SUFFIX = ".updates"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getNoBackupFilesDir" -> {
                        result.success(noBackupFilesDir.absolutePath)
                    }
                    "getSystemTimeZone" -> {
                        result.success(TimeZone.getDefault().id)
                    }
                    "getAppFilesDir" -> {
                        result.success(filesDir.absolutePath)
                    }
                    "getSupportedAbis" -> {
                        result.success(Build.SUPPORTED_ABIS.toList())
                    }
                    "getPackageInfo" -> {
                        result.success(packageInfo())
                    }
                    "installApk" -> {
                        installApk(call.argument<String>("path"), result)
                    }
                    "openInstallPermissionSettings" -> {
                        result.success(openInstallPermissionSettings())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Package name and versions of the running install. */
    private fun packageInfo(): Map<String, Any> {
        val info =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
        val versionCode =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
        return mapOf(
            "packageName" to packageName,
            "versionName" to (info.versionName ?: ""),
            "versionCode" to versionCode,
        )
    }

    /**
     * Opens the system installer for [path], which must be inside
     * `filesDir/updates/` so the [FileProvider] can serve it.
     *
     * The install permission is checked here rather than in Dart: on Android 8
     * and newer the call is cheap, and answering `needsPermission` avoids a
     * second round trip before the page shows the authorization hint.
     */
    private fun installApk(path: String?, result: MethodChannel.Result) {
        if (path.isNullOrEmpty()) {
            result.success("failed:安装包路径为空")
            return
        }
        val file = File(path)
        if (!file.isFile) {
            result.success("failed:安装包已不存在")
            return
        }
        // Before Android 8 the grant is the system wide "unknown sources"
        // switch, so a false positive here only means the installer itself asks.
        if (
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            result.success("needsPermission")
            return
        }
        try {
            val uri =
                FileProvider.getUriForFile(
                    this,
                    "$packageName$UPDATE_PROVIDER_SUFFIX",
                    file,
                )
            val intent =
                Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, APK_MIME_TYPE)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
            startActivity(intent)
            result.success("started")
        } catch (error: Exception) {
            // A vendor ROM may refuse the intent, or the file may have been
            // removed after the check. The page keeps the APK for a retry.
            val reason = error.message ?: error.javaClass.simpleName
            result.success("failed:$reason")
        }
    }

    /**
     * Opens the per app "install unknown apps" screen.
     *
     * Returns false when the platform has no such screen; the caller then falls
     * back to plain instructions instead of an unusable button.
     */
    private fun openInstallPermissionSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return false
        }
        return try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
            true
        } catch (error: Exception) {
            false
        }
    }
}
