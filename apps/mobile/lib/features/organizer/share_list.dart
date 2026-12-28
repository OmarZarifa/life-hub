import 'package:flutter/services.dart';

import '../../l10n/generated/strings.dart';
import 'entry.dart';
import 'topics.dart';

/// Plain-text version of a shopping list, ready to paste into a chat or SMS.
/// Items still to buy come first; bought items follow with a check mark.
String formatShoppingList(List<Entry> items, Strings s) {
  final pending = [
    for (final e in items)
      if (!e.done && e.title.trim().isNotEmpty) '- ${e.title.trim()}',
  ];
  final bought = [
    for (final e in items)
      if (e.done && e.title.trim().isNotEmpty) '✓ ${e.title.trim()}',
  ];
  if (pending.isEmpty && bought.isEmpty) return '';
  return [topicName('shopping', s), '', ...pending, ...bought].join('\n');
}

/// Bridge to the platform share sheet (Android chooser / iOS activity sheet).
class ShareList {
  static const channel = MethodChannel('lifehub/share');

  /// Opens the share sheet. When it is unavailable the text is copied to the
  /// clipboard instead and `false` is returned.
  static Future<bool> shareText(String text, {String? subject}) async {
    if (text.trim().isEmpty) return false;
    try {
      final shared = await channel.invokeMethod<bool>('shareText', {
        'text': text,
        'subject': ?subject,
      });
      if (shared == true) return true;
    } catch (_) {
      // Fall through to the clipboard.
    }
    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }
}
