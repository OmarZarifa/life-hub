import 'entry.dart';

/// Validate the model output. Never infer intent from a vocabulary list.
List<Entry> parseSuggestions(Map<String, dynamic> data) {
  final items = data['items'];
  if (items is! List || items.isEmpty || items.length > 30) {
    throw const FormatException();
  }
  return items.map((item) {
    final title = item['title'] as String;
    if (title.trim().isEmpty) throw const FormatException();
    final raw = item['due'] as String?;
    final date = raw == null ? null : DateTime.tryParse(raw);
    final valid =
        date != null &&
        (raw!.length == 10 || raw.length == 16) &&
        date.year >= 1900 &&
        date.year <= 2200 &&
        date.toIso8601String().substring(0, raw.length) == raw;
    return Entry(
      title.trim(),
      Kind.values.byName(item['kind'] as String),
      due: valid ? date : null,
      dateOnly: valid && raw.length == 10,
    );
  }).toList();
}
