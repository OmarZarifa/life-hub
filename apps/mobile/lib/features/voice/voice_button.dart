import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../l10n/generated/strings.dart';
import '../organizer/labels.dart';
import 'transcription.dart';

class VoiceButton extends StatefulWidget {
  const VoiceButton(
    this.onWords, {
    super.key,
    this.enabled = true,
    this.server,
  });
  final ValueChanged<String> onWords;
  final bool enabled;
  final Transcriber? server;
  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  static const channel = MethodChannel('lifehub/dictation_ask');
  final speech = SpeechToText();
  AudioRecorder? recorder;
  File? tempFile;
  Timer? limit;
  bool active = false;
  bool sending = false;
  bool native = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      channel.setMethodCallHandler((call) async {
        if (!mounted || !active) return;
        if (call.method == 'error') {
          _fail(Strings.of(context)!.speechIssue);
          return;
        }
        final words = call.arguments as String?;
        if (words != null && words.isNotEmpty) {
          widget.onWords(words);
        }
        if (call.method == 'final') {
          setState(() => active = false);
        }
      });
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() => active = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _toggleCloud() async {
    if (sending) return;
    final s = Strings.of(context)!;
    if (active) {
      limit?.cancel();
      limit = null;
      final rec = recorder;
      final file = tempFile;
      recorder = null;
      tempFile = null;
      setState(() {
        active = false;
        sending = true;
      });
      try {
        final path = await rec?.stop();
        await rec?.dispose();
        final audioFile = path != null ? File(path) : file;
        if (audioFile == null || !await audioFile.exists()) {
          throw const FileSystemException();
        }
        final bytes = await audioFile.readAsBytes();
        final words = await widget.server!.transcribe(bytes);
        if (mounted && words.isNotEmpty) widget.onWords(words);
      } catch (error) {
        if (mounted) {
          _fail(
            error is VoiceUnauthorized
                ? s.invalidToken
                : error is VoiceQuota
                ? s.quota
                : s.voiceError,
          );
        }
      } finally {
        if (file != null && await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
        if (mounted) setState(() => sending = false);
      }
      return;
    }

    final rec = AudioRecorder();
    try {
      if (!await rec.hasPermission()) {
        await rec.dispose();
        if (mounted) _fail(s.mic);
        return;
      }
      final file = File(
        '${Directory.systemTemp.path}/ask-${DateTime.now().microsecondsSinceEpoch}.m4a',
      );
      recorder = rec;
      tempFile = file;
      if (!mounted) return;
      setState(() => active = true);
      await rec.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          numChannels: 1,
        ),
        path: file.path,
      );
      limit = Timer(
        const Duration(seconds: 60),
        () => unawaited(_toggleCloud()),
      );
    } catch (_) {
      recorder = null;
      tempFile = null;
      await rec.dispose();
      if (mounted) _fail(s.voiceError);
    }
  }

  Future<void> start() async {
    if (widget.server != null) {
      await _toggleCloud();
      return;
    }
    if (active) {
      if (native) {
        await channel.invokeMethod<void>('stop');
      } else {
        await speech.stop();
      }
      if (mounted) setState(() => active = false);
      return;
    }
    if (speech.isListening) return;
    final s = Strings.of(context)!;
    setState(() => active = true);
    try {
      if (!await speech.initialize()) throw StateError('speech');
      if (!mounted) return;
      native =
          Platform.isAndroid &&
          await channel.invokeMethod<bool>('start') == true;
      if (native || !mounted) return;
      final locales = await speech.locales();
      final lang = s.localeName.toLowerCase();
      final language = locales
          .where((l) => l.localeId.toLowerCase().startsWith(lang))
          .firstOrNull;
      if (!mounted) return;
      await speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: language?.localeId,
          listenFor: const Duration(seconds: 25),
        ),
        onResult: (r) {
          if (!mounted) return;
          if (r.recognizedWords.isNotEmpty) widget.onWords(r.recognizedWords);
          if (r.finalResult) setState(() => active = false);
        },
      );
      await Future<void>.delayed(const Duration(milliseconds: 700));
      while (mounted && active && speech.isListening) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
      if (mounted && active) setState(() => active = false);
    } catch (_) {
      if (mounted) _fail(s.speechIssue);
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) channel.setMethodCallHandler(null);
    limit?.cancel();
    final rec = recorder;
    recorder = null;
    if (rec != null) unawaited(rec.dispose());
    final file = tempFile;
    tempFile = null;
    if (file != null && file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    if (active && widget.server == null) {
      if (native) {
        unawaited(channel.invokeMethod<void>('cancel'));
      } else {
        unawaited(speech.cancel());
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (sending) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return IconButton(
      tooltip: Strings.of(context)!
          .label('إملاء صوتي', 'Voice input', 'Röstinmatning'),
      icon: Icon(
        active ? Icons.stop_circle : Icons.mic_none_rounded,
        color: active ? Colors.red : null,
      ),
      onPressed: widget.enabled ? start : null,
    );
  }
}
