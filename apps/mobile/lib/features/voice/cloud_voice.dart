import 'dart:io';

import 'package:record/record.dart';

import 'outbox.dart';

class MicrophoneDenied implements Exception {}

class CloudClip {
  CloudClip(this.queue);
  final Outbox queue;
  final _device = AudioRecorder();
  File? _file;
  Future<void> start() async {
    if (!await _device.hasPermission()) throw MicrophoneDenied();
    final dir = queue.directory;
    final file = _file = File(
      '${dir.path}/voice-${DateTime.now().microsecondsSinceEpoch}.m4a',
    );
    await _device.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        numChannels: 1,
      ),
      path: file.path,
    );
  }

  Future<File> finish() async {
    if (await _device.stop() == null) throw const FileSystemException();
    final pending = await queue.enqueue(_file!);
    _file = null;
    return pending;
  }

  Future<void> close() async {
    try {
      await _device.dispose();
    } finally {
      final file = _file;
      if (file != null && await file.exists()) await file.delete();
    }
  }
}
