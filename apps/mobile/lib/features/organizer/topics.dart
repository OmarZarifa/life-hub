import '../../l10n/generated/strings.dart';
import 'entry.dart';
import 'labels.dart';

String normalize(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll(RegExp('[ً-ْـ]'), '')
    .replaceAll('ة', 'ه')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

const groups = {
  'car': [
    '🚗 السيارة',
    '🚗 Car',
    '🚗 Bil',
    'سيار|زيت المحرك|زيت العرب|غيرت زيت|بدلت زيت|تغيير زيت|دواليب|اطار|بنزين|فرامل|ميكانيك|كراج|بنشر|تامين المركبه|car|tyre|tire|oil|brake|mechanic|besiktning|bensin|oil change|bil|däck',
  ],
  'papers': [
    '📄 الوثائق',
    '📄 Documents',
    '📄 Dokument',
    'جواز|اقامه|عقد|وثيق|هويه|بطاقه|رخصه|passport|residence|contract|license|dokument|avtal|passet|körkort',
  ],
  'home': [
    '🏠 المنزل',
    '🏠 Home',
    '🏠 Hem',
    'منزل|البيت|بيتي|بيتنا|مطبخ|تخزين|خزانه|درج|صيانه|سباكه|غساله|ثلاجه|مفتاح|مفاتيح|house|home|storage|kitchen|hemmet|kök|nyckel|nycklar|hem',
  ],
  'bills': [
    '💰 الفواتير',
    '💰 Bills',
    '💰 Räkningar',
    'فاتور|فواتير|اشتراك|استحقاق|ايجار|اجار|كهربا|انترنت|تامين|قسط|ضريب|bill|rent|subscription|electricity|internet|insurance|faktura|hyra|bredband|försäkring',
  ],
  'family': [
    '👪 العائلة',
    '👪 Family',
    '👪 Familj',
    'مدرس|عائله|ابني|بنتي|الاولاد|زوجتي|زوجي|school|family|daughter|son|skola|familj',
  ],
  'ideas': [
    '💡 الأفكار',
    '💡 Ideas',
    '💡 Idéer',
    'فكر|افكار|مشروع|idea|project|idé|projekt',
  ],
  'shopping': [
    '🛒 المشتريات',
    '🛒 Shopping',
    '🛒 Inköp',
    'مشتريات|تسوق|shopping|groceries|inköp',
  ],
  'calendar': [
    '📅 التقويم',
    '📅 Calendar',
    '📅 Kalender',
    'موعد|مقابله|تقويم|appointment|meeting|calendar|möte|kalender',
  ],
  'vault': ['🔐 الخزنة', '🔐 Vault', '🔐 Valv', ''],
};
String topicName(String key, Strings s) {
  final a = groups[key];
  if (a == null) return key;
  return s.label(a[0], a[1], a[2]);
}

/// Clean category title without the leading emoji (used inside icon tiles).
String topicTitle(String key, Strings s) {
  final full = topicName(key, s);
  final parts = full.split(' ');
  return groups.containsKey(key) && parts.length > 1
      ? parts.sublist(1).join(' ')
      : full;
}

/// Per-category visual tint and allowed entry kinds.
class TopicMeta {
  const TopicMeta({
    required this.colorValue,
    required this.defaultKind,
    required this.kinds,
  });

  final int colorValue;
  final Kind defaultKind;
  final List<Kind> kinds;
}

/// Returns the tint color, default new-item kind, and relevant filter kinds
/// for a built-in or custom category.
TopicMeta topicMeta(String key, {Iterable<Entry> items = const []}) =>
    switch (key) {
      'car' => const TopicMeta(
        colorValue: 0xFF0F766E,
        defaultKind: Kind.note,
        kinds: [Kind.note, Kind.task, Kind.event],
      ),
      'papers' => const TopicMeta(
        colorValue: 0xFF4338CA,
        defaultKind: Kind.note,
        kinds: [Kind.note, Kind.task],
      ),
      'home' => const TopicMeta(
        colorValue: 0xFFB45309,
        defaultKind: Kind.task,
        kinds: [Kind.task, Kind.note, Kind.event],
      ),
      'bills' => const TopicMeta(
        colorValue: 0xFF047857,
        defaultKind: Kind.task,
        kinds: [Kind.task, Kind.note, Kind.event],
      ),
      'family' => const TopicMeta(
        colorValue: 0xFFBE123C,
        defaultKind: Kind.event,
        kinds: [Kind.event, Kind.task, Kind.note],
      ),
      'ideas' => const TopicMeta(
        colorValue: 0xFF7E22CE,
        defaultKind: Kind.note,
        kinds: [Kind.note, Kind.task],
      ),
      'shopping' => const TopicMeta(
        colorValue: 0xFF0369A1,
        defaultKind: Kind.shopping,
        kinds: [Kind.shopping],
      ),
      'calendar' => const TopicMeta(
        colorValue: 0xFF086457,
        defaultKind: Kind.event,
        kinds: [Kind.event],
      ),
      'vault' => const TopicMeta(
        colorValue: 0xFF1E3A8A,
        defaultKind: Kind.note,
        kinds: [Kind.note],
      ),
      _ => TopicMeta(
        colorValue: 0xFF475569,
        defaultKind: Kind.note,
        kinds: [
          for (final k in Kind.values)
            if (items.any((e) => e.kind == k)) k,
        ],
      ),
    };

String? detect(Entry e) {
  if (e.section != null) return e.section;
  if (e.kind == Kind.shopping) return 'shopping';
  final t = normalize(e.title);
  for (final g in groups.entries) {
    if (g.value.last.isEmpty) continue;
    for (final term in g.value.last.split('|')) {
      if (RegExp('[ا-ي]').hasMatch(term)
          ? t.contains(term)
          : t.split(' ').contains(term) ||
                term.contains(' ') && t.contains(term)) {
        return g.key;
      }
    }
  }
  return e.kind == Kind.event ? 'calendar' : null;
}

Set<String> topicWords(String title) => normalize(title)
    .split(' ')
    .where(
      (w) =>
          w.length >= 4 &&
          !{
            'اليوم',
            'عندي',
            'بكرا',
            'تذكير',
            'شراء',
            'قائمه',
            'ذكرني',
            'لازم',
            'الخاص',
            'الخاصه',
            'الجديد',
            'about',
            'with',
            'from',
            'this',
            'that',
            'till',
            'الساعة',
            'الساعه',
          }.contains(w),
    )
    .toSet();

/// Group topics seen in at least three different titles, with manual overrides.
class Topics {
  final counts = <String, Set<String>>{};
  final custom = <String>{};
  Topics(List<Entry> rows) {
    for (final e in rows) {
      if (e.section != null && !groups.containsKey(e.section)) {
        custom.add(e.section!);
      }
      if (detect(e) != null) continue;
      for (final w in topicWords(e.title)) {
        (counts[w] ??= {}).add(normalize(e.title));
      }
    }
  }
  String? of(Entry e) {
    final fixed = detect(e);
    if (fixed != null) return fixed;
    final words = topicWords(e.title);
    for (final c in custom) {
      if (words.contains(normalize(c))) return c;
    }
    final found = words.where((w) => (counts[w]?.length ?? 0) >= 3).toList();
    found.sort((a, b) => counts[b]!.length.compareTo(counts[a]!.length));
    return found.firstOrNull;
  }
}
