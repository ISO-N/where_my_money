package com.example.where_my_money

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

/**
 * Exposes the application private (non backed up) directory and the current
 * system IANA time zone to the Dart ledger.
 */
class MainActivity : FlutterActivity() {
    private companion object {
        const val CHANNEL = "where_my_money/platform"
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
                    else -> result.notImplemented()
                }
            }
    }
}
