import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/parser.dart';

void main() {
  test('accepts a calendar day from AI without adding midnight', () {
    final item = parseSuggestions({
      'items': [
        {'kind': 'event', 'title': 'موعد', 'due': '2026-12-21'},
      ],
    }).single;
    expect(item.dateOnly, isTrue);
    expect(item.reminderAt, isNull);
  });
  test('invalid calendar values never become reminders', () {
    final item = parseSuggestions({
      'items': [
        {'kind': 'event', 'title': 'Dentist', 'due': '2027-02-31T12:00'},
      ],
    }).single;
    expect(item.due, isNull);
    expect(() => parseSuggestions({'items': []}), throwsFormatException);
  });

  test('Arabic delay in a single task is relative to submission', () {
    final items = parseSuggestions({
      'items': [
        {'kind': 'task', 'title': 'أصلي'},
      ],
    });
    final now = DateTime(2026, 12, 20, 11, 5);
    for (final phrase in [
      'ذكرني بعد عشر دقائق أقوم أصلي اليوم',
      'بعد ١٠ دقايق',
      'بعد 10 دقائق',
    ]) {
      expect(
        resolveDelay(items, phrase, now).single.reminderAt,
        DateTime(2026, 12, 20, 11, 15),
      );
    }
    expect(
      resolveDelay(
        items,
        'بعد ساعة',
        DateTime(2026, 12, 20, 23, 45),
      ).single.reminderAt,
      DateTime(2026, 12, 21, 0, 45),
    );
    expect(resolveDelay(items, 'بعد الصلاة', now).single.reminderAt, isNull);
    expect(
      resolveDelay([...items, ...items], 'بعد عشر دقائق', now).first.reminderAt,
      isNull,
    );
  });
}
