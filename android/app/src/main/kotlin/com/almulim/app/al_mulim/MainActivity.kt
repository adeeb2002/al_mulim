package com.almulim.app.al_mulim

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "al_mulim/screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "apply" -> {
                        applyScreen(
                            call.argument<Double>("brightness"),
                            call.argument<Boolean>("keepOn") == true,
                        )
                        result.success(null)
                    }
                    "vibrateCompletion" -> result.success(vibrateCompletion())
                    else -> result.notImplemented()
                }
            }
    }

    private fun applyScreen(brightness: Double?, keepOn: Boolean) {
        // null = ترك السطوع لإعدادات الجهاز
        window.attributes = window.attributes.apply {
            screenBrightness = brightness?.toFloat()
                ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
        if (keepOn) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    /** ثلاث نبضات طويلة بأقصى شدة عند إتمام العدد المستهدف. */
    private fun vibrateCompletion(): Boolean {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager)
                .defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return false
        val timings = longArrayOf(0, 300, 120, 300, 120, 500)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val amplitudes = intArrayOf(0, 255, 0, 255, 0, 255)
            vibrator.vibrate(VibrationEffect.createWaveform(timings, amplitudes, -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings, -1)
        }
        return true
    }
}
