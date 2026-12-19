import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_hub/features/organizer/entry.dart';
import 'package:life_hub/features/organizer/review.dart';
import 'package:life_hub/l10n/generated/strings.dart';

void main() {
  testWidgets('a date can be saved without a time or reminder', (tester) async {
    final day = DateTime(2026, 12, 21);
    final item = Entry('Visit', Kind.event, due: day, dateOnly: true);
    List<Entry>? saved;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: Strings.localizationsDelegates,
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async {
              saved = await Navigator.push<List<Entry>>(
                c,
                MaterialPageRoute(builder: (_) => Review([item])),
              );
            },
            child: const Text('Go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('Add time (optional)'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final entry = Entry.fromJson(saved!.single.toJson());
    expect(entry.due, day);
    expect(entry.reminderAt, isNull);
    expect(entry.toggle().toggle().dateOnly, isTrue);
    expect(Entry('Midnight', Kind.event, due: day).reminderAt, day);
  });
}
