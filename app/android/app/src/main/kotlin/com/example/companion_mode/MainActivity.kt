package com.example.companion_mode

import android.Manifest
import android.content.pm.PackageManager
import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var captureChannel: MethodChannel? = null
    private var notificationResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        captureChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "companion_mode/screen_capture")
        CaptureService.onStopped = {
            runOnUiThread { captureChannel?.invokeMethod("captureServiceStopped", null) }
        }
        captureChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                        result.success(true)
                    } else if (notificationResult != null) {
                        result.error("PERMISSION_PENDING", "A notification permission request is already open", null)
                    } else {
                        notificationResult = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 6301)
                    }
                }
                "startService" -> {
                    if (CaptureService.running) {
                        result.success(null)
                    } else {
                        // Consent is obtained in Dart before reaching this call.
                        CaptureService.onReady = { error ->
                            runOnUiThread {
                                if (error == null) result.success(null)
                                else result.error("CAPTURE_SERVICE", error, null)
                            }
                        }
                        try {
                            val intent = Intent(this, CaptureService::class.java)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent)
                            else startService(intent)
                        } catch (e: Exception) {
                            CaptureService.onReady = null
                            result.error("CAPTURE_SERVICE", e.message, null)
                        }
                    }
                }
                "stopService" -> {
                    stopService(Intent(this, CaptureService::class.java))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 6301) {
            notificationResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            notificationResult = null
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        stopService(Intent(this, CaptureService::class.java))
        captureChannel?.setMethodCallHandler(null)
        captureChannel = null
        notificationResult?.success(false)
        notificationResult = null
        CaptureService.onStopped = null
        CaptureService.onReady = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
