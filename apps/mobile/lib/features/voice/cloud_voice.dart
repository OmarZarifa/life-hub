import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../l10n/generated/strings.dart';
import 'transcription.dart';

Future<Transcriber?> connectVoice(BuildContext context) {
  final s = Strings.of(context)!;
  String url = '', token = '';
  return showDialog<Transcriber>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        final server = VoiceServer.connect(url, token);
        return AlertDialog(
          title: Text(s.voiceCloud),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.voicePrivacy),
                TextField(
                  autocorrect: false,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    hintText: 'https://….workers.dev',
                  ),
                  onChanged: (v) => update(() => url = v.trim()),
                ),
                TextField(
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: s.token),
                  onChanged: (v) => update(() => token = v.trim()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: server == null ? null : () => Navigator.pop(c, server),
              child: Text(s.voiceCloud),
            ),
          ],
        );
      },
    ),
  );
}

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
