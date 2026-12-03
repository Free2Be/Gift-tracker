package com.free2be.gift_tracker

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity is required for the fingerprint prompt (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    // A share that launched the app; handed to Dart once it asks for it.
    private var initialShare: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) initialShare = extractShare(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gift_tracker/share")
        channel!!.setMethodCallHandler { call, result ->
            if (call.method == "getInitialShare") {
                result.success(initialShare)
                initialShare = null
            } else {
                result.notImplemented()
            }
        }
    }

    // A share while the app is already open (launchMode is singleTask).
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractShare(intent)?.let { channel?.invokeMethod("onShare", it) }
    }

    private fun extractShare(intent: Intent?): Map<String, String?>? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
        return mapOf("text" to text, "subject" to intent.getStringExtra(Intent.EXTRA_SUBJECT))
    }
}
