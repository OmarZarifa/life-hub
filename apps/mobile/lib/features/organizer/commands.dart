import 'entry.dart';
import 'parser.dart';
import 'topics.dart';
import '../assistant/memory.dart';

enum ActionType { delete, move, rename }

class EditRequest {
  final ActionType action;
  final List<Entry> options;
  final String? replacement;
  final DateTime? day;
  final Duration? delay;
  final ({int hour, int minute})? time;
  final DateTime? now;
  EditRequest(
    this.action,
    this.options, {
    this.replacement,
    this.day,
    this.delay,
    this.time,
    this.now,
  });
  Entry apply(Entry e) {
    final old = e.due;
    if (delay != null) {
      return e.revised(
        date: (old ?? now ?? DateTime.now()).add(delay!),
        dayOnly: false,
      );
    }
    if (day == null && time == null) return e.revised(title: replacement);
    final base = day ?? old ?? now ?? DateTime.now();
    return e.revised(
      date: DateTime(
        base.year,
        base.month,
        base.day,
        time?.hour ?? old?.hour ?? 0,
        time?.minute ?? old?.minute ?? 0,
      ),
      dayOnly: time == null && (old == null || e.dateOnly),
    );
  }
}

const _deleteVerbs =
    'شيل|احذف|امسح|ازل|الغي|شطب|اشطب|remove|delete|cancel|ta bort';
const _moveVerbs =
    'اجل|انقل|اخر(?=\\s+(?:موعد|التذكير|المهمه|مهمه))|خلي|حول|postpone|move|reschedule|flytta';
const _renameVerbs = 'غير|بدل|عدل|سمي|rename|change|byt';

final _nextWeek = RegExp(
  r'(?:ال|ل)?اسبوع\s+(?:اللي\s+)?(?:ال)?(?:جاي|جايه|قادم|قادمه)|next week|nästa vecka',
);

EditRequest? command(String input, List<Entry> entries, DateTime now) {
  final q = normalize(input);
  final verb = RegExp('^(?:$_deleteVerbs|$_moveVerbs|$_renameVerbs)\\s+')
      .firstMatch(q);
  if (verb == null) return null;
  final head = verb.group(0)!.trim();
  final remove = RegExp('^(?:$_deleteVerbs)\$').hasMatch(head);
  final rename = RegExp('^(?:$_renameVerbs)\$').hasMatch(head);
  final shopping = RegExp('مشتريات|تسوق|shopping|inköp').hasMatch(q);
  var target = q.substring(verb.end).replaceFirst(RegExp(r'^the '), '');
  Kind? scope;
  final suffix = RegExp(
    r'\s(?:من |from |från )?(?:قائمه |the )?(?:(المشتريات|مشتريات|التسوق|shopping list|inköpslistan)|(المهام|مهام|tasks)|(التقويم|calendar)|(الملاحظات|notes))$',
  ).firstMatch(target);
  if (suffix != null) {
    scope = suffix.group(1) != null
        ? Kind.shopping
        : suffix.group(2) != null
        ? Kind.task
        : suffix.group(3) != null
        ? Kind.event
        : Kind.note;
    target = target.substring(0, suffix.start);
  }
  DateTime? day;
  Duration? delay;
  ({int hour, int minute})? time;
  String? replacement;
  if (!remove) {
    final clock = RegExp(
      r'(?:^| )(?:الساعه|at|kl|klockan)\s+(\d{1,2})(?:\s+(\d{2}))?(?:\s+(صباحا|مساء|العصر|المساء|الظهر|ظهرا|بالليل|am|pm))?(?= |$)',
    ).firstMatch(target);
    if (clock != null) {
      var hour = int.parse(clock.group(1)!);
      final minute = int.tryParse(clock.group(2) ?? '') ?? 0;
      final marker = clock.group(3);
      final evening = const [
        'مساء',
        'المساء',
        'العصر',
        'بالليل',
        'pm',
      ].contains(marker);
      if (evening && hour < 12) hour += 12;
      if ((marker == 'الظهر' || marker == 'ظهرا') && hour < 6) hour += 12;
      if (marker == null && hour >= 1 && hour <= 6) hour += 12;
      if (hour < 24 && minute < 60) {
        time = (hour: hour, minute: minute);
        target = target.replaceFirst(clock.group(0)!, ' ').trim();
      }
    }
    final range = dateRange(target, now);
    if (range != null) {
      day = _nextWeek.hasMatch(target)
          ? DateTime(now.year, now.month, now.day + 7)
          : range.start;
      target = stripDates(target);
    } else if (!rename) {
      final trailing = RegExp(
        r'(?:^| )(?:(\S+) )?(دقيقتين|ساعتين|دقيقه|دقايق|دقائق|ساعه|ساعات)$',
      ).firstMatch(target);
      final english = RegExp(
        r'(?:^| )(?:by |for )?(\S+) (minutes?|mins?|hours?|hrs?)$',
      ).firstMatch(target);
      if (trailing != null) {
        delay = extractDelay('بعد ${trailing.group(0)!.trim()}');
        if (delay != null) target = target.substring(0, trailing.start).trim();
      } else if (english != null) {
        delay = extractDelay('in ${english.group(1)} ${english.group(2)}');
        if (delay != null) target = target.substring(0, english.start).trim();
      }
    }
    if (day == null && time == null && delay == null) {
      final parts = input.split(
        RegExp(r'\s+(?:إلى|الى|بـ|to|till)\s+', caseSensitive: false),
      );
      if (parts.length == 2) {
        target = normalize(parts.first).replaceFirst(head, '').trim();
        replacement = parts.last.trim();
      }
    }
    // An ordinary sentence such as "change the oil next week" is not an edit.
    if (day == null && time == null && delay == null && replacement == null) {
      return null;
    }
    if (rename &&
        replacement == null &&
        !RegExp(
          'موعد|وقت|تاريخ|تذكير|appointment|meeting|time|date|reminder|möte|tid',
        ).hasMatch(q)) {
      return null;
    }
  }
  final words = terms(target).map(concept).toSet();
  if (words.length > 1) words.remove('موعد');
  final options = entries.where((e) {
    if (e.done ||
        shopping && e.kind != Kind.shopping ||
        scope != null && e.kind != scope ||
        words.isEmpty) {
      return false;
    }
    final keys = terms(e.title).map(concept).toSet();
    if (e.kind == Kind.event) keys.add('موعد');
    return keys.containsAll(words) || normalize(e.title) == target;
  }).toList();
  return EditRequest(
    remove
        ? ActionType.delete
        : replacement == null
        ? ActionType.move
        : ActionType.rename,
    options,
    day: day,
    delay: delay,
    time: time,
    now: now,
    replacement: replacement,
  );
}

Frequency? _frequency(String text) {
  final q = normalize(text);
  if (RegExp(
    r'كل (?:ثلاثه?|تلاته?|تلت|٣|3) (?:اشهر|شهور)|كل ربع سنه|ربع سنوي|every (?:three|3) months|quarterly|var tredje månad',
  ).hasMatch(q)) {
    return Frequency.quarterly;
  }
  if (RegExp('شهريا|كل شهر|monthly|every month|varje månad').hasMatch(q)) {
    return Frequency.monthly;
  }
  if (RegExp('اسبوعيا|كل اسبوع|weekly|every week|varje vecka').hasMatch(q)) {
    return Frequency.weekly;
  }
  if (RegExp('يوميا|كل يوم|daily|every day|varje dag').hasMatch(q)) {
    return Frequency.daily;
  }
  return null;
}

Entry _repeat(Entry e, Frequency f, DateTime now) {
  var date = e.due;
  if (date == null || e.dateOnly) {
    final months = f == Frequency.monthly
        ? 1
        : f == Frequency.quarterly
        ? 3
        : 0;
    final day = months == 0
        ? now.day + (f == Frequency.daily ? 1 : 7)
        : now.day.clamp(1, DateTime(now.year, now.month + months + 1, 0).day);
    final proposed = date ?? DateTime(now.year, now.month + months, day);
    date = DateTime(
      proposed.year,
      proposed.month,
      proposed.day,
      now.hour,
      now.minute,
    );
  }
  return e.revised(date: date, dayOnly: false, repeat: f);
}

/// Turns a spoken series ("every three months ...") into a repeating entry.
/// With several items each title is checked on its own.
List<Entry> repeating(List<Entry> draft, String input, DateTime now) {
  if (draft.length == 1) {
    final f = _frequency(input);
    return f == null ? draft : [_repeat(draft.single, f, now)];
  }
  return [
    for (final e in draft)
      if (_frequency(e.title) case final f?) _repeat(e, f, now) else e,
  ];
}
