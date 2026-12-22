import 'dart:ffi';

import 'package:sqlite3/open.dart' as sqlite;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/journal.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  if (Platform.isLinux) {
    sqlite.open.overrideFor(
      sqlite.OperatingSystem.linux,
      () => DynamicLibrary.open('libsqlite3.so.0'),
    );
  }
  late Directory dir;
  late Journal store;
  late File legacy;
  Journal open() => Journal(dir, factory: databaseFactoryFfiNoIsolate);
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    legacy = File('${dir.path}/organizer-v1.json');
    store = open();
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });
  test('SQLite preserves order, edits and deletion across launches', () async {
    expect(await store.read(), isEmpty);
    final first = Entry('طحين', Kind.shopping);
    final second = Entry('Bröd', Kind.shopping);
    await store.apply([first, second]);
    await store.apply([first.toggle()]);
    await store.close();
    store = open();
    final rows = await store.read();
    expect(rows.map((e) => e.title), ['طحين', 'Bröd']);
    expect(rows.first.done, isTrue);
    await store.apply([first], delete: true);
    expect((await store.read()).single.title, 'Bröd');
  });
  test(
    'imports legacy file once including date-only records and done flags',
    () async {
      final entry = Entry(
        'زيارة',
        Kind.event,
        due: DateTime(2027, 1, 1),
        dateOnly: true,
      );
      await legacy.writeAsString(
        jsonEncode([entry, Entry('Milk', Kind.shopping).toggle()]),
      );
      final rows = await store.read();
      expect(rows.first.toJson(), entry.toJson());
      expect(rows.last.done, isTrue);
      await store.apply(rows, delete: true);
      await store.close();
      store = open();
      expect(await store.read(), isEmpty);
    },
  );
  test(
    'malformed legacy data rolls back, retaining existing content',
    () async {
      await store.apply([Entry('keep', Kind.note)]);
      final entry = Entry('migrate', Kind.note);
      await legacy.writeAsString(jsonEncode([entry, {}]));
      await expectLater(store.read(), throwsA(anything));
      await legacy.writeAsString(jsonEncode([entry]));
      expect((await store.read()).map((e) => e.title), ['keep', 'migrate']);
    },
  );

  test(
    'upgrades a populated version 1 database and keeps custom sections',
    () async {
      final db = await databaseFactoryFfiNoIsolate.openDatabase(
        '${dir.path}/organizer.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE entries (id INTEGER PRIMARY KEY, title TEXT NOT NULL, kind TEXT NOT NULL, due TEXT, dateOnly INTEGER NOT NULL, done INTEGER NOT NULL, position INTEGER NOT NULL)',
            );
            await db.execute('CREATE TABLE imports (name TEXT PRIMARY KEY)');
            await db.execute(
              "INSERT INTO entries VALUES (13,'saved','task',NULL,0,0,1)",
            );
          },
        ),
      );
      await db.close();
      expect((await store.read()).single.title, 'saved');
      final e = Entry(
        'renew',
        Kind.task,
        section: 'work',
        due: DateTime(2027, 3, 8, 9),
        frequency: Frequency.quarterly,
        advance: 10,
      );
      await store.apply([e]);
      await store.close();
      store = open();
      expect((await store.read()).first.toJson(), e.toJson());
    },
  );
}
