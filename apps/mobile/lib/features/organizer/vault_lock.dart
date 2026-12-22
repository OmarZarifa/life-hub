import 'package:flutter/services.dart';

enum VaultAuthResult { unlocked, cancelled, noLock }

/// Bridge to Android's BiometricPrompt / device credential screen lock.
class VaultLock {
  static const channel = MethodChannel('lifehub/vault');

  static Future<VaultAuthResult> authenticate({
    required String title,
    required String subtitle,
  }) async {
    try {
      final status = await channel.invokeMethod<String>('authenticate', {
        'title': title,
        'subtitle': subtitle,
      });
      return switch (status) {
        'ok' => VaultAuthResult.unlocked,
        'no_lock' => VaultAuthResult.noLock,
        _ => VaultAuthResult.cancelled,
      };
    } catch (_) {
      return VaultAuthResult.cancelled;
    }
  }
}
