import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_hub/app.dart';

void main() {
  testWidgets(
    'uses English fallback and saves language changes with directionality',
    (tester) async {
      tester.platformDispatcher.localeTestValue = const Locale('fr');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      String saved = '';
      await tester.pumpWidget(
        LifeHubApp(
          saveLanguage: (v) async {
            saved = v;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('What’s on your mind?'), findsOneWidget);
      for (final entry in {
        'العربية': 'ar',
        'Svenska': 'sv',
        'English': 'en',
      }.entries) {
        await tester.tap(find.byIcon(Icons.language));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(saved, entry.value);
        expect(
          Directionality.of(tester.element(find.text('LifeHub'))),
          saved == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      }
    },
  );
}
