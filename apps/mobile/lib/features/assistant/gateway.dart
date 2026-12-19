import '../organizer/parser.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../organizer/entry.dart';

class Gateway {
  Gateway(this.endpoint, this._token);
  final Uri endpoint;
  final String _token;
  Future<Map<String, dynamic>> _send(
    String mode,
    String text, [
    List<Entry>? entries,
  ]) async {
    final request = http.Request('POST', endpoint)
      ..followRedirects = false
      ..headers.addAll({
        'Content-Type': 'application/json; charset=utf-8',
        'Authorization': 'Bearer $_token',
      })
      ..body = jsonEncode({
        'mode': mode,
        'text': text,
        'now': DateTime.now().toIso8601String(),
        if (entries != null) 'records': entries.take(12).toList(),
      });
    final client = http.Client();
    try {
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw const FormatException();
      return jsonDecode(
        await response.stream.bytesToString().timeout(
          const Duration(seconds: 10),
        ),
      ) as Map<String, dynamic>;
    } finally {
      client.close();
    }
  }

  Future<List<Entry>> extract(String text) async {
    final data = await _send('extract', text);
    return parseSuggestions(data);
  }

  Future<String> ask(String text, List<Entry> entries) async =>
      (await _send('ask', text, entries))['answer'] as String;
}
