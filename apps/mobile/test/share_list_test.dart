import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/organizer.dart';
import 'package:life_hub/features/organizer/review.dart';
import 'package:life_hub/features/organizer/share_list.dart';
import 'package:life_hub/l10n/generated/strings.dart';
import 'package:material_ui/material_ui.dart';

Future<Strings> _strings(WidgetTester tester, Locale locale) async {
  late Strings s;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: Strings.localizationsDelegates,
      supportedLocales: Strings.supportedLocales,
      home: Builder(
        builder: (context) {
          s = Strings.of(context)!;
          return const SizedBox();
        },
      ),
    ),
  );
  return s;
}

void main() {
  testWidgets('formatShoppingList lists pending items first, then bought', (
    tester,
  ) async {
    final ar = await _strings(tester, const Locale('ar'));
    final en = await _strings(tester, const Locale('en'));
    final items = [
      Entry('milk', Kind.shopping),
      Entry('bread', Kind.shopping).toggle(),
      Entry('  ', Kind.shopping),
      Entry('eggs ', Kind.shopping),
    ];
    expect(formatShoppingList([], ar), '');
    expect(formatShoppingList([Entry(' ', Kind.shopping)], en), '');
    expect(
      formatShoppingList(items, en),
      '🛒 Shopping\n\n- milk\n- eggs\n✓ bread',
    );
    expect(formatShoppingList(items, ar), startsWith('🛒 المشتريات\n\n- milk'));
  });

  testWidgets('shopping category shares its list as text', (tester) async {
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ShareList.channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(ShareList.channel, null),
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
    await tester.tap(find.text('القوائم'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المشتريات'));
    await tester.pumpAndSettle();

    IconButton shareButton() => tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.share_outlined),
    );
    expect(shareButton().onPressed, isNull);

    for (final name in ['حليب', 'خبز']) {
      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(
              of: find.byType(Review),
              matching: find.byType(TextField),
            )
            .first,
        name,
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('حفظ'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(Checkbox).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.share_outlined));
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'shareText');
    final args = calls.single.arguments as Map;
    expect(args['subject'], 'المشتريات');
    final text = args['text'] as String;
    expect(text, startsWith('🛒 المشتريات'));
    expect(text, contains('- '));
    expect(text, contains('✓ '));
    expect(text, contains('حليب'));
    expect(text, contains('خبز'));

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المنزل'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.share_outlined), findsNothing);
  });
}
