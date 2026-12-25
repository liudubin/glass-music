package com.liudubin.glassmusic

import android.webkit.CookieManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liudubin.glassmusic/cookies",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCookies" -> {
                    val url = call.argument<String>("url") ?: ""
                    val cookies = if (url.isNotEmpty()) {
                        CookieManager.getInstance().getCookie(url)
                    } else {
                        null
                    }
                    result.success(cookies ?: "")
                }
                else -> result.notImplemented()
            }
        }
    }
}
