import 'attachments.dart';

enum Kind { task, shopping, event, note }

enum Frequency { once, daily, weekly, monthly, quarterly }

class Entry {
  Entry(
    this.title,
    this.kind, {
    this.due,
    this.dateOnly = false,
    this.done = false,
    this.frequency = Frequency.once,
    this.advance = 0,
    this.section,
    this.snooze,
    this.attachments = const [],
    int? id,
  }) : id = id ?? _nextId();
  static int _counter = DateTime.now().millisecondsSinceEpoch % 2000000000;
  static void reserve(int id) {
    if (id > _counter) _counter = id;
  }

  static int _nextId() => ++_counter;
  final int id;
  final String title;
  final Kind kind;
  final DateTime? due;
  final bool done;
  final Frequency frequency;
  final int advance;
  final String? section;
  final List<Attachment> attachments;
  Entry revised({
    String? title,
    DateTime? date,
    Frequency? repeat,
    bool? dayOnly,
    List<Attachment>? files,
  }) => Entry(
    title ?? this.title,
    kind,
    id: id,
    due: date ?? due,
    frequency: repeat ?? frequency,
    done: done,
    advance: advance,
    section: section,
    dateOnly: dayOnly ?? dateOnly,
    snooze: date == null ? snooze : null,
    attachments: files ?? attachments,
  );
  final DateTime? snooze;
  Entry remindAgain(DateTime now) => Entry(
    title,
    kind,
    id: id,
    due: due,
    dateOnly: dateOnly,
    done: done,
    frequency: frequency,
    advance: advance,
    section: section,
    attachments: attachments,
    snooze: now.add(const Duration(minutes: 10)),
  );

  /// Calendar arithmetic keeps local wall time across daylight saving changes.
  /// A monthly series on the 31st uses the last available day in short months.
  Iterable<DateTime> occurrences(DateTime after) sync* {
    final start = reminderAt;
    if (start == null) return;
    if (frequency == Frequency.once) {
      if (start.isAfter(after)) yield start;
      return;
    }
    final stride = frequency == Frequency.quarterly ? 3 : 1;
    final monthly =
        frequency == Frequency.monthly || frequency == Frequency.quarterly;
    final step = frequency == Frequency.weekly ? 7 : 1;
    final days = DateTime.utc(
      after.year,
      after.month,
      after.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    var index = monthly
        ? ((after.year - start.year) * 12 + after.month - start.month) ~/ stride
        : days ~/ step;
    if (index < 0) index = 0;
    while (true) {
      final month = start.month + (monthly ? index * stride : 0);
      final day = monthly
          ? start.day.clamp(1, DateTime(start.year, month + 1, 0).day)
          : start.day + index * step;
      final date = DateTime(
        start.year,
        month,
        day,
        start.hour,
        start.minute,
        start.second,
        start.millisecond,
        start.microsecond,
      );
      if (date.isAfter(after)) yield date;
      index++;
    }
  }

  final bool dateOnly;
  DateTime? get reminderAt => dateOnly || done ? null : due;
  Entry toggle() => Entry(
    title,
    kind,
    id: id,
    due: due,
    dateOnly: dateOnly,
    done: !done,
    frequency: frequency,
    advance: advance,
    section: section,
    attachments: attachments,
  );
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'due': dateOnly
        ? due?.toIso8601String().substring(0, 10)
        : due?.toIso8601String(),
    'dateOnly': dateOnly,
    'done': done,
    'frequency': frequency.name,
    'advance': advance,
    'section': section,
    'snooze': snooze?.toIso8601String(),
    if (attachments.isNotEmpty)
      'attachments': [for (final a in attachments) a.toJson()],
  };
  factory Entry.fromJson(Map<String, dynamic> data) => Entry(
    data['title'] as String,
    Kind.values.byName(data['kind'] as String),
    id: data['id'] as int,
    done: data['done'] as bool,
    section: data["section"] as String?,
    frequency: Frequency.values.byName(data['frequency'] as String? ?? 'once'),
    advance: data['advance'] as int? ?? 0,
    snooze: DateTime.tryParse(data['snooze'] as String? ?? ''),
    dateOnly: data["dateOnly"] == true,
    due: DateTime.tryParse(data['due'] as String? ?? ''),
    attachments: [
      for (final raw in (data['attachments'] as List? ?? const []))
        Attachment.fromJson(Map<String, dynamic>.from(raw as Map)),
    ],
  );
}
