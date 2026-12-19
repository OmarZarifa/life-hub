import '../organizer/entry.dart';

Set<String> _terms(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where(
      (w) =>
          w.length >= 2 &&
          !const {
            'what',
            'my',
            'where',
            'the',
            'is',
            'did',
            'have',
            'i',
            'put',
            'do',
            'when',
            'are',
            'var',
            'vad',
            'mitt',
            'min',
            'har',
            'jag',
            'وين',
            'حطيت',
            'امتى',
            'شو',
            'عندي',
            'في',
            'عن',
            'لازم',
            'من',
            'على',
          }.contains(w),
    )
    .map((w) => w.replaceFirst(RegExp('^ال'), ''))
    .toSet();

List<Entry> recall(String question, List<Entry> entries) {
  final terms = _terms(question);
  final shopping = RegExp(
    'اشتري|أشتري|buy|shopping|köpa|handla',
    caseSensitive: false,
  ).hasMatch(question);
  final events = RegExp(
    'مواعيد|appointments|möten',
    caseSensitive: false,
  ).hasMatch(question);
  final ranked = <({int score, Entry entry})>[];
  for (final e in entries) {
    if ((shopping || events) && e.done) continue;
    final words = _terms(e.title);
    var score = terms
        .where(
          (term) => words.any(
            (w) => w == term || (term.length >= 3 && w.startsWith(term)),
          ),
        )
        .length;
    if (shopping && e.kind == Kind.shopping) score += 3;
    if (events && e.kind == Kind.event) score += 3;
    if (score > 0) ranked.add((score: score, entry: e));
  }
  ranked.sort((a, b) => b.score.compareTo(a.score));
  return ranked.take(12).map((r) => r.entry).toList();
}
