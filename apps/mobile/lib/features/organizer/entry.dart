enum Kind { task, shopping, event, note }

class Entry {
  Entry(this.title, this.kind, {this.due, this.done = false, int? id})
    : id = id ?? _nextId();
  static int _counter = DateTime.now().millisecondsSinceEpoch % 2000000000;
  static int _nextId() => ++_counter;
  final int id;
  final String title;
  final Kind kind;
  final DateTime? due;
  final bool done;
  Entry toggle() => Entry(title, kind, id: id, due: due, done: !done);
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'due': due?.toIso8601String(),
    'done': done,
  };
  factory Entry.fromJson(Map<String, dynamic> data) => Entry(
    data['title'] as String,
    Kind.values.byName(data['kind'] as String),
    id: data['id'] as int,
    done: data['done'] as bool,
    due: DateTime.tryParse(data['due'] as String? ?? ''),
  );
}
