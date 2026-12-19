import 'entry.dart';

/// Offline suggestions only. All dates remain editable before saving.
class Parser {
  static final _buy = RegExp(
    r'^(?:(?:بدي|لازم|اليوم|بكرا|بكرة|بكره|و|i need to|i must|jag måste|jag ska)\s*)*(?:[اأ]شتري|اشتري|جيب|buy|köp[a]?)\s+',
    caseSensitive: false,
  );
  static final _event = RegExp(
    r'موعد|اجتماع|appointment|meeting|möte|läkartid',
    caseSensitive: false,
  );
  static final _task = RegExp(
    r'لازم|اتصل|أتصل|ذكرني|call |remind|need to|måste|ring |ringa |påminn',
    caseSensitive: false,
  );
  static final _split = RegExp(
    r'(?:\s+|[،,]\s*)و?(?:بعدها|بعدين|من بعدها)\s+(?=(?:[اأ]شتري|لازم|بدي|عندي|[اأ]تصل|[اأ]روح))|(?:[.،,;\n]+\s*|\s+(?:and |och |و))(?=و?(?:بكرا|لازم|عندي|بدي|اتصل|موعد|call |i |meeting|appointment|jag |ring |möte|buy |köp))|\n+',
    caseSensitive: false,
  );
  List<Entry> parse(String text, DateTime now) {
    final result = <Entry>[];
    for (final raw in text.trim().split(_split)) {
      final part = raw.trim().replaceFirst(
        RegExp(r'^و(?=لازم|عندي|بدي|بكرا)'),
        '',
      );
      if (part.isEmpty) continue;
      if (_buy.hasMatch(part)) {
        final items = part
            .replaceFirst(_buy, '')
            .split(
              RegExp(
                r'\s*(?:[,،;]|\s+(?:and |och |و))\s*',
                caseSensitive: false,
              ),
            );
        for (final item in items) {
          if (item.trim().isNotEmpty) {
            result.add(Entry(item.trim(), Kind.shopping));
          }
        }
      } else {
        final kind = _event.hasMatch(part)
            ? Kind.event
            : _task.hasMatch(part)
            ? Kind.task
            : Kind.note;
        result.add(
          Entry(part, kind, due: kind == Kind.note ? null : _time(part, now)),
        );
      }
    }
    return result;
  }

  DateTime? _time(String text, DateTime now) {
    final t = text.toLowerCase().replaceAllMapped(
      RegExp('[٠-٩]'),
      (m) => (m[0]!.codeUnitAt(0) - 1632).toString(),
    );
    final tomorrow = RegExp('بكرا|بكرة|غدا|tomorrow|i morgon|imorgon')
        .hasMatch(t);
    if (!tomorrow && !RegExp('اليوم|today|idag|i dag').hasMatch(t)) return null;
    final m = RegExp(
      r'(?:الساعة|at |kl\.? |klockan )\s*(\d{1,2}|تسعة|تسعه)(?::(\d\d))?(?!\d)',
    ).firstMatch(t);
    if (m == null) return null;
    var h = int.tryParse(m[1]!) ?? 9;
    final min = int.parse(m[2] ?? '0');
    final pm = RegExp('المسا|مساء|العصر|pm|kväll').hasMatch(t);
    final am = RegExp(
      'الصبح|صباح|am|morgon(en)?'
      r'$',
    ).hasMatch(t.replaceAll('imorgon', '').replaceAll('i morgon', ''));
    if (h > 23 ||
        min > 59 ||
        (h >= 1 && h <= 12 && !pm && !am && m[2] == null) ||
        (pm && am)) {
      return null;
    }
    if (pm && h < 12) h += 12;
    if (am && h == 12) h = 0;
    return DateTime(now.year, now.month, now.day + (tomorrow ? 1 : 0), h, min);
  }
}
