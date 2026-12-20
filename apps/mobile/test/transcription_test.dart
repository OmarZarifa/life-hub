import 'package:flutter_test/flutter_test.dart';
import 'package:life_hub/features/voice/transcription.dart';

void main() {
  const host = 'https://voice.example.org';
  final session = 'a' * 40;
  test('only connect to the voice endpoint over HTTPS', () {
    expect(
      VoiceServer.connect(host, session)?.endpoint.toString(),
      '$host/transcribe',
    );
    for (final url in [
      'http://example.org',
      '$host/assistant',
      '$host?token=bad',
      'https://a@b.org',
    ]) {
      expect(VoiceServer.connect(url, session), isNull);
    }
  });
  test('reject short tokens and provider keys', () {
    for (final value in ['x', 'gsk_$session', 'sk-$session']) {
      expect(VoiceServer.connect(host, value), isNull);
    }
  });
}
