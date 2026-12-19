import 'dart:convert';
import 'dart:io';

import 'entry.dart';

class Journal {
  Journal(this.directory);
  final Directory directory;
  File get file => File('${directory.path}/organizer-v1.json');
  Future<List<Entry>> read() async {
    if (!await file.exists()) return [];
    final rows = jsonDecode(await file.readAsString()) as List;
    return rows
        .map((row) => Entry.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> write(List<Entry> entries) async {
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(jsonEncode(entries), flush: true);
    await pending.rename(file.path);
  }
}
