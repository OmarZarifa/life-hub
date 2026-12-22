import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/attachments.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/journal.dart';
import 'package:life_hub/features/organizer/organizer.dart';
import 'package:life_hub/features/organizer/review.dart';
import 'package:life_hub/l10n/generated/strings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  const pdf = Attachment(
    name: 'passport.pdf',
    mime: 'application/pdf',
    path: 'content://media/external/file/42',
    size: 204800,
  );
  const photo = Attachment(
    name: 'receipt.jpg',
    mime: 'image/jpeg',
    path: 'content://media/external/file/43',
    size: 1572864,
  );

  test('Attachment metadata helpers and Entry preservation', () {
    expect(pdf.isPdf, isTrue);
    expect(pdf.isImage, isFalse);
    expect(photo.isPdf, isFalse);
    expect(photo.isImage, isTrue);
    expect(formatSize(pdf.size), '200 KB');
    expect(formatSize(photo.size), '1.5 MB');
    expect(formatSize(0), '');

    final entry = Entry(
      'جواز السفر',
      Kind.note,
      attachments: const [pdf, photo],
    );
    expect(entry.revised(title: 'جواز سفر جديد').attachments, [pdf, photo]);
    expect(entry.toggle().attachments, [pdf, photo]);
    expect(entry.remindAgain(DateTime(2026, 12, 20)).attachments, [pdf, photo]);

    final restored = Entry.fromJson(entry.toJson());
    expect(restored.attachments.length, 2);
    expect(restored.attachments.first.name, 'passport.pdf');
    expect(restored.attachments.last.mime, 'image/jpeg');

    final legacy = Entry.fromJson({
      'id': 99,
      'title': 'old',
      'kind': 'note',
      'done': false,
    });
    expect(legacy.attachments, isEmpty);
  });

  test('SQLite v4 persists attachments across launches', () async {
    final dir = await Directory.systemTemp.createTemp('lifehub_attach_');
    addTearDown(() => dir.delete(recursive: true));

    final entry = Entry('فاتورة الكهرباء', Kind.note, attachments: const [pdf]);
    final j1 = Journal(dir, factory: databaseFactoryFfi);
    await j1.apply([entry]);
    await j1.close();

    final j2 = Journal(dir, factory: databaseFactoryFfi);
    final rows = await j2.read();
    await j2.close();

    expect(rows.single.attachments.length, 1);
    expect(rows.single.attachments.single.name, 'passport.pdf');
    expect(
      rows.single.attachments.single.path,
      'content://media/external/file/42',
    );
  });

  testWidgets('Review attaches, displays, opens, and unlinks files', (
    tester,
  ) async {
    String? openedPath;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Attachments.channel, (call) async {
          if (call.method == 'pick') return pdf.toJson();
          if (call.method == 'open') {
            openedPath = (call.arguments as Map)['path'] as String?;
            return true;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(Attachments.channel, null),
    );

    List<Entry>? saved;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: Strings.localizationsDelegates,
        supportedLocales: Strings.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  saved = await Navigator.push<List<Entry>>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Review([Entry('عقد الإيجار', Kind.note)]),
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إرفاق PDF أو صورة'));
    await tester.pumpAndSettle();

    expect(find.text('passport.pdf'), findsOneWidget);
    expect(find.textContaining('Documents/LifeHub'), findsOneWidget);

    await tester.tap(find.text('passport.pdf'));
    await tester.pump();
    expect(openedPath, pdf.path);

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved?.single.attachments.single.name, 'passport.pdf');
  });

  test(
    'Attachments.capture and Attachments.delete call native channel',
    () async {
      final deleted = <String?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(Attachments.channel, (call) async {
            if (call.method == 'capture') return photo.toJson();
            if (call.method == 'delete') {
              deleted.add((call.arguments as Map)['path'] as String?);
              return true;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(Attachments.channel, null),
      );

      final captured = await Attachments.capture();
      expect(captured?.name, 'receipt.jpg');
      expect(await Attachments.delete(photo), isTrue);
      expect(deleted, [photo.path]);
    },
  );

  testWidgets(
    'Review camera button attaches photo and cleans up unsaved files',
    (tester) async {
      final deleted = <String?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(Attachments.channel, (call) async {
            if (call.method == 'capture') return photo.toJson();
            if (call.method == 'delete') {
              deleted.add((call.arguments as Map)['path'] as String?);
              return true;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(Attachments.channel, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.push<List<Entry>>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Review([Entry('فاتورة', Kind.note)]),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      expect(find.text('receipt.jpg'), findsOneWidget);

      // Removing the newly captured attachment deletes it right away.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('receipt.jpg'), findsNothing);
      expect(deleted, [photo.path]);

      // Capturing again and navigating back without saving also cleans up.
      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      expect(find.text('receipt.jpg'), findsOneWidget);

      Navigator.of(tester.element(find.byType(Review))).pop();
      await tester.pumpAndSettle();
      expect(deleted, [photo.path, photo.path]);
    },
  );

  testWidgets('Organizer trashes attachment on delete and restores on Undo', (
    tester,
  ) async {
    final trashed = <String?>[];
    final restored = <String?>[];
    final purged = <List<dynamic>>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(Attachments.channel, (call) async {
          if (call.method == 'pick') return pdf.toJson();
          if (call.method == 'trash') {
            final p = (call.arguments as Map)['path'] as String?;
            trashed.add(p);
            return '/cache/trash/passport.pdf';
          }
          if (call.method == 'restore') {
            final tp = (call.arguments as Map)['trashPath'] as String?;
            restored.add(tp);
            return const Attachment(
              name: 'passport.pdf',
              mime: 'application/pdf',
              path: 'content://media/external/file/99',
              size: 204800,
            ).toJson();
          }
          if (call.method == 'purgeTrash') {
            purged.add((call.arguments as Map)['paths'] as List<dynamic>);
            return true;
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(Attachments.channel, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: Strings.localizationsDelegates,
        supportedLocales: Strings.supportedLocales,
        home: const Organizer(journal: null),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'فاتورة الكهرباء');
    await tester.tap(find.text('حفظ يدوي'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إرفاق PDF أو صورة'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('حفظ'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    if (find.byIcon(Icons.delete_outline).evaluate().isEmpty) {
      if (find.text('الفواتير').evaluate().isNotEmpty) {
        await tester.tap(find.text('الفواتير'));
      } else {
        await tester.tap(find.text('أخرى'));
      }
      await tester.pumpAndSettle();
    }

    // Delete entry -> file is trashed immediately, Undo restores it back.
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(trashed, [pdf.path]);

    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(restored, ['/cache/trash/passport.pdf']);

    // Delete again -> SnackBar auto-dismisses, and unmount purges trash.
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect(trashed, [pdf.path, 'content://media/external/file/99']);
    expect(find.text('تم الحذف'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('تم الحذف'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(purged, [
      ['/cache/trash/passport.pdf'],
    ]);
  });
}
