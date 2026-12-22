import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'entry.dart';

class Journal {
  Journal(this.directory, {DatabaseFactory? factory})
    : _factory = factory ?? databaseFactory;
  final Directory directory;
  final DatabaseFactory _factory;
  Future<Database>? _opening;

  Future<Database> get _database => _opening ??= _factory.openDatabase(
    '${directory.path}/organizer.db',
    options: OpenDatabaseOptions(
      version: 4,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _addAlerts(db);
        if (oldVersion < 3) {
          await db.execute("ALTER TABLE entries ADD COLUMN section TEXT");
        }
        if (oldVersion < 4) {
          await db.execute("ALTER TABLE entries ADD COLUMN attachments TEXT");
        }
      },
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE entries (id INTEGER PRIMARY KEY, title TEXT NOT NULL, kind TEXT NOT NULL, due TEXT, dateOnly INTEGER NOT NULL, done INTEGER NOT NULL, position INTEGER NOT NULL, section TEXT, attachments TEXT)',
        );
        await _addAlerts(db);
        await db.execute('CREATE TABLE imports (name TEXT PRIMARY KEY)');
      },
    ),
  );

  Future<void> _addAlerts(Database db) async {
    await db.execute(
      "ALTER TABLE entries ADD COLUMN frequency TEXT NOT NULL DEFAULT 'once'",
    );
    await db.execute(
      'ALTER TABLE entries ADD COLUMN advance INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('ALTER TABLE entries ADD COLUMN snooze TEXT');
  }

  Map<String, Object?> _row(Entry item, int position) => {
    ...item.toJson(),
    'dateOnly': item.dateOnly ? 1 : 0,
    'done': item.done ? 1 : 0,
    'position': position,
    'attachments': item.attachments.isEmpty
        ? null
        : jsonEncode([for (final a in item.attachments) a.toJson()]),
  };

  Future<void> _migrate(Database db) async {
    const name = 'organizer-v1.json';
    final legacy = File('${directory.path}/$name');
    if (!await legacy.exists()) return;
    await db.transaction((tx) async {
      if ((await tx.query(
        'imports',
        where: 'name = ?',
        whereArgs: [name],
      )).isNotEmpty) {
        return;
      }
      final rows = jsonDecode(await legacy.readAsString()) as List;
      var position =
          Sqflite.firstIntValue(
            await tx.rawQuery('SELECT MAX(position) FROM entries'),
          ) ??
          -1;
      for (final raw in rows) {
        final entry = Entry.fromJson(raw as Map<String, dynamic>);
        await tx.insert('entries', _row(entry, ++position));
      }
      await tx.insert('imports', {'name': name});
    });
  }

  Future<List<Entry>> read() async {
    final db = await _database;
    await _migrate(db);
    final rows = await db.query('entries', orderBy: 'position ASC');
    for (final row in rows) {
      Entry.reserve(row['id'] as int);
    }
    return [
      for (final row in rows)
        Entry.fromJson({
          ...row,
          'done': row['done'] == 1,
          'dateOnly': row['dateOnly'] == 1,
          'attachments': row['attachments'] is String
              ? jsonDecode(row['attachments'] as String)
              : const [],
        }),
    ];
  }

  Future<void> apply(List<Entry> changes, {bool delete = false}) async {
    final db = await _database;
    await db.transaction((tx) async {
      var index =
          (Sqflite.firstIntValue(
                await tx.rawQuery('SELECT MIN(position) FROM entries'),
              ) ??
              0) -
          changes.length;
      for (final entry in changes) {
        if (delete) {
          await tx.delete('entries', where: 'id = ?', whereArgs: [entry.id]);
        } else {
          await tx.insert(
            'entries',
            _row(entry, index++),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  Future<void> close() async => (await _opening)?.close();
}
