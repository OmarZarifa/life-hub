import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/commands.dart';
import 'package:life_hub/features/organizer/topics.dart';
import 'package:life_hub/features/organizer/schedule.dart';
import 'package:life_hub/features/assistant/memory.dart';
import 'package:life_hub/app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime(2026, 12, 20, 11, 5);
  final milk = Entry('الحليب', Kind.shopping);
  final doctor = Entry(
    'موعد عند الطبيب',
    Kind.event,
    due: DateTime(2026, 12, 22, 14, 30),
  );
  test('remove milk only from shopping', () {
    final r = command('شيل الحليب من قائمة المشتريات', [
      milk,
      Entry('الحليب', Kind.note),
    ], now)!;
    expect(r.action, ActionType.delete);
    expect(r.options.single, milk);
  });
  test('move doctor to Friday preserving clock and ID', () {
    final r = command('أجّل موعد الدكتور ليوم الجمعة', [doctor, milk], now)!;
    final changed = r.apply(r.options.single);
    expect(changed.due, DateTime(2026, 12, 25, 14, 30));
    expect(changed.id, doctor.id);
  });
  test('quarterly calendar series and February clamp', () {
    final item = repeating(
      [Entry('ضغط دواليب السيارة', Kind.task)],
      'ذكّرني كل ثلاثة أشهر أفحص ضغط دواليب السيارة',
      now,
    ).single;
    expect(item.frequency, Frequency.quarterly);
    expect(item.due, DateTime(2027, 3, 20, 11, 5));
    expect(planAlerts([item], now)[1].at, DateTime(2027, 6, 20, 11, 5));
    final jan = Entry(
      'x',
      Kind.event,
      due: DateTime(2027, 1, 31, 9),
      frequency: Frequency.monthly,
      advance: 60,
    );
    final plan = planAlerts([Entry.fromJson(jan.toJson())], now);
    expect(plan[1].at, DateTime(2027, 2, 28, 8));
    expect(plan[2].at, DateTime(2027, 3, 31, 8));
    expect(planAlerts([jan.toggle()], now), isEmpty);
  });
  test('snooze preserves original date', () {
    final delayed = doctor.remindAgain(now);
    expect(
      planAlerts([delayed], now).first.at,
      now.add(const Duration(minutes: 10)),
    );
    expect(delayed.due, doctor.due);
  });
  test('duplicates and follow-up in Arabic', () {
    expect(duplicate(milk, Entry('حليب', Kind.shopping)), isTrue);
    expect(duplicate(milk, Entry('2 حليب', Kind.shopping)), isFalse);
    final chat = Conversation();
    expect(chat.find('وين الدكتور؟', [doctor, milk]).rows.single, doctor);
    expect(chat.find('وأي ساعة؟', [doctor, milk]).rows.single, doctor);
  });
  test('custom and learned sections', () {
    final data = [
      for (final name in ['جري', 'حديد', 'سباحة'])
        Entry('رياضة $name', Kind.note),
    ];
    final t = Topics(data);
    expect(t.of(data.first), normalize('رياضة'));
    expect(detect(Entry('ضغط دواليب السيارة', Kind.task)), 'car');
    expect(detect(Entry('جواز السفر', Kind.note)), 'papers');
    expect(detect(Entry('المدرسة', Kind.task)), 'family');
    expect(
      detect(Entry('زيت السيارة', Kind.task, section: 'custom')),
      'custom',
    );
  });
  test('today includes repeat occurrences, not completed tasks', () {
    final e = Entry(
      'daily',
      Kind.task,
      due: DateTime(2026, 12, 1, 8),
      frequency: Frequency.daily,
    );
    expect(onDay(e, now)!.due, DateTime(2026, 12, 20, 8));
    expect(onDay(e.toggle(), now), isNull);
  });
  testWidgets('dark mode and daily summary', (t) async {
    await t.pumpWidget(LifeHubApp(saveLanguage: (_) async {}));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Switch theme'));
    await t.pumpAndSettle();
    expect(
      Theme.of(t.element(find.text('LifeHub'))).brightness,
      Brightness.dark,
    );
    await t.tap(find.text('Today'));
    await t.pumpAndSettle();
    expect(find.text('Your day'), findsOneWidget);
  });

  testWidgets('Arabic compact screen opens lists and summary', (t) async {
    t.view.physicalSize = const Size(360, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      LifeHubApp(initialLanguage: 'ar', saveLanguage: (_) async {}),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('القوائم'));
    await t.pumpAndSettle();
    expect(find.text('كل التصنيفات'), findsOneWidget);
    await t.tap(find.text('اليوم'));
    await t.pumpAndSettle();
    expect(find.text('ملخّص اليوم'), findsOneWidget);
  });
  test('rename an item without replacing its identity', () {
    final r = command('غيّر الحليب إلى حليب كامل الدسم', [milk], now)!;
    final edited = r.apply(r.options.single);
    expect(edited.id, milk.id);
    expect(edited.title, 'حليب كامل الدسم');
  });
}
