import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_hub/app.dart';

void main() {
  testWidgets('review shopping, check off and remove', (tester) async {
    await tester.pumpWidget(LifeHubApp(saveLanguage: (_) async {}));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'buy flour and milk');
    await tester.tap(find.byTooltip('Review'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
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
  });
}
