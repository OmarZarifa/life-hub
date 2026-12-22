import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/organizer/attachments.dart';
import 'package:life_hub/features/organizer/organizer.dart';
import 'package:life_hub/features/organizer/vault_lock.dart';
import 'package:life_hub/l10n/generated/strings.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Private Vault enforces biometric lock, stores private photos, and hides from search',
    (tester) async {
      var authResult = 'cancelled';
      bool? capturedPrivate;

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(VaultLock.channel, (call) async {
        if (call.method == 'authenticate') return authResult;
        return null;
      });
      messenger.setMockMethodCallHandler(Attachments.channel, (call) async {
        if (call.method == 'capture') {
          capturedPrivate = (call.arguments as Map)['private'] as bool?;
          return const Attachment(
            name: 'keys_location.jpg',
            mime: 'image/jpeg',
            path: 'file:///data/user/0/com.omarzarifa.life_hub/files/vault_files/keys_location.jpg',
            size: 102400,
          ).toJson();
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(VaultLock.channel, null);
        messenger.setMockMethodCallHandler(Attachments.channel, null);
      });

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

      // 1. Cancelled authentication keeps Vault locked.
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الخزنة'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline), findsNothing);

      // 2. Device without screen lock shows guidance snackbar.
      authResult = 'no_lock';
      await tester.tap(find.text('الخزنة'));
      await tester.pumpAndSettle();
      expect(
        find.text('فعّل قفل الشاشة أو البصمة من إعدادات الهاتف أولاً'),
        findsOneWidget,
      );

      // 3. Successful biometric auth opens Vault.
      authResult = 'ok';
      await tester.tap(find.text('الخزنة'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      // 4. Add a private item with a camera photo inside Vault.
      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'مفاتيح الخزنة');
      await tester.tap(find.byIcon(Icons.photo_camera_outlined));
      await tester.pumpAndSettle();
      expect(capturedPrivate, isTrue);
      expect(find.textContaining('الخزنة الخاصة'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('حفظ'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('مفاتيح الخزنة'), findsOneWidget);

      // 5. Global search does NOT leak Vault entries.
      await tester.enterText(find.byType(TextField).first, 'مفاتيح');
      await tester.pumpAndSettle();
      expect(find.text('مفاتيح الخزنة'), findsNothing);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();

      // 6. Backgrounding the app automatically re-locks the Vault.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.text('مفاتيح الخزنة'), findsNothing);
    },
  );
}
