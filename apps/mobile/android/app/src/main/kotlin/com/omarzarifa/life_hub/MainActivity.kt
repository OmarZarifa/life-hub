package com.omarzarifa.life_hub

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var assistant: LocalAssistant? = null
    private var speech: AutoDictation? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        assistant = LocalAssistant(flutterEngine.dartExecutor.binaryMessenger)
        speech = AutoDictation(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        assistant?.close()
        speech?.close()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
