import 'entry.dart';

typedef Alert = ({Entry entry, DateTime at, DateTime due});

/// Schedule one notification per occurrence, using device-local calendar dates.
/// Refill on launch, resume and edits without changing existing alarm IDs.
List<Alert> planAlerts(List<Entry> entries, DateTime now) {
  final plan = <Alert>[];
  for (final item in entries) {
    if (item.reminderAt == null) continue;
    final snooze = item.snooze;
    if (snooze != null && snooze.isAfter(now)) {
      plan.add((entry: item, at: snooze, due: item.due!));
    }
    for (final due in item.occurrences(now).take(32)) {
      final early = due.subtract(Duration(minutes: item.advance));
      if (!early.isAfter(now)) continue;
      final at = early;
      if (snooze != null && !at.isAfter(snooze)) continue;
      plan.add((entry: item, at: at, due: due));
    }
  }
  plan.sort((a, b) => a.at.compareTo(b.at));
  return plan;
}

String alertKey(Alert a) =>
    'lh6/${a.entry.id}/${a.at.millisecondsSinceEpoch}/${a.due.millisecondsSinceEpoch}';
