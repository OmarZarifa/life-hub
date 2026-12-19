import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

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
  final speech = SpeechToText();
  bool active = false;
  bool starting = false;
  String? locale;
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
      await speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: locale,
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
    if (active) unawaited(speech.cancel());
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
                active ? s.recording : s.prompt,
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
                    tooltip: active ? s.stopSpeech : s.listen,
                    iconSize: 48,
                    onPressed: start,
                    icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButton<String>(
                value: locale ?? '',
                underline: const SizedBox(),
                items: [
                  for (final option in {
                    '': s.device,
                    'ar-SA': 'العربية',
                    'en-US': 'English',
                    'sv-SE': 'Svenska',
                  }.entries)
                    DropdownMenuItem(
                      value: option.key,
                      child: Text('${s.spoken} · ${option.value}'),
                    ),
                ],
                onChanged: active
                    ? null
                    : (v) => setState(() => locale = v == '' ? null : v),
              ),
              Text(
                s.speechInfo,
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
