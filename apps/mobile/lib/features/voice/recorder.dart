import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

abstract interface class Recorder {
  Future<bool> start();
  Future<void> save();
  Future<void> discard();
  Future<void> close();
}

class DeviceRecorder implements Recorder {
  AudioRecorder? _device;

  @override
  Future<bool> start() async {
    final device = _device ??= AudioRecorder();
    if (!await device.hasPermission()) return false;
    final dir = await getApplicationDocumentsDirectory();
    final path =
        '${dir.path}/note-${DateTime.now().microsecondsSinceEpoch}.m4a';
    await device.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, numChannels: 1),
      path: path,
    );
    return true;
  }

  @override
  Future<void> save() async {
    final path = await _device?.stop();
    if (path == null || await File(path).length() == 0) {
      throw const FileSystemException('Empty recording');
    }
  }

  @override
  Future<void> discard() async {
    await _device?.cancel();
  }

  @override
  Future<void> close() async {
    await _device?.dispose();
  }
}
