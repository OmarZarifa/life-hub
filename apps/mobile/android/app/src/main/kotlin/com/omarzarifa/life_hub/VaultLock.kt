package com.omarzarifa.life_hub

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Locks the Private Vault behind the device's biometrics (face/fingerprint) or
 * screen-lock PIN/pattern/password.
 */
class VaultLock(private val activity: FragmentActivity, messenger: BinaryMessenger) {
    companion object {
        const val REQUEST_VAULT_AUTH = 2003
    }

    private val channel = MethodChannel(messenger, "lifehub/vault")
    private var pendingResult: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "authenticate") {
                val title = call.argument<String>("title") ?: "Unlock Private Vault"
                val subtitle = call.argument<String>("subtitle") ?: ""
                authenticate(title, subtitle, result)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun finish(value: String) {
        val pending = pendingResult ?: return
        pendingResult = null
        pending.success(value)
    }

    private fun authenticate(title: String, subtitle: String, result: MethodChannel.Result) {
        pendingResult?.success("cancelled")
        pendingResult = result

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val authenticators = BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
                val status = BiometricManager.from(activity).canAuthenticate(authenticators)
                if (status != BiometricManager.BIOMETRIC_SUCCESS) {
                    finish("no_lock")
                    return
                }
                val prompt = createPrompt()
                val info = BiometricPrompt.PromptInfo.Builder()
                    .setTitle(title)
                    .setSubtitle(subtitle)
                    .setAllowedAuthenticators(authenticators)
                    .build()
                prompt.authenticate(info)
                return
            }

            val km = activity.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            if (km == null || !km.isDeviceSecure) {
                finish("no_lock")
                return
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val prompt = createPrompt()
                @Suppress("DEPRECATION")
                val info = BiometricPrompt.PromptInfo.Builder()
                    .setTitle(title)
                    .setSubtitle(subtitle)
                    .setDeviceCredentialAllowed(true)
                    .build()
                prompt.authenticate(info)
                return
            }

            @Suppress("DEPRECATION")
            val intent = km.createConfirmDeviceCredentialIntent(title, subtitle)
            if (intent == null) {
                finish("no_lock")
                return
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_VAULT_AUTH)
        } catch (_: Exception) {
            finish("cancelled")
        }
    }

    private fun createPrompt(): BiometricPrompt {
        val executor = ContextCompat.getMainExecutor(activity)
        return BiometricPrompt(
            activity,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    finish("ok")
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    finish("cancelled")
                }
            },
        )
    }

    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_VAULT_AUTH) return false
        finish(if (resultCode == Activity.RESULT_OK) "ok" else "cancelled")
        return true
    }

    fun close() {
        pendingResult?.success("cancelled")
        pendingResult = null
        channel.setMethodCallHandler(null)
    }
}
