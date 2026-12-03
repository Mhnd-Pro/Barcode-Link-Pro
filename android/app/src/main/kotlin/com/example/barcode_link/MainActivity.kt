package com.example.barcode_link

import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.net.Uri
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var scanToneGenerator: ToneGenerator? = null

    override fun onResume() {
        super.onResume()
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onPause() {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        super.onPause()
    }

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

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "barcode_link/phone_preferences",
        ).setMethodCallHandler { call, result ->
            val preferences = getSharedPreferences("barcode_link", MODE_PRIVATE)
            when (call.method) {
                "getLastUsedIp" -> result.success(
                    preferences.getString("last_used_ip", null),
                )

                "setLastUsedIp" -> {
                    val ip = call.argument<String>("ip")
                    if (ip.isNullOrBlank()) {
                        result.error(
                            "invalid_ip",
                            "A non-empty IP address is required.",
                            null,
                        )
                    } else if (preferences.edit().putString("last_used_ip", ip).commit()) {
                        result.success(true)
                    } else {
                        result.error(
                            "save_failed",
                            "The IP address could not be saved.",
                            null,
                        )
                    }
                }

                "openUpdateUrl" -> {
                    val url = call.argument<String>("url")
                    val uri = url?.let(Uri::parse)
                    if (uri == null ||
                        uri.scheme != "https" ||
                        uri.host != "github.com"
                    ) {
                        result.error(
                            "invalid_update_url",
                            "A trusted HTTPS GitHub URL is required.",
                            null,
                        )
                    } else {
                        try {
                            startActivity(
                                Intent(Intent.ACTION_VIEW, uri)
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                            )
                            result.success(null)
                        } catch (error: android.content.ActivityNotFoundException) {
                            result.error(
                                "no_browser",
                                "No browser is available to open the update.",
                                error.message,
                            )
                        }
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
