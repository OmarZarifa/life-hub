import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../voice/transcription.dart';
import 'gateway.dart';

class InvalidSession implements Exception {}

class Session {
  static const host = 'https://lifehub-voice.omarzarifa.workers.dev';
  static const _key = 'lifehub.session.v1';
  static const _storage = FlutterSecureStorage();
  final String _token;
  Session._(this._token);

  late final Gateway assistant = Gateway(Uri.parse('$host/assistant'), _token);
  late final Transcriber voice = VoiceServer.connect(host, _token)!;

  static bool accepts(String token) =>
      RegExp(r'^[!-~]{32,512}$').hasMatch(token) &&
      !token.startsWith('gsk_') &&
      !token.startsWith('sk-');

  static Future<Session?> restore() async {
    final token = await _storage.read(key: _key);
    return token != null && accepts(token) ? Session._(token) : null;
  }

  static Future<Session> connect(String token, {http.Client? transport}) async {
    if (!accepts(token)) throw InvalidSession();
    final request = http.Request('POST', Uri.parse('$host/session'))
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $token';
    final client = transport ?? http.Client();
    try {
      final result = await client
          .send(request)
          .timeout(const Duration(seconds: 12));
      if (result.statusCode == 401) throw InvalidSession();
      if (result.statusCode != 200 ||
          jsonDecode(
                await result.stream.bytesToString().timeout(
                  const Duration(seconds: 5),
                ),
              )['connected'] !=
              true) {
        throw const FormatException();
      }
      await _storage.write(key: _key, value: token);
      return Session._(token);
    } finally {
      if (transport == null) client.close();
    }
  }

  static Future<void> disconnect() => _storage.delete(key: _key);
}
