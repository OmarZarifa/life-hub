import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'transcription.dart';

class CloudClip {
  final _device = AudioRecorder();
  File? _file;
  Future<void> start() async {
    if (!await _device.hasPermission()) throw const FileSystemException();
    final dir = await getTemporaryDirectory();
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

  Future<String> finish(Transcriber server) async {
    if (await _device.stop() == null) throw const FileSystemException();
    final file = _file!;
    final audio = await file.readAsBytes();
    await file.delete();
    _file = null;
    return server.transcribe(audio);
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
