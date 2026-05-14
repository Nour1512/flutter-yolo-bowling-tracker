package com.example.rc_bowling

import android.content.Intent
import android.net.Uri
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Change FlutterActivity to FlutterFragmentActivity
class MainActivity : FlutterFragmentActivity() {

    private val CHANNEL = "com.example.rc_bowling/video"
    private var pendingResult: MethodChannel.Result? = null

    // Explicitly defining the type ActivityResultLauncher<String> solves the "Cannot infer type" error
    private val pickVideoLauncher: ActivityResultLauncher<String> = registerForActivityResult(
        ActivityResultContracts.GetContent()
    ) { uri: Uri? ->
        if (uri != null) {
            pendingResult?.success(uri.toString())
        } else {
            pendingResult?.error("CANCELLED", "No video selected", null)
        }
        pendingResult = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickVideo" -> {
                        pendingResult = result
                        pickVideoLauncher.launch("video/*")
                    }
                    else -> result.notImplemented()
                }
            }
    }
}