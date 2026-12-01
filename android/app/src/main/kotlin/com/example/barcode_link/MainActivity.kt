package com.example.barcode_link

import android.media.AudioManager
import android.media.ToneGenerator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var scanToneGenerator: ToneGenerator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        scanToneGenerator = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 100)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "barcode_link/phone_audio",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "playScanSound" -> {
                    val started = scanToneGenerator?.startTone(
                        ToneGenerator.TONE_PROP_BEEP,
                        160,
                    ) ?: false
                    if (started) {
                        result.success(null)
                    } else {
                        result.error(
                            "scan_tone_failed",
                            "The scan tone could not be played.",
                            null,
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        scanToneGenerator?.release()
        scanToneGenerator = null
        super.onDestroy()
    }
}
