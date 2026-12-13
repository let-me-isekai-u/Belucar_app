package com.belucar.beluga

import android.os.Build
import android.content.res.Configuration
import io.flutter.embedding.android.FlutterActivity

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "beluga/client_usage")
            .setMethodCallHandler { call, result ->
                if (call.method != "read") {
                    result.notImplemented()
                } else {
                    val layout = resources.configuration.screenLayout and Configuration.SCREENLAYOUT_SIZE_MASK
                    val type = when (layout) {
                        Configuration.SCREENLAYOUT_SIZE_LARGE, Configuration.SCREENLAYOUT_SIZE_XLARGE -> "Tablet"
                        Configuration.SCREENLAYOUT_SIZE_NORMAL, Configuration.SCREENLAYOUT_SIZE_SMALL -> "Mobile"
                        else -> null
                    }
                    @Suppress("DEPRECATION")
                    val version = runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull()
                    result.success(mapOf(
                        "os" to "Android",
                        "osVersion" to Build.VERSION.RELEASE,
                        "deviceType" to type,
                        "manufacturer" to Build.MANUFACTURER,
                        "deviceModel" to Build.MODEL,
                        "appVersion" to version
                    ))
                }
            }
    }
}
