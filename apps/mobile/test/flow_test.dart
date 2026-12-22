import 'package:life_hub/features/assistant/nano.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_hub/app.dart';

void main() {
  testWidgets('review shopping, check off and remove', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Nano.channel, (call) async {
      expect(call.method, "generate");
      expect(call.arguments, contains("buy flour and milk"));
      return '{"items":[{"kind":"shopping","title":"flour"},{"kind":"shopping","title":"milk"}]}';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(Nano.channel, null));
    await tester.pumpWidget(LifeHubApp(saveLanguage: (_) async {}));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'buy flour and milk');
    await tester.tap(find.byTooltip('Review'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Save'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('milk'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, true);
    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('flour'), findsNothing);
    await tester.tap(find.byIcon(Icons.undo));
    await tester.pumpAndSettle();
    expect(find.text('flour'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, true);
    expect(find.byIcon(Icons.undo), findsNothing);
  });
}
