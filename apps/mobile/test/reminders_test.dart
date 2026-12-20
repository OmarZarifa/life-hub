import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/reminders.dart';

void main() {
  test('restore only missing future timed reminders', () {
    final now = DateTime(2026, 12, 20);
    final later = DateTime(2027, 1, 1, 9);
    final appointment = Entry('Embassy', Kind.event, due: later);
    final existing = Entry('School', Kind.task, due: later);
    final result = Reminders.missing(
      [
        appointment,
        existing,
        Entry('Done', Kind.task, due: later, done: true),
        Entry('Date only', Kind.task, due: later, dateOnly: true),
        Entry('Old', Kind.note, due: now),
        Entry('Milk', Kind.shopping),
      ],
      {existing.id},
      now,
    );
    expect(result, [appointment]);
  });
}
