package com.omarzarifa.life_hub

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

class AutoDictation(
    private val context: Context,
    messenger: BinaryMessenger,
    name: String = "lifehub/dictation",
) {
    private val channel = MethodChannel(messenger, name)
    private var recognizer: SpeechRecognizer? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        result.success(start())
                    } catch (_: Exception) {
                        clear()
                        result.success(false)
                    }
                }
                "stop" -> {
                    recognizer?.stopListening()
                    result.success(null)
                }
                "cancel" -> {
                    clear()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun start(): Boolean {
        if (Build.VERSION.SDK_INT < 34 || !SpeechRecognizer.isRecognitionAvailable(context)) return false
        clear()
        val engine = SpeechRecognizer.createSpeechRecognizer(context)
        recognizer = engine
        engine.setRecognitionListener(object : RecognitionListener {
            private fun deliver(bundle: Bundle?, complete: Boolean) {
                if (recognizer !== engine) return
                val value = bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                channel.invokeMethod(if (complete) "final" else "partial", value)
                if (complete) clear()
            }
            override fun onResults(results: Bundle?) = deliver(results, true)
            override fun onPartialResults(partialResults: Bundle?) = deliver(partialResults, false)
            override fun onError(error: Int) {
                if (recognizer !== engine) return
                clear()
                channel.invokeMethod("error", error)
            }
            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        engine.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_DETECTION, true)
            putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_SWITCH, RecognizerIntent.LANGUAGE_SWITCH_BALANCED)
        })
        return true
    }

    private fun clear() {
        val old = recognizer
        recognizer = null
        old?.destroy()
    }

    fun close() {
        clear()
        channel.setMethodCallHandler(null)
    }
}
