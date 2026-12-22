import '../organizer/entry.dart';
import '../organizer/topics.dart';

/// Groups of equivalent words (normalized spelling). The first word is the
/// canonical concept. Arabic (formal and Levantine), English and Swedish.
const concepts = [
  'طبيب دكتور عياده مشفى مستشفى مشفي مستشفي اسنان doctor physician dentist clinic läkare tandläkare',
  'موعد مواعيد مقابله appointment appointments meeting möte möten',
  'سياره عربيه مركبه ميكانيك كراج بنشر فرامل بنزين car bil service brake mechanic besiktning bensin',
  'حليب milk mjölk',
  'اطار اطارات دواليب عجلات tire tyres tires däck',
  'ضغط هواء هوا pressure air lufttryck',
  'جواز passport pass',
  'اقامه هويه بطاقه رخصه id license körkort uppehållstillstånd',
  'منزل بيت home house hem',
  'طحين دقيق flour mjöl',
  'فاتوره فواتير bill bills faktura',
  'كهربا كهرباء electricity el',
  'ايجار اجار قسط انترنت نت rent internet hyra bredband',
  'مدرسه school skola',
  'زيت oil olja',
  'تامين insurance försäkring',
  'تغيير غيرت غير تبديل بدلت بدل change changed replace replaced byta bytte',
  'فحص افحص تشييك شيك check inspect kolla kontrollera',
  'ماء مي ميه مويه water vatten',
  'خبز عيش bread bröd',
  'بيض بيضه eggs egg ägg',
  'صلاه اصلي صلي pray prayer bön',
  'دواء دوا علاج حبوب medicine medication medicin',
  'مفتاح مفاتيح key keys nyckel nycklar',
  'درج خزانه دولاب رف شنطه حقيبه drawer cabinet closet bag låda skåp',
  'كيلومتر كلم km kilometer',
  'شراء اشتري مشتريات تسوق buy shopping groceries handla köpa',
];

final Map<String, String> _conceptIndex = () {
  final index = <String, String>{};
  for (final group in concepts) {
    final parts = group.split(' ');
    for (final part in parts) {
      index.putIfAbsent(part, () => parts.first);
    }
  }
  return index;
}();

/// Removes common Arabic prefixes: definite article, with and, so, with, like,
/// to (including "لل").
String stem(String w) =>
    w.replaceFirst(RegExp('^(?:لل|[وفبكل]?ال)(?=...)'), '');

const _stops = {
  'my',
  'where',
  'what',
  'do',
  'did',
  'when',
  'is',
  'the',
  'have',
  'in',
  'can',
  'jag',
  'min',
  'vad',
  'var',
  'är',
  'وين',
  'اين',
  'شو',
  'كان',
  'امتي',
  'امتى',
  'متى',
  'حطيت',
  'عندي',
  'في',
  'من',
  'لازم',
  'قائمه',
  'عن',
  'على',
  'هل',
  'بعد',
  'بدي',
  'يوم',
  'اليوم',
  'بكره',
  'بكرا',
  'غدا',
  'تبع',
  // Added in 0.8: question and time filler words.
  'اخر',
  'مره',
  'اللي',
  'يلي',
  'الي',
  'ايش',
  'طيب',
  'ضايل',
  'باقي',
  'موجود',
  'موجوده',
  'جاي',
  'جايه',
  'قادم',
  'قادمه',
  'اسبوع',
  'الاسبوع',
  'هالاسبوع',
  'هذا',
  'هذه',
  'هاد',
  'هاي',
  'هلق',
  'بعدين',
  'امس',
  'امبارح',
  'غد',
  'وينه',
  'وينها',
  'ايمتى',
  'ممكن',
  'عشان',
  'مشان',
  'بقائمه',
  'ليوم',
  'ساعه',
  'اي',
  'ايه',
  'قديش',
  'كم',
  'اثنين',
  'اتنين',
  'ثلاثاء',
  'اربعاء',
  'خميس',
  'جمعه',
  'سبت',
  'احد',
  'الى',
  'to',
  'till',
  'by',
  'at',
  'kl',
  'klockan',
  'should',
  'still',
  'left',
  'last',
  'time',
  'next',
  'week',
  'this',
  'yesterday',
  'tomorrow',
  'today',
  'tell',
  'me',
  'please',
  'on',
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
  'vilka',
  'vilken',
  'vilket',
  'kvar',
  'senast',
  'nästa',
  'vecka',
  'veckan',
  'denna',
  'igår',
  'imorgon',
  'idag',
  'övermorgon',
  'måndag',
  'tisdag',
  'onsdag',
  'torsdag',
  'fredag',
  'lördag',
  'söndag',
};

bool _isStop(String w) =>
    _stops.contains(w) ||
    (w.length > 2 && w.startsWith('و') && _stops.contains(w.substring(1)));

Set<String> terms(String text) => normalize(text)
    .split(' ')
    .map(stem)
    .map((w) {
      // An attached conjunction before a known word: "وحليب" -> "حليب".
      if (w.length > 3 && w.startsWith('و') && !_isStop(w)) {
        final rest = w.substring(1);
        if (_conceptIndex.containsKey(rest)) return rest;
      }
      return w;
    })
    .where((w) => w.length > 1 && !_isStop(w))
    .toSet();

String concept(String word) {
  final direct = _conceptIndex[word];
  if (direct != null) return direct;
  if (word.length >= 4) {
    // Possessives and feminine endings: سيارتي -> سياره, جوازي -> جواز.
    final bases = <String>[];
    if (word.length >= 5 && word.endsWith('ها')) {
      bases.add(word.substring(0, word.length - 2));
    }
    if (word.endsWith('ي') || word.endsWith('ك') || word.endsWith('ه')) {
      bases.add(word.substring(0, word.length - 1));
    }
    for (final base in [...bases]) {
      if (base.endsWith('ت')) {
        bases.add('${base.substring(0, base.length - 1)}ه');
      }
    }
    for (final base in bases) {
      final found = _conceptIndex[base];
      if (found != null) return found;
    }
  }
  return word;
}

bool duplicate(Entry a, Entry b) {
  if (a.kind != b.kind ||
      a.done ||
      a.id == b.id ||
      a.due != b.due ||
      a.dateOnly != b.dateOnly ||
      a.frequency != b.frequency) {
    return false;
  }
  String key(String s) =>
      normalize(s).split(' ').map(stem).map(concept).join(' ');
  return key(a.title) == key(b.title);
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

Entry? onDay(Entry e, DateTime day) {
  if (e.due == null || e.done) return null;
  final start = DateTime(day.year, day.month, day.day);
  final d = e.frequency == Frequency.once || e.dateOnly
      ? e.due!
      : e.occurrences(start.subtract(const Duration(microseconds: 1))).first;
  return sameDay(d, day) ? e.revised(date: d) : null;
}

/// The entry (or its next occurrence in range) when it falls on a calendar day
/// between [start] and [end], inclusive. Completed or undated entries are skipped.
Entry? inRange(Entry e, DateTime start, DateTime end) {
  if (e.due == null || e.done) return null;
  final first = DateTime(start.year, start.month, start.day);
  final last = DateTime(end.year, end.month, end.day);
  bool within(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return !day.isBefore(first) && !day.isAfter(last);
  }

  if (e.frequency == Frequency.once || e.dateOnly) {
    return within(e.due!) ? e : null;
  }
  final d = e
      .occurrences(first.subtract(const Duration(microseconds: 1)))
      .first;
  return within(d) ? e.revised(date: d) : null;
}

RegExp _phrase(String body) =>
    RegExp('(?:^|\\s)[ول]?(?:$body)(?=\\s|\$)', unicode: true);

// Order matters: "بعد بكرا" must be tested before "بكرا".
final _dayAfter = _phrase(
  r'بعد\s+(?:بكرا|بكره|غدا|غد)|day after tomorrow|i [oö]vermorgon|[oö]vermorgon',
);
final _tomorrow = _phrase(r'بكرا|بكره|غدا|tomorrow|imorgon|i morgon');
final _today = _phrase(r'اليوم|today|idag|i dag');
final _yesterday = _phrase(r'امس|امبارح|البارحه|yesterday|igår|i går');
final _nextWeek = _phrase(
  r'(?:ال|ل)?اسبوع\s+(?:اللي\s+)?(?:ال)?(?:جاي|جايه|قادم|قادمه)|next week|nästa vecka',
);
final _thisWeek = _phrase(
  r'هذا الاسبوع|هالاسبوع|هاد الاسبوع|الاسبوع هذا|this week|denna vecka|den här veckan',
);
final _weekdays =
    [
          '',
          r'(?:ال|ل)?اثنين|(?:ال|ل)?اتنين|monday|måndag',
          r'(?:ال|ل)?ثلاثاء|(?:ال|ل)?تلاتاء|tuesday|tisdag',
          r'(?:ال|ل)?اربعاء|wednesday|onsdag',
          r'(?:ال|ل)?خميس|thursday|torsdag',
          r'(?:ال|ل)?جمعه|friday|fredag',
          r'(?:ال|ل)?سبت|saturday|lördag',
          r'الاحد|يوم احد|sunday|söndag',
        ]
        .map((p) => p.isEmpty ? RegExp('x^') : _phrase('(?:ل?يوم\\s+)?(?:$p)'))
        .toList();

/// The calendar range a question refers to, or null when it has no date.
({DateTime start, DateTime end})? dateRange(String question, DateTime now) {
  final q = normalize(question);
  final today = DateTime(now.year, now.month, now.day);
  DateTime shift(int days) =>
      DateTime(today.year, today.month, today.day + days);
  ({DateTime start, DateTime end}) day(int days) =>
      (start: shift(days), end: shift(days));
  if (_dayAfter.hasMatch(q)) return day(2);
  if (_nextWeek.hasMatch(q)) {
    var toMonday = (8 - today.weekday) % 7;
    if (toMonday == 0) toMonday = 7;
    return (start: shift(toMonday), end: shift(toMonday + 6));
  }
  if (_thisWeek.hasMatch(q)) {
    return (start: today, end: shift(7 - today.weekday));
  }
  if (_tomorrow.hasMatch(q)) return day(1);
  if (_today.hasMatch(q)) return day(0);
  if (_yesterday.hasMatch(q)) return day(-1);
  for (var i = 1; i <= 7; i++) {
    if (_weekdays[i].hasMatch(q)) {
      var diff = (i - today.weekday + 7) % 7;
      if (diff == 0) diff = 7;
      return day(diff);
    }
  }
  return null;
}

/// The text with every date phrase removed.
String stripDates(String text) {
  var q = normalize(text);
  final patterns = [
    _dayAfter,
    _nextWeek,
    _thisWeek,
    _tomorrow,
    _today,
    _yesterday,
    ..._weekdays.skip(1),
  ];
  for (final pattern in patterns) {
    q = q.replaceAll(pattern, ' ');
  }
  return q.trim();
}

const _kindWords = {
  'شراء',
  'موعد',
  'مهام',
  'مهمه',
  'tasks',
  'task',
  'uppgifter',
  'تقويم',
  'calendar',
  'kalender',
};

Set<String> _specific(Set<String> words) => words
    .where((w) => !_kindWords.contains(w) && !_kindWords.contains(concept(w)))
    .toSet();

List<Entry> recall(
  String question,
  List<Entry> entries, {
  int limit = 12,
  DateTime? clock,
}) {
  final q = normalize(question);
  final words = terms(question);
  final conceptsWanted = words.map(concept).toSet();
  final specific = _specific(words);
  final shop = conceptsWanted.contains('شراء');
  final events =
      conceptsWanted.contains('موعد') ||
      RegExp('تقويم|calendar|kalender').hasMatch(q);
  final tasks = RegExp('مهام|tasks|uppgifter').hasMatch(q);
  final today = clock ?? DateTime.now();
  final range = dateRange(q, today);
  final data = <({int score, int order, Entry row})>[];
  for (final original in entries) {
    if ((shop || events || tasks) && original.done) continue;
    var e = original;
    if (range != null) {
      final shifted = inRange(original, range.start, range.end);
      if (shifted == null) continue;
      if ((events || tasks) &&
          !(events && shifted.kind == Kind.event) &&
          !(tasks && shifted.kind == Kind.task)) {
        continue;
      }
      e = shifted;
    }
    final raw = normalize(e.title);
    final keys = terms('${e.title} ${e.section ?? ""}');
    final conceptsHere = keys.map(concept).toSet();
    var score = q.isNotEmpty && raw.contains(q) ? 20 : 0;
    var hits = score > 0 ? 1 : 0;
    for (final w in words) {
      var gained = 0;
      if (keys.contains(w)) {
        gained = 5;
      } else if (conceptsHere.contains(concept(w))) {
        gained = 4;
      } else if (w.length >= 3 && keys.any((k) => k.startsWith(w))) {
        gained = 2;
      }
      score += gained;
      if (gained > 0 && specific.contains(w)) hits++;
    }
    // Words about a particular subject must match; kind and date words alone do not.
    if (specific.isNotEmpty && hits == 0) continue;
    if (range != null && e.kind == Kind.note && hits == 0) continue;
    if (shop && e.kind == Kind.shopping ||
        events && e.kind == Kind.event ||
        tasks && e.kind == Kind.task) {
      score += 3;
    }
    if (range != null) score++;
    if (score > 0) data.add((score: score, order: data.length, row: e));
  }
  if (range != null && specific.isEmpty) {
    data.sort((a, b) => a.row.due!.compareTo(b.row.due!));
  } else {
    data.sort(
      (a, b) => a.score == b.score
          ? a.order.compareTo(b.order)
          : b.score.compareTo(a.score),
    );
  }
  return data.take(limit).map((r) => r.row).toList();
}

final _followMarker = RegExp(
  r'^(?:و(?:اي|بعد|شو|كمان|ليش|امتى|امتي|متى|قديش|هل|ايش)|و |طيب|تمام|اوكي|ok|okay|قديش|امتى|امتي|ايمتى|شو وقت|الساعه|اي ساعه|متى|كم|بعد|when|where|how|and |what about|what time|och |när|vilken tid|hur )',
  unicode: true,
);
final _reference = RegExp('موعده|وقته|مكانه|what time|vilken tid');

int? _ordinal(String q) {
  if (RegExp('الثاني|the second|det andra').hasMatch(q)) return 1;
  if (RegExp('الاول|the first|det första').hasMatch(q)) return 0;
  if (RegExp('الثالث|the third|den tredje').hasMatch(q)) return 2;
  return null;
}

class Conversation {
  String previous = '';
  List<Entry> context = [];

  /// The latest few questions and the answers shown for them.
  final List<({String q, String? a})> history = [];

  void recordAnswer(String answer) {
    if (history.isEmpty) return;
    history[history.length - 1] = (q: history.last.q, a: answer);
  }

  ({String prompt, List<Entry> rows}) find(
    String question,
    List<Entry> entries, {
    DateTime? clock,
  }) {
    final q = normalize(question);
    final now = clock ?? DateTime.now();
    final range = dateRange(q, now);
    final words = terms(question);
    final specific = _specific(words);
    final marker = _followMarker.hasMatch(q);
    final refers = _reference.hasMatch(q);
    final ordinal = specific.isEmpty ? _ordinal(q) : null;
    final follow =
        context.isNotEmpty &&
        (marker || refers || ordinal != null || words.isEmpty);
    var found = recall(question, entries, clock: now);
    var continued = false;
    if (follow) {
      if (ordinal != null && ordinal < context.length) {
        found = [context[ordinal]];
        continued = true;
      } else if (range != null && words.isEmpty && previous.isNotEmpty) {
        // "and the day after tomorrow?" keeps the subject, changes the date.
        found = recall(
          '${stripDates(previous)} $question',
          entries,
          clock: now,
        );
        continued = true;
      } else if (refers || found.isEmpty) {
        found = context;
        continued = true;
      }
    }
    final turns = [
      for (final turn in history.skip(
        history.length > 2 ? history.length - 2 : 0,
      ))
        'Q: ${turn.q}${turn.a == null ? "" : "\nA: ${turn.a}"}',
    ];
    final prompt = continued
        ? 'Conversation so far:\n${turns.join("\n")}\nFollow-up: $question'
        : question;
    if (!continued) previous = question;
    context = found;
    history.add((q: question, a: null));
    if (history.length > 4) history.removeAt(0);
    return (prompt: prompt, rows: found);
  }
}

/// True for a question about saved information, false for statements and
/// edit or reminder commands.
bool isQuestion(String input) {
  final q = normalize(input);
  if (q.isEmpty) return false;
  if (RegExp(
    r'^(?:ذكرني|ذكرنى|تذكير|remind|påminn|paminn|شيل|احذف|امسح|ازل|الغي|اجل|انقل|اخر\s+(?:موعد|التذكير|المهمه)|غير|بدل|عدل|remove|delete|postpone|move|rename|cancel|ta bort)(?=\s|$)',
    unicode: true,
  ).hasMatch(q)) {
    return false;
  }
  final text = input.trim();
  if (text.endsWith('?') || text.endsWith('؟')) return true;
  return RegExp(
    r'^(?:وين|اين|شو|ايش|متى|امتى|امتي|ايمتى|قديش|كم|هل|في عندي|عندي شي|عندنا شي|what|where|when|which|who|how|do i have|is there|are there|vad|var|nar|när|har jag|vilka|vilken|vilket|hur)(?=\s|$)',
    unicode: true,
  ).hasMatch(q);
}
