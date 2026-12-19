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
}
