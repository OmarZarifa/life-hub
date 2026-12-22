import 'entry.dart';
import 'topics.dart';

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

const _numberWords = {
  // Arabic (formal and Levantine), normalized spelling.
  'واحد': 1, 'واحده': 1,
  'اثنين': 2, 'اتنين': 2, 'اثنتين': 2,
  'ثلاث': 3, 'ثلاثه': 3, 'تلات': 3, 'تلاته': 3,
  'اربع': 4, 'اربعه': 4,
  'خمس': 5, 'خمسه': 5,
  'ست': 6, 'سته': 6,
  'سبع': 7, 'سبعه': 7,
  'ثمان': 8, 'ثماني': 8, 'ثمانيه': 8, 'تمان': 8, 'تمانيه': 8,
  'تسع': 9, 'تسعه': 9,
  'عشر': 10, 'عشره': 10,
  'حداشر': 11, 'احدعشر': 11,
  'تناشر': 12, 'اثناعشر': 12,
  'خمسطعش': 15, 'خمستعش': 15, 'خمسةعشر': 15,
  'عشرين': 20, 'ثلاثين': 30, 'تلاتين': 30,
  'اربعين': 40, 'خمسين': 50, 'ستين': 60,
  // English
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'fifteen': 15,
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50,
  // Swedish
  'en': 1, 'ett': 1, 'två': 2, 'tre': 3, 'fyra': 4, 'fem': 5, 'sex': 6,
  'sju': 7, 'åtta': 8, 'nio': 9, 'tio': 10, 'femton': 15, 'tjugo': 20,
  'trettio': 30, 'fyrtio': 40, 'femtio': 50,
};

String _asciiDigits(String text) => text.replaceAllMapped(
  RegExp('[٠-٩]'),
  (m) => (m[0]!.codeUnitAt(0) - 0x660).toString(),
);

int? _count(String word) => int.tryParse(word) ?? _numberWords[word];

/// A single explicit relative delay ("بعد عشر دقايق", "in 10 minutes",
/// "om 10 minuter"). Returns null for anything ambiguous or time-of-day based.
Duration? extractDelay(String text) {
  final plain = _asciiDigits(text);
  if (RegExp(r'\d+:\d+').hasMatch(plain)) return null;
  final t = normalize(
    plain.replaceAll('خمس و اربعين', '45').replaceAll('خمس واربعين', '45'),
  );
  if (RegExp(r'(?:^| )(?:قبل|بكره|بكرا|غدا|الساعه|tomorrow|imorgon)(?: |$)')
      .hasMatch(t)) {
    return null;
  }
  Duration? minutes(int count, int unitMinutes) {
    final total = count * unitMinutes;
    return total < 1 || total > 1440 ? null : Duration(minutes: total);
  }

  // Fixed phrases first.
  final fixed = <RegExp, int>{
    RegExp(r'بعد\s+ساعه\s+و?نص(?:ف)?(?: |$)'): 90,
    RegExp(r'بعد\s+(?:نص|نصف)\s+ساعه'): 30,
    RegExp(r'بعد\s+ربع\s+ساعه'): 15,
    RegExp(r'بعد\s+ثلث\s+ساعه'): 20,
    RegExp(r'بعد\s+دقيقتين'): 2,
    RegExp(r'بعد\s+ساعتين'): 120,
    RegExp(r'\bin an hour and a half\b'): 90,
    RegExp(r'\bin (?:a )?half an hour\b|\bin half an hour\b'): 30,
    RegExp(r'\bin (?:a )?quarter of an hour\b|\bin a quarter hour\b'): 15,
    RegExp(r'\bom en halvtimme\b'): 30,
    RegExp(r'\bom en kvart\b'): 15,
  };
  for (final entry in fixed.entries) {
    final all = entry.key.allMatches(t).length;
    if (all == 1) return minutes(entry.value, 1);
    if (all > 1) return null;
  }
  // "<marker> [count] <unit>" in each language.
  final patterns = [
    RegExp(r'(?:^| )بعد\s+(?:(\S+)\s+)?(دقيقه|دقايق|دقائق|ساعه|ساعات)(?= |$)'),
    RegExp(r'\bin\s+(\S+)\s+(minutes?|mins?|hours?|hrs?)\b'),
    RegExp(r'\bom\s+(\S+)\s+(minuter|minut|timmar|timme)\b'),
  ];
  for (final pattern in patterns) {
    final found = pattern.allMatches(t).toList();
    if (found.isEmpty) continue;
    if (found.length > 1) return null;
    final m = found.single;
    final unit = m[2]!;
    final hours =
        unit.startsWith('س') || unit.startsWith('h') || unit.startsWith('t');
    final word = m[1];
    final count = word == null
        ? (const ['دقيقه', 'ساعه'].contains(unit) ? 1 : null)
        : _count(word);
    if (count == null) return null;
    return minutes(count, hours ? 60 : 1);
  }
  return null;
}

/// Resolve explicit delays against submission time. A single recording with
/// one item uses the whole sentence. With several items only an item that
/// carries its own delay is changed.
List<Entry> resolveDelay(List<Entry> items, String prompt, DateTime now) {
  if (items.length == 1) {
    final delay = extractDelay(prompt);
    if (delay == null) return items;
    return [items.single.revised(date: now.add(delay), dayOnly: false)];
  }
  return [
    for (final e in items)
      if (e.due == null && extractDelay(e.title) != null)
        e.revised(date: now.add(extractDelay(e.title)!), dayOnly: false)
      else
        e,
  ];
}

/// A tidy task title for the offline fallback: removes the leading reminder
/// and timing phrase ("ذكرني بعد عشر دقايق ...", "remind me in 10 minutes to ...").
String cleanFallbackTitle(String prompt) {
  var s = prompt.replaceAll(RegExp(r'[ً-ْ]'), '').trim();
  const unitAr = r'(?:دقيقتين|ساعتين|دقيقة|دقيقه|دقايق|دقائق|ساعة|ساعه|ساعات)';
  final steps = [
    RegExp(r'^(?:ذكرني|ذكرنى|ذكريني)\s+', caseSensitive: false),
    RegExp(
      '^(?:بعد\\s+(?:نص|نصف|ربع|ثلث)\\s+ساع[ةه]|بعد\\s+ساع[ةه]\\s+و?نص[ف]?|بعد\\s+(?:\\S+\\s+)?$unitAr)\\s*(?:ان\\s+|أن\\s+|إنو\\s+)?',
    ),
    RegExp(r'^كل\s+(?:ثلاث[ةه]?|تلات[ةه]?|تلت|٣|3)\s+(?:أشهر|اشهر|شهور)\s*'),
    RegExp(r'^كل\s+(?:شهر|أسبوع|اسبوع|يوم)\s*'),
    RegExp(r'^remind me\s+(?:to\s+)?', caseSensitive: false),
    RegExp(
      r'^in\s+\S+\s+(?:minutes?|mins?|hours?|hrs?)\s*(?:to\s+)?',
      caseSensitive: false,
    ),
    RegExp(r'^every\s+(?:three|3)\s+months\s*(?:to\s+)?', caseSensitive: false),
    RegExp(r'^påminn mig\s+', caseSensitive: false),
    RegExp(
      r'^om\s+\S+\s+(?:minuter|minut|timmar|timme)\s*(?:att\s+)?',
      caseSensitive: false,
    ),
  ];
  for (final step in steps) {
    s = s.replaceFirst(step, '');
  }
  s = s.trim();
  return s.length >= 2 ? s : prompt;
}
