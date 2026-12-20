import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

abstract interface class Transcriber {
  Future<String> transcribe(Uint8List audio);
}

class VoiceUnauthorized implements Exception {}

class VoiceQuota implements Exception {}

class VoiceServer implements Transcriber {
  VoiceServer._(this.endpoint, this._token);
  final Uri endpoint;
  final String _token;

  static VoiceServer? connect(String url, String token) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !['', '/', '/transcribe'].contains(uri.path) ||
        token.length < 32 ||
        token.startsWith('gsk_') ||
        token.startsWith('sk-')) {
      return null;
    }
    return VoiceServer._(uri.replace(path: '/transcribe'), token);
  }

  @override
  Future<String> transcribe(Uint8List audio) async {
    final request = http.Request('POST', endpoint)
      ..followRedirects = false
      ..headers.addAll({
        'Authorization': 'Bearer $_token',
        'Content-Type': 'audio/mp4',
      })
      ..bodyBytes = audio;
    final client = http.Client();
    try {
      final result = await client
          .send(request)
          .timeout(const Duration(seconds: 40));
      if (result.statusCode == 401) throw VoiceUnauthorized();
      if (result.statusCode == 429) throw VoiceQuota();
      if (result.statusCode != 200) throw const FormatException();
      final data = jsonDecode(
        await result.stream.bytesToString().timeout(const Duration(seconds: 5)),
      );
      if (data is! Map ||
          data['text'] is! String ||
          (data['text'] as String).trim().isEmpty) {
        throw const FormatException();
      }
      return (data['text'] as String).trim();
    } finally {
      client.close();
    }
  }
}
