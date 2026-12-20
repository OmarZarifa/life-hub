enum Kind { task, shopping, event, note }

class Entry {
  Entry(
    this.title,
    this.kind, {
    this.due,
    this.dateOnly = false,
    this.done = false,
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
  final bool dateOnly;
  DateTime? get reminderAt => dateOnly || done ? null : due;
  Entry toggle() =>
      Entry(title, kind, id: id, due: due, dateOnly: dateOnly, done: !done);
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'due': dateOnly
        ? due?.toIso8601String().substring(0, 10)
        : due?.toIso8601String(),
    'dateOnly': dateOnly,
    'done': done,
  };
  factory Entry.fromJson(Map<String, dynamic> data) => Entry(
    data['title'] as String,
    Kind.values.byName(data['kind'] as String),
    id: data['id'] as int,
    done: data['done'] as bool,
    dateOnly: data["dateOnly"] == true,
    due: DateTime.tryParse(data['due'] as String? ?? ''),
  );
}
