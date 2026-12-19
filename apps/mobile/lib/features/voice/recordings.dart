import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../organizer/review.dart';
import 'capture.dart';

class Recordings extends StatefulWidget {
  const Recordings(this.directory, {super.key});
  final Directory directory;
  @override
  State<Recordings> createState() => _RecordingsState();
}

class _RecordingsState extends State<Recordings> {
  final player = AudioPlayer();
  String? playing;
  late Future<List<File>> files = read();
  Future<List<File>> read() async {
    final list = await widget.directory
        .list()
        .where((e) => e is File && RegExp(r'/note-\d+\.m4a$').hasMatch(e.path))
        .cast<File>()
        .toList();
    return list..sort((a, b) => b.path.compareTo(a.path));
  }

  Future<void> stop() async {
    await player.stop();
    if (mounted) setState(() => playing = null);
  }

  Future<void> play(File file) async {
    try {
      final current = playing;
      await stop();
      if (current == file.path || !mounted) return;
      setState(() => playing = file.path);
      await player.setFilePath(file.path);
      if (mounted && playing == file.path) await player.play();
      if (mounted && playing == file.path) setState(() => playing = null);
    } on Exception {
      if (mounted) {
        setState(() => playing = null);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(Strings.of(context)!.error)));
      }
    }
  }

  Future<void> remove(File file) async {
    final s = Strings.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.removeConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.remove),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await stop();
      await file.delete();
      if (mounted) setState(() => files = read());
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.error)));
      }
    }
  }

  @override
  void dispose() {
    unawaited(player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.audio)),
      floatingActionButton: FloatingActionButton.extended(
        label: Text(s.start),
        icon: const Icon(Icons.mic),
        onPressed: () async {
          await stop();
          if (!context.mounted) return;
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(s.audio)),
                body: Capture(extra: Text(s.localOnly)),
              ),
            ),
          );
          if (mounted) setState(() => files = read());
        },
      ),
      body: FutureBuilder(
        future: files,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text(s.error));
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data!.isEmpty) return Center(child: Text(s.empty));
          return ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              for (final f in snapshot.data!)
                ListTile(
                  leading: IconButton(
                    tooltip: playing == f.path ? s.stopSpeech : s.play,
                    onPressed: () => play(f),
                    icon: Icon(
                      playing == f.path ? Icons.stop : Icons.play_arrow,
                    ),
                  ),
                  title: Text(
                    dateLabel(
                      context,
                      DateTime.fromMicrosecondsSinceEpoch(
                        int.parse(
                          f.uri.pathSegments.last
                              .split('-')
                              .last
                              .split('.')
                              .first,
                        ),
                      ),
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: s.remove,
                    onPressed: () => remove(f),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
