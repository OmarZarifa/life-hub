import 'nano.dart';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../organizer/entry.dart';
import '../organizer/review.dart';
import 'gateway.dart';
import 'memory.dart';

Future<Gateway?> connect(BuildContext context) async {
  final s = Strings.of(context)!;
  String url = '', token = '';
  return showDialog<Gateway>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        final uri = Uri.tryParse(url);
        final valid =
            uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty &&
            uri.path == '/assistant' &&
            !uri.hasQuery &&
            !uri.hasFragment &&
            token.length >= 32 &&
            !token.startsWith('sk-');
        return AlertDialog(
          title: Text(s.cloud),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(s.privacy),
                TextField(
                  autocorrect: false,
                  decoration: const InputDecoration(
                    hintText: 'https://…/assistant',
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
              onPressed: valid
                  ? () => Navigator.pop(c, Gateway(uri, token))
                  : null,
              child: Text(s.cloud),
            ),
          ],
        );
      },
    ),
  );
}

class AssistantPanel extends StatefulWidget {
  const AssistantPanel(this.entries, this.gateway, {super.key});
  final List<Entry> entries;
  final Gateway? gateway;
  @override
  State<AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<AssistantPanel> {
  final input = TextEditingController();
  final replies = <Widget>[];
  bool loading = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> ask() async {
    final question = input.text.trim();
    if (question.isEmpty || loading) return;
    final s = Strings.of(context)!;
    final rows = recall(question, widget.entries);
    setState(() => loading = true);
    input.clear();
    String? answer;
    try {
      answer =
          await (widget.gateway?.ask(question, rows) ??
              Nano.ask(question, rows));
    } catch (_) {
      answer = s.fallback;
    }
    if (!mounted) return;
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
                if (answer != null) Text(answer),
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
