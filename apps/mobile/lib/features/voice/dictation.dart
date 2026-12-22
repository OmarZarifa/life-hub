import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'cloud_voice.dart';
import 'outbox.dart';
import 'transcription.dart';
import '../../l10n/generated/strings.dart';

class Dictation extends StatefulWidget {
  const Dictation({
    super.key,
    required this.text,
    required this.submit,
    required this.busy,
    required this.server,
    required this.directory,
    required this.locked,
  });
  final Transcriber? server;
  final Directory? directory;
  final bool locked;
  final TextEditingController text;
  final VoidCallback submit;
  final ValueChanged<bool> busy;
  @override
  State<Dictation> createState() => DictationState();
}

class DictationState extends State<Dictation> {
  Transcriber? get server => widget.server;
  CloudClip? clip;
  Timer? limit;
  bool sending = false;
  late final AppLifecycleListener lifecycle;

  late final Outbox? queue = widget.directory == null
      ? null
      : Outbox(widget.directory!);
  List<File> pending = [];
  Future<void> refresh() async {
    try {
      final files = await queue?.read() ?? <File>[];
      if (mounted) setState(() => pending = files);
    } on FileSystemException {
      if (mounted) notify(Strings.of(context)!.error);
    }
  }

  void notify(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> removePending() async {
    final s = Strings.of(context)!;
    final file = pending.first;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.removeConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.remove),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await file.delete();
    } on FileSystemException {
      if (mounted) notify(s.error);
    }
    await refresh();
  }

  Future<void> upload(File file) async {
    final s = Strings.of(context)!;
    setState(() => sending = true);
    try {
      await queue!.send(file, server!, (words) {
        if (!mounted) return false;
        final prefix = widget.text.text.trim();
        widget.text.text = [if (prefix.isNotEmpty) prefix, words].join(' ');
        return true;
      });
    } catch (error) {
      if (mounted) {
        notify(
          error is VoiceQuota
              ? s.quota
              : error is VoiceUnauthorized
              ? s.invalidToken
              : s.queued,
        );
      }
    } finally {
      await refresh();
      if (mounted) {
        sending = false;
        setActive(false);
      }
    }
  }

  Future<void> toggleCloud({bool discard = false, bool pause = false}) async {
    if (starting || sending || queue == null) return;
    final s = Strings.of(context)!;
    final current = clip;
    starting = true;
    try {
      if (current == null) {
        final next = clip = CloudClip(queue!);
        setActive(true);
        await next.start();
        if (!mounted) return;
        limit = Timer(
          const Duration(minutes: 2),
          () => unawaited(toggleCloud()),
        );
        return;
      }
      limit?.cancel();
      if (!discard) {
        final file = await current.finish();
        if (!mounted) return;
        if (pause) {
          await refresh();
        } else {
          await upload(file);
        }
      }
    } catch (error) {
      if (mounted) notify(error is MicrophoneDenied ? s.mic : s.voiceError);
    } finally {
      if (current != null || limit == null) {
        final done = clip;
        clip = null;
        limit?.cancel();
        limit = null;
        try {
          await done?.close();
        } catch (_) {
          if (mounted) notify(s.error);
        }
        setActive(false);
      }
      starting = false;
    }
  }

  final speech = SpeechToText();
  bool active = false;
  bool starting = false;
  static const channel = MethodChannel('lifehub/dictation');
  bool native = false;
  @override
  void initState() {
    super.initState();
    if (queue != null) unawaited(refresh());
    lifecycle = AppLifecycleListener(
      onPause: () {
        if (clip != null && !sending) unawaited(toggleCloud(pause: true));
      },
    );
    if (Platform.isAndroid) {
      channel.setMethodCallHandler((call) async {
        if (!mounted || !active) return;
        if (call.method == 'error') {
          fail();
          return;
        }
        final words = call.arguments as String?;
        if (words != null && words.isNotEmpty) {
          widget.text.text = [if (before.isNotEmpty) before, words].join(' ');
        }
        if (call.method == 'final') setActive(false);
      });
    }
  }

  String before = '';
  void setActive(bool value) {
    if (!mounted) return;
    widget.busy(value);
    setState(() => active = value);
  }

  void fail() {
    if (!mounted) return;
    setActive(false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(Strings.of(context)!.speechIssue)));
  }

  Future<void> startWidgetCapture() async {
    if (!mounted || active || sending || starting || widget.locked) return;
    if (server == null) {
      await start();
    } else {
      await toggleCloud();
    }
  }

  Future<void> start() async {
    if (starting) return;
    if (active) {
      if (native) {
        await channel.invokeMethod<void>('stop');
        return;
      }
      await speech.stop();
      setActive(false);
      return;
    }
    starting = true;
    setActive(true);
    before = widget.text.text.trim();
    try {
      final available = await speech.initialize(
        onError: (_) => fail(),
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') setActive(false);
        },
      );
      if (!mounted) return;
      if (!available) {
        fail();
        return;
      }
      native =
          Platform.isAndroid &&
          await channel.invokeMethod<bool>('start') == true;
      if (native || !mounted) return;
      await speech.listen(
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          cancelOnError: true,
        ),
        onResult: (result) {
          if (!mounted) return;
          widget.text.text = [
            if (before.isNotEmpty) before,
            result.recognizedWords,
          ].join(' ');
          if (result.finalResult) setActive(false);
        },
      );
    } on Exception {
      fail();
    } finally {
      starting = false;
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) channel.setMethodCallHandler(null);
    lifecycle.dispose();
    limit?.cancel();
    final pending = clip;
    clip = null;
    if (pending != null) unawaited(pending.close());
    if (active && server == null) {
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
    final s = Strings.of(context)!;
    final color = active
        ? const Color(0xffbb4236)
        : Theme.of(context).colorScheme.primary;
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sending
                    ? s.transcribing
                    : active
                    ? s.recording
                    : s.prompt,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: .1),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: color,
                      fixedSize: const Size.square(112),
                    ),
                    tooltip: active
                        ? (server == null ? s.stopSpeech : s.voiceSend)
                        : s.listen,
                    iconSize: 48,
                    color: Theme.of(context).colorScheme.onPrimary,
                    onPressed: sending || widget.locked
                        ? null
                        : server == null
                        ? start
                        : toggleCloud,
                    icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (active && server != null && !sending) ...[
                Text(s.voiceSend),
                TextButton(
                  onPressed: () => toggleCloud(discard: true),
                  child: Text(s.cancel),
                ),
              ],
              Text(
                server == null ? s.speechInfo : s.voicePrivacy,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (!active && pending.isNotEmpty)
                Card(
                  child: ListTile(
                    title: Text('${s.outbox} (${pending.length})'),
                    subtitle: TextButton.icon(
                      icon: const Icon(Icons.sync),
                      label: Text(server == null ? s.cloud : s.retryVoice),
                      onPressed: server == null || widget.locked
                          ? null
                          : () {
                              setActive(true);
                              unawaited(upload(pending.first));
                            },
                    ),
                    trailing: IconButton(
                      tooltip: s.remove,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: widget.locked ? null : removePending,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              TextField(
                controller: widget.text,
                readOnly: active,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) {
                  if (!active && !widget.locked) widget.submit();
                },
                decoration: InputDecoration(
                  hintText: s.typeHint,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: IconButton(
                    tooltip: s.review,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: active || widget.locked ? null : widget.submit,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
