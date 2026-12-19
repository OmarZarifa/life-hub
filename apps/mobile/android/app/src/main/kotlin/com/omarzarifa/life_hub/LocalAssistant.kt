package com.omarzarifa.life_hub

import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*

class LocalAssistant(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "lifehub/assistant")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    init {
        channel.setMethodCallHandler { call, result ->
            scope.launch {
                try {
                    val model = Generation.getClient()
                    try {
                        when (call.method) {
                            "download" -> {
                                model.download().collect { }
                                result.success(model.checkStatus() == FeatureStatus.AVAILABLE)
                            }
                            "generate" -> {
                                when (model.checkStatus()) {
                                    FeatureStatus.AVAILABLE -> {
                                        val response = model.generateContent(call.arguments as String)
                                        result.success(response.candidates.firstOrNull()?.text)
                                    }
                                    FeatureStatus.DOWNLOADABLE -> result.error("download", null, null)
                                    else -> result.error("unavailable", null, null)
                                }
                            }
                            else -> result.notImplemented()
                        }
                    } finally {
                        model.close()
                    }
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) {
                    result.error("unavailable", null, null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        scope.cancel()
    }
}
