package com.mahmoudmoo.lamma

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // LAM-64: the voice call's foreground service (VoiceCallService).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lamma/voice_call")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val intent = Intent(this, VoiceCallService::class.java)
                            .putExtra(VoiceCallService.EXTRA_TITLE, call.argument<String>("title"))
                            .putExtra(VoiceCallService.EXTRA_TEXT, call.argument<String>("text"))
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startForegroundService(intent)
                            } else {
                                startService(intent)
                            }
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("VOICE_SERVICE", error.message, null)
                        }
                    }
                    "stop" -> {
                        stopService(Intent(this, VoiceCallService::class.java))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
