import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:life_hub/features/assistant/session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final token = 's' * 40;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'one validated session restores both services and disconnect clears it',
    () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), '${Session.host}/session');
        expect(req.headers['Authorization'], 'Bearer $token');
        expect(req.body, isEmpty);
        expect(req.followRedirects, isFalse);
        return http.Response('{"connected":true}', 200);
      });
      await Session.connect(token, transport: client);
      final restored = (await Session.restore())!;
      expect(restored.assistant.endpoint.path, '/assistant');
      expect(restored.voice, isNotNull);
      await Session.disconnect();
      expect(await Session.restore(), isNull);
    },
  );
  test('no invalid token or API key is persisted', () async {
    expect(Session.accepts('gsk_$token'), isFalse);
    expect(Session.accepts('sk-$token'), isFalse);
    final client = MockClient((req) async => http.Response('{}', 401));
    await expectLater(
      Session.connect(token, transport: client),
      throwsA(isA<InvalidSession>()),
    );
    expect(await Session.restore(), isNull);
  });
}
