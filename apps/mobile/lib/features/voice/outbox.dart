import 'dart:io';

import 'transcription.dart';

/// Only completed cloud dictations are eligible. Never upload ordinary recordings.
class Outbox {
  Outbox(this.directory);
  final Directory directory;
  Future<List<File>> read() async {
    final files = await directory
        .list(followLinks: false)
        .where(
          (f) => f is File && RegExp(r'/pending-\d+\.m4a$').hasMatch(f.path),
        )
        .cast<File>()
        .toList();
    return files..sort((a, b) => a.path.compareTo(b.path));
  }

  Future<File> enqueue(File recording) async {
    if (await recording.length() == 0) throw const FileSystemException();
    return recording.rename(
      '${directory.path}/pending-${DateTime.now().microsecondsSinceEpoch}.m4a',
    );
  }

  Future<void> send(
    File file,
    Transcriber server,
    bool Function(String) accept,
  ) async {
    final words = await server.transcribe(await file.readAsBytes());
    if (words.trim().isEmpty) throw const FormatException();
    if (accept(words)) await file.delete();
  }
}
