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
    final items = data['items'] as List;
    if (items.isEmpty || items.length > 30) throw const FormatException();
    return items.map((item) {
      final raw = item['due'] as String?;
      final date = raw == null ? null : DateTime.tryParse(raw);
      final valid =
          date != null &&
          (raw!.length == 10 || raw.length == 16) &&
          date.year >= 1900 &&
          date.year <= 2200 &&
          date.toIso8601String().substring(0, raw.length) == raw;
      return Entry(
        item['title'] as String,
        Kind.values.byName(item['kind'] as String),
        due: valid ? date : null,
        dateOnly: valid && raw.length == 10,
      );
    }).toList();
  }

  Future<String> ask(String text, List<Entry> entries) async =>
      (await _send('ask', text, entries))['answer'] as String;
}
