import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/voice/outbox.dart';
import 'package:life_hub/features/voice/transcription.dart';

class FakeSpeech implements Transcriber {
  bool offline = true;
  @override
  Future<String> transcribe(Uint8List audio) async {
    if (offline) throw const SocketException('No network');
    return 'موعد';
  }
}

void main() {
  test(
    'retry survives restart and never selects an ordinary recording',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final saved = await File('${dir.path}/note-123.m4a')
          .writeAsString('private');
      final queue = Outbox(dir);
      final file = await queue.enqueue(
        await File('${dir.path}/clip.m4a').writeAsString('clip'),
      );
      final provider = FakeSpeech();
      await expectLater(
        queue.send(file, provider, (_) => true),
        throwsA(isA<SocketException>()),
      );
      final retry = Outbox(dir);
      expect((await retry.read()).single.path, file.path);
      provider.offline = false;
      await retry.send(file, provider, (_) => false);
      expect(await file.exists(), true);
      await retry.send(file, provider, (text) => text == 'موعد');
      expect(await retry.read(), isEmpty);
      expect(await saved.readAsString(), 'private');
    },
  );
}
