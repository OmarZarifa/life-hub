import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import 'recorder.dart';

enum _Status { idle, recording, denied, saved, failed }

class Capture extends StatefulWidget {
  const Capture({super.key, this.recorder, this.extra});
  final Recorder? recorder;
  final Widget? extra;
  @override
  State<Capture> createState() => _CaptureState();
}

class _CaptureState extends State<Capture> {
  late final Recorder recorder = widget.recorder ?? DeviceRecorder();
  _Status status = _Status.idle;
  bool busy = false;
  Timer? timer;
  late final AppLifecycleListener lifecycle;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onPause: () {
        if (status == _Status.recording && !busy) unawaited(toggle());
      },
    );
  }

  Future<void> toggle({bool discard = false}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (status == _Status.recording) {
        timer?.cancel();
        if (discard) {
          await recorder.discard();
          status = _Status.idle;
        } else {
          await recorder.save();
          status = _Status.saved;
        }
      } else if (await recorder.start()) {
        if (!mounted) {
          await recorder.discard();
          return;
        }
        status = _Status.recording;
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      } else {
        status = _Status.denied;
      }
    } on Exception {
      status = _Status.failed;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    lifecycle.dispose();
    timer?.cancel();
    unawaited(recorder.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context)!;
    final active = status == _Status.recording;
    final seconds = timer?.tick ?? 0;
    final label = switch (status) {
      _Status.idle => s.prompt,
      _Status.recording => s.recording,
      _Status.saved => s.saved,
      _Status.denied => s.mic,
      _Status.failed => s.error,
    };
    final color = active ? const Color(0xffbb4236) : const Color(0xff086457);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 36),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: .09),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: color,
                      fixedSize: const Size.square(116),
                    ),
                    tooltip: active ? s.stop : s.start,
                    iconSize: 46,
                    onPressed: busy ? null : () => toggle(),
                    icon: Icon(active ? Icons.stop_rounded : Icons.mic_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                active ? s.stop : s.start,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              SizedBox(
                height: active ? 94 : 28,
                child: active
                    ? Column(
                        children: [
                          Text(
                            '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                            textDirection: TextDirection.ltr,
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => toggle(discard: true),
                            child: Text(s.cancel),
                          ),
                        ],
                      )
                    : null,
              ),
              if (!active && widget.extra != null)
                Padding(padding: EdgeInsets.zero, child: widget.extra),
            ],
          ),
        ),
      ),
    );
  }
}
