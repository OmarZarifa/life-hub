import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_hub/features/voice/capture.dart';
import 'package:life_hub/features/voice/recorder.dart';
import 'package:life_hub/l10n/generated/strings.dart';

class FakeRecorder implements Recorder {
  bool allowed = true;
  int saves = 0;
  int discarded = 0;
  @override
  Future<bool> start() async => allowed;
  @override
  Future<void> save() async {
    saves++;
  }

  @override
  Future<void> discard() async {
    discarded++;
  }

  @override
  Future<void> close() async {}
}

void main() {
  testWidgets('denied permission, retry, discard and save', (tester) async {
    final recorder = FakeRecorder()..allowed = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: Strings.localizationsDelegates,
        home: Scaffold(body: Capture(recorder: recorder)),
      ),
    );
    Future<void> tap(IconData icon) async {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
    }

    await tap(Icons.mic_rounded);
    expect(find.textContaining('Allow microphone'), findsOneWidget);
    recorder.allowed = true;
    await tap(Icons.mic_rounded);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('0:02'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(recorder.discarded, 1);
    expect(recorder.saves, 0);
    await tap(Icons.mic_rounded);
    await tap(Icons.stop_rounded);
    expect(recorder.saves, 1);
    expect(find.text('Saved on this device'), findsOneWidget);
  });
}
