package com.javier.proyecto_app_delivery_gessof

import io.flutter.embedding.android.FlutterActivity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "flashdrop/notification_settings")
            .setMethodCallHandler { call, result ->
                if (call.method != "openNotifications") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"))
                val channelId = call.argument<String>("channelId")
                val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Intent(if (channelId == null) Settings.ACTION_APP_NOTIFICATION_SETTINGS
                        else Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                        putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        if (channelId != null) putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
                    }
                } else fallback
                try {
                    startActivity(if (intent.resolveActivity(packageManager) != null) intent else fallback)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("SETTINGS_UNAVAILABLE", "No se pudieron abrir los ajustes.", null)
                }
            }
    }
}
