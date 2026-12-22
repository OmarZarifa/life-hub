import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/assistant/memory.dart';
import 'package:life_hub/features/assistant/panel.dart';
import 'package:life_hub/features/organizer/commands.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/organizer.dart';
import 'package:life_hub/features/organizer/parser.dart';
import 'package:life_hub/features/organizer/schedule.dart';
import 'package:life_hub/features/organizer/today.dart';
import 'package:life_hub/features/organizer/topics.dart';
import 'package:life_hub/l10n/generated/strings.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // Sunday, 20 December 2026, 11:05
  final now = DateTime(2026, 12, 20, 11, 5);
  final doctor = Entry(
    'موعد عند الدكتور',
    Kind.event,
    due: DateTime(2026, 12, 21, 14, 30),
  );
  final milk = Entry('الحليب', Kind.shopping);
  final bread = Entry('خبز', Kind.shopping);
  final boughtBread = Entry('خبز', Kind.shopping, done: true);

  group('Postpone and edit commands', () {
    test('postpone doctor to Friday preserves time and id', () {
      final cmd = command('أجّل موعد الدكتور ليوم الجمعة', [doctor], now)!;
      expect(cmd.action, ActionType.move);
      final moved = cmd.apply(cmd.options.single);
      expect(moved.due, DateTime(2026, 12, 25, 14, 30));
      expect(moved.id, doctor.id);
    });

    test('postpone doctor to day after tomorrow', () {
      final cmd = command('أجّل موعد الدكتور لبعد بكرا', [doctor], now)!;
      final moved = cmd.apply(cmd.options.single);
      expect(moved.due, DateTime(2026, 12, 22, 14, 30));
    });

    test('postpone doctor to Friday at 3', () {
      final cmd = command('أجّل موعد الدكتور الجمعة الساعة 3', [doctor], now)!;
      final moved = cmd.apply(cmd.options.single);
      expect(moved.due, DateTime(2026, 12, 25, 15, 0));
    });

    test('postpone doctor to next week', () {
      final cmd = command('أجّل موعد الدكتور للأسبوع الجاي', [doctor], now)!;
      final moved = cmd.apply(cmd.options.single);
      expect(moved.due, DateTime(2026, 12, 27, 14, 30));
    });

    test('false-positive guards for oil change statements', () {
      final oilNote = Entry('غيّرت زيت السيارة', Kind.note);
      expect(command('غيّر زيت السيارة الأسبوع الجاي', [oilNote], now), isNull);
      expect(command('change car oil tomorrow', [oilNote], now), isNull);
    });
  });

  group('Delete commands', () {
    test('remove milk only from shopping', () {
      final cmd = command('شيل الحليب من قائمة المشتريات', [
        milk,
        Entry('الحليب', Kind.note),
      ], now)!;
      expect(cmd.action, ActionType.delete);
      expect(cmd.options.single, milk);
    });

    test('cancel doctor appointment', () {
      final cmd = command('الغي موعد الدكتور', [doctor, milk], now)!;
      expect(cmd.action, ActionType.delete);
      expect(cmd.options.single, doctor);
    });
  });

  group('Repeating reminders', () {
    test('quarterly repeat in formal and Levantine Arabic', () {
      for (final phrase in [
        'ذكّرني كل ثلاثة أشهر أفحص ضغط دواليب السيارة',
        'ذكرني كل تلات شهور أفحص ضغط دواليب السيارة',
      ]) {
        final item = repeating(
          [Entry('فحص ضغط دواليب السيارة', Kind.task)],
          phrase,
          now,
        ).single;
        expect(item.frequency, Frequency.quarterly, reason: phrase);
        expect(item.due, DateTime(2027, 3, 20, 11, 5), reason: phrase);
        final alerts = planAlerts([item], now);
        expect(alerts.length, greaterThanOrEqualTo(2));
        expect(alerts[1].at, DateTime(2027, 6, 20, 11, 5));
      }
    });
  });

  group('Relative delays and fallback title', () {
    test('Arabic, English and Swedish relative delays', () {
      final cases = <String, DateTime>{
        'ذكرني بعد عشر دقايق أشرب مي': DateTime(2026, 12, 20, 11, 15),
        'ذكرني بعد نص ساعة': DateTime(2026, 12, 20, 11, 35),
        'ذكرني بعد اربع دقايق': DateTime(2026, 12, 20, 11, 9),
        'ذكرني بعد ساعه': DateTime(2026, 12, 20, 12, 5),
        'remind me in 10 minutes to drink water': DateTime(
          2026,
          12,
          20,
          11,
          15,
        ),
        'påminn mig om 10 minuter att dricka vatten': DateTime(
          2026,
          12,
          20,
          11,
          15,
        ),
      };
      cases.forEach((prompt, expected) {
        final items = resolveDelay(
          [Entry(cleanFallbackTitle(prompt), Kind.task)],
          prompt,
          now,
        );
        expect(items.single.due, expected, reason: prompt);
      });
    });

    test('cleanFallbackTitle trims reminder phrasing', () {
      expect(cleanFallbackTitle('ذكرني بعد عشر دقايق أشرب مي'), 'أشرب مي');
      expect(
        cleanFallbackTitle('remind me in 10 minutes to drink water'),
        'drink water',
      );
    });
  });

  group('Smart memory, topics and recall', () {
    final oil = Entry(
      'غيّرت زيت السيارة اليوم على 125 ألف كيلومتر',
      Kind.note,
      due: DateTime(2026, 12, 20),
      dateOnly: true,
    );
    final passport = Entry('حطيت جواز السفر بالدرج الثاني', Kind.note);

    test('car oil categorized as car and recalled by Arabic variants', () {
      expect(detect(oil), 'car');
      expect(recall('إمتى آخر مرة غيّرت زيت السيارة؟', [oil, passport]), [oil]);
      expect(recall('متى بدلت زيت العربية؟', [oil, passport]), [oil]);
    });

    test('passport categorized as papers even when drawer is mentioned', () {
      expect(detect(passport), 'papers');
      expect(recall('وين حطيت جواز السفر؟', [oil, passport]), [passport]);
      expect(recall('وين جوازي؟', [oil, passport]), [passport]);
    });

    test('follow-up date question returns only day-after-tomorrow entries', () {
      final tomorrowEvent = Entry(
        'اجتماع العمل',
        Kind.event,
        due: DateTime(2026, 12, 21, 10),
      );
      final dayAfterEvent = Entry(
        'موعد الأسنان',
        Kind.event,
        due: DateTime(2026, 12, 22, 16),
      );
      final all = [tomorrowEvent, dayAfterEvent];
      final chat = Conversation();

      final first = chat.find('شو عندي بكرا؟', all, clock: now);
      expect(first.rows, [tomorrowEvent]);

      final second = chat.find('طيب وبعد بكرا؟', all, clock: now);
      expect(second.rows, [dayAfterEvent]);
    });

    test('next week appointments and remaining shopping items', () {
      final nextWeekEvent = Entry(
        'فحص السيارة',
        Kind.event,
        due: DateTime(2026, 12, 23, 9),
      );
      final laterEvent = Entry(
        'سفر',
        Kind.event,
        due: DateTime(2027, 1, 15, 9),
      );
      final foundNextWeek = recall('شو المواعيد اللي عندي الأسبوع الجاي؟', [
        nextWeekEvent,
        laterEvent,
        milk,
      ], clock: now);
      expect(foundNextWeek, [nextWeekEvent]);

      final pending = recall('شو ضايل عندي بقائمة المشتريات؟', [
        milk,
        bread,
        boughtBread,
        doctor,
      ], clock: now);
      expect(pending, containsAll([milk, bread]));
    });

    test('isQuestion detects Arabic, English and Swedish questions', () {
      expect(isQuestion('وين حطيت جواز السفر؟'), isTrue);
      expect(isQuestion('شو عندي بكرا؟'), isTrue);
      expect(isQuestion('what do I have tomorrow'), isTrue);
      expect(isQuestion('var är mitt pass'), isTrue);
      expect(isQuestion('ذكرني بعد عشر دقايق أشرب مي'), isFalse);
      expect(isQuestion('أجّل موعد الدكتور ليوم الجمعة'), isFalse);
      expect(isQuestion('شيل الحليب من قائمة المشتريات'), isFalse);
    });
  });

  group('UI widgets', () {
    testWidgets('Today shows upcoming 7 days and supports task toggle', (
      tester,
    ) async {
      final todayNow = DateTime.now();
      final todayTask = Entry(
        'شرب مي',
        Kind.task,
        due: DateTime(todayNow.year, todayNow.month, todayNow.day, 12),
      );
      final upcomingEvent = Entry(
        'موعد قادم',
        Kind.event,
        due: DateTime(todayNow.year, todayNow.month, todayNow.day + 3, 10),
      );
      Entry? toggled;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: Scaffold(
            body: Today(
              [todayTask, upcomingEvent],
              (_) {},
              () {},
              onToggle: (e) => toggled = e,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الأيام القادمة'), findsOneWidget);
      expect(find.text('موعد قادم'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(toggled?.id, todayTask.id);
    });

    testWidgets('Submitting a question routes to AssistantPanel', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: const Organizer(journal: null),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'وين جواز السفر؟');
      await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
      await tester.pumpAndSettle();

      expect(find.byType(AssistantPanel), findsOneWidget);
      expect(find.text('وين جواز السفر؟'), findsWidgets);
    });

    testWidgets('Category grid opens focused views with scoped filters', (
      tester,
    ) async {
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

      expect(find.text('كل التصنيفات'), findsOneWidget);
      expect(find.text('السيارة'), findsOneWidget);
      expect(find.text('الوثائق'), findsOneWidget);
      expect(find.text('المشتريات'), findsOneWidget);

      // Documents shows only note/task filters — never Shopping or Calendar chips.
      await tester.tap(find.text('الوثائق'));
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNWidgets(3)); // All, Tasks, Notes
      expect(find.widgetWithText(ChoiceChip, 'المشتريات'), findsNothing);
      expect(find.widgetWithText(ChoiceChip, 'المواعيد'), findsNothing);

      // Go back to grid and open Shopping — single kind, so zero filter chips.
      await tester.tap(find.byTooltip('رجوع'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('المشتريات'));
      await tester.tap(find.text('المشتريات'));
      await tester.pumpAndSettle();
      expect(find.byType(ChoiceChip), findsNothing);
    });
  });
}
