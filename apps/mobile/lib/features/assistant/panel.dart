import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../organizer/entry.dart';
import '../organizer/review.dart';
import '../voice/transcription.dart';
import '../voice/voice_button.dart';
import 'gateway.dart';
import 'memory.dart';
import 'nano.dart';
import 'session.dart';

Future<String?> connect(BuildContext context) async {
  final s = Strings.of(context)!;
  String token = '';
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) => AlertDialog(
        title: Text(s.cloud),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.privacy),
              const SizedBox(height: 12),
              Text(
                Uri.parse(Session.host).host,
                style: Theme.of(c).textTheme.bodySmall,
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
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          FilledButton(
            onPressed: Session.accepts(token)
                ? () => Navigator.pop(c, token)
                : null,
            child: Text(s.cloud),
          ),
        ],
      ),
    ),
  );
}

class AssistantPanel extends StatefulWidget {
  const AssistantPanel(
    this.entries,
    this.gateway, {
    this.initialQuestion,
    this.voice,
    super.key,
  });
  final List<Entry> entries;
  final Gateway? gateway;
  final Transcriber? voice;

  /// A question typed elsewhere; it is asked as soon as the panel opens.
  final String? initialQuestion;
  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final input = TextEditingController();
  final conversation = Conversation();
  final replies = <Widget>[];
  bool loading = false;

  @override
  void initState() {
    super.initState();
    final first = widget.initialQuestion?.trim() ?? '';
    if (first.isNotEmpty) {
      input.text = first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ask();
      });
    }
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> ask() async {
    final question = input.text.trim();
    if (question.isEmpty || loading) return;
    final s = Strings.of(context)!;
    final turn = conversation.find(question, widget.entries);
    final rows = turn.rows;
    setState(() => loading = true);
    input.clear();
    String answer;
    var failed = false;
    try {
      answer =
          await (widget.gateway?.ask(turn.prompt, rows) ??
              Nano.ask(turn.prompt, rows));
    } catch (_) {
      failed = true;
      answer = s.fallback;
    }
    if (!mounted) return;
    if (failed && rows.isNotEmpty) {
      answer = localSummary(context, s, rows);
    }
    if (answer.isNotEmpty && !answer.startsWith(s.fallback)) {
      conversation.recordAnswer(answer);
    }
    setState(() {
      loading = false;
      replies.insert(
        0,
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(question, style: Theme.of(context).textTheme.titleMedium),
                if (answer.isNotEmpty) Text(answer),
                const SizedBox(height: 8),
                Text(rows.isEmpty ? s.noMatches : s.matches),
                for (final row in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.title),
                    subtitle: Text(
                      row.due == null
                          ? category(s, row.kind)
                          : dateLabel(
                              context,
                              row.due!,
                              dateOnly: row.dateOnly,
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.assistant)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: input,
                onSubmitted: (_) => ask(),
                decoration: InputDecoration(
                  hintText: s.askHint,
                  prefixIcon: VoiceButton(
                    (words) => input.text = words,
                    enabled: !loading,
                    server: widget.voice,
                  ),
                  suffixIcon: IconButton(
                    tooltip: s.assistant,
                    onPressed: loading ? null : ask,
                    icon: const Icon(Icons.send),
                  ),
                ),
              ),
            ),
            if (loading) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [...replies],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Builds a compact offline answer listing matched entries and their dates.
String localSummary(BuildContext context, Strings s, List<Entry> rows) {
  final lines = [
    s.fallback,
    for (final row in rows)
      row.due == null
          ? '• ${row.title}'
          : '• ${row.title} (${dateLabel(context, row.due!, dateOnly: row.dateOnly)})',
  ];
  return lines.join('\n');
}
