import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'cloud_voice.dart';
import 'transcription.dart';
import '../../l10n/generated/strings.dart';

class Dictation extends StatefulWidget {
  const Dictation({
    super.key,
    required this.text,
    required this.submit,
    required this.busy,
  });
  final TextEditingController text;
  final VoidCallback submit;
  final ValueChanged<bool> busy;
  @override
  State<Dictation> createState() => _DictationState();
}

class _DictationState extends State<Dictation> {
  Transcriber? server;
  CloudClip? clip;
  Timer? limit;
  bool sending = false;
  late final AppLifecycleListener lifecycle;

  Future<void> toggleCloud({bool discard = false}) async {
    if (starting || sending) return;
    final s = Strings.of(context)!;
    final current = clip;
    starting = true;
    try {
      if (current == null) {
        final next = clip = CloudClip();
        before = widget.text.text.trim();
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
        setState(() => sending = true);
        final words = await current.finish(server!);
        if (mounted) {
          widget.text.text = [if (before.isNotEmpty) before, words].join(' ');
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error is VoiceQuota ? s.quota : s.voiceError)),
        );
      }
    } finally {
      if (current != null || limit == null) {
        final done = clip;
        clip = null;
        limit?.cancel();
        limit = null;
        try {
          await done?.close();
        } finally {
          sending = false;
          setActive(false);
        }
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
    lifecycle = AppLifecycleListener(
      onPause: () {
        if (clip != null && !sending) unawaited(toggleCloud(discard: true));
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
    final color = active ? const Color(0xffbb4236) : const Color(0xff086457);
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
                    onPressed: sending
                        ? null
                        : server == null
                        ? start
                        : toggleCloud,
                    icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (!active)
                TextButton.icon(
                  icon: Icon(
                    server == null
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done,
                  ),
                  label: Text(server == null ? s.voiceCloud : s.disconnect),
                  onPressed: () async {
                    final next = server == null
                        ? await connectVoice(context)
                        : null;
                    if (mounted) setState(() => server = next);
                  },
                ),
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
              const SizedBox(height: 24),
              TextField(
                controller: widget.text,
                readOnly: active,
                minLines: 1,
                maxLines: 4,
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
                    onPressed: active ? null : widget.submit,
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
