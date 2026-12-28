package com.omarzarifa.life_hub

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        const val ACTION_WIDGET_CAPTURE = "com.omarzarifa.life_hub.WIDGET_CAPTURE"
        const val EXTRA_WIDGET_CAPTURE = "captureKey"
    }

    private var assistant: LocalAssistant? = null
    private var speech: AutoDictation? = null
    // Separate recognizer channel for the assistant / search mic so it never
    // steals the capture screen's handler; same automatic language detection.
    private var askSpeech: AutoDictation? = null
    private var attachments: Attachments? = null
    private var vaultLock: VaultLock? = null
    private var widget: MethodChannel? = null
    private var share: MethodChannel? = null

    // Set when the activity was started by the home screen widget and Dart has not asked yet.
    private var pendingCapture: String? = null

    private fun captureKey(intent: Intent?): String? =
        if (intent?.action == ACTION_WIDGET_CAPTURE) {
            intent.getStringExtra(EXTRA_WIDGET_CAPTURE)
        } else {
            null
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingCapture = captureKey(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val key = captureKey(intent) ?: return
        // The app is already running: tell Dart right away.
        widget?.invokeMethod("capture", key)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (vaultLock?.onActivityResult(requestCode, resultCode) == true) return
        if (attachments?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        assistant = LocalAssistant(flutterEngine.dartExecutor.binaryMessenger)
        speech = AutoDictation(this, flutterEngine.dartExecutor.binaryMessenger)
        askSpeech = AutoDictation(this, flutterEngine.dartExecutor.binaryMessenger, "lifehub/dictation_ask")
        attachments = Attachments(this, flutterEngine.dartExecutor.binaryMessenger)
        vaultLock = VaultLock(this, flutterEngine.dartExecutor.binaryMessenger)
        widget = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifehub/widget").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "consumeCapture") {
                    val key = pendingCapture
                    pendingCapture = null
                    result.success(key)
                } else {
                    result.notImplemented()
                }
            }
        }
        share = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lifehub/share").also {
            it.setMethodCallHandler { call, result ->
                if (call.method != "shareText") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val text = call.argument<String>("text")
                val subject = call.argument<String>("subject")
                if (text.isNullOrBlank()) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                    if (!subject.isNullOrBlank()) putExtra(Intent.EXTRA_SUBJECT, subject)
                }
                startActivity(Intent.createChooser(send, subject))
                result.success(true)
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        assistant?.close()
        speech?.close()
        askSpeech?.close()
        attachments?.close()
        attachments = null
        vaultLock?.close()
        vaultLock = null
        widget?.setMethodCallHandler(null)
        widget = null
        share?.setMethodCallHandler(null)
        share = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
