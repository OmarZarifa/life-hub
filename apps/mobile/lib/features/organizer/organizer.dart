import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../voice/capture.dart';
import 'entry.dart';
import 'journal.dart';
import 'parser.dart';
import 'reminders.dart';
import 'review.dart';

class Organizer extends StatefulWidget {
  const Organizer({super.key, required this.journal});
  final Journal? journal;
  @override
  State<Organizer> createState() => _OrganizerState();
}

class _OrganizerState extends State<Organizer> {
  final reminders = Reminders();
  final text = TextEditingController();
  List<Entry> entries = [];
  Kind? filter;
  String query = '';
  int tab = 0;
  bool writing = false;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await widget.journal?.read() ?? <Entry>[];
      if (mounted) {
        setState(() {
          entries = data;
          loaded = true;
        });
      }
    } catch (_) {
      if (mounted) message(Strings.of(context)!.error);
    }
  }

  void message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> commit(List<Entry> changes, {bool delete = false}) async {
    if (writing || !loaded) return;
    final s = Strings.of(context)!;
    setState(() => writing = true);
    final ids = changes.map((e) => e.id).toSet();
    final next = [
      if (!delete) ...changes,
      ...entries.where((e) => !ids.contains(e.id)),
    ];
    try {
      await widget.journal?.write(next);
      if (!mounted) return;
      final timed = entries
          .where((e) => ids.contains(e.id) && e.due != null)
          .map((e) => e.id)
          .toSet();
      setState(() => entries = next);
      for (final item in changes) {
        if (item.due == null && !timed.contains(item.id)) continue;
        try {
          final success = await reminders.sync(item, deleted: delete);
          if (!success && mounted) message(s.noAlert);
        } catch (_) {
          if (mounted) message(s.noAlert);
        }
      }
    } catch (_) {
      if (mounted) message(s.error);
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  Future<void> review(List<Entry> draft, {bool fresh = false}) async {
    if (draft.isEmpty || !loaded || writing) return;
    final changes = await Navigator.push<List<Entry>>(
      context,
      MaterialPageRoute(builder: (_) => Review(draft)),
    );
    if (changes == null || !mounted) return;
    await commit(changes);
    if (mounted && fresh && entries.any((e) => e.id == changes.first.id)) {
      text.clear();
      setState(() {
        tab = 1;
        filter = null;
        query = '';
      });
    }
  }

  Future<void> remove(Entry item) async {
    final s = Strings.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.removeConfirm),
        content: Text(item.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(s.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.remove),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await commit([item], delete: true);
  }

  Widget lists(Strings s) {
    final visible = entries
        .where(
          (e) =>
              (filter == null || e.kind == filter) &&
              e.title.toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    if (filter == Kind.event) visible.sort((a, b) => a.due!.compareTo(b.due!));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: s.search,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          children: [
            for (final k in <Kind?>[null, ...Kind.values])
              ChoiceChip(
                label: Text(k == null ? s.all : category(s, k)),
                selected: k == filter,
                onSelected: (_) => setState(() => filter = k),
              ),
          ],
        ),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(s.empty)),
          ),
        for (final e in visible)
          Card(
            child: ListTile(
              leading: e.kind == Kind.note
                  ? const Icon(Icons.notes)
                  : Checkbox(
                      value: e.done,
                      onChanged: writing ? null : (_) => commit([e.toggle()]),
                    ),
              title: Text(
                e.title,
                style: TextStyle(
                  decoration: e.done ? TextDecoration.lineThrough : null,
                ),
              ),
              subtitle: Text(
                [
                  category(s, e.kind),
                  if (e.due != null) dateLabel(context, e.due!),
                ].join(' · '),
              ),
              onTap: () => review([e]),
              trailing: IconButton(
                tooltip: s.remove,
                onPressed: writing ? null : () => remove(e),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context)!;
    return Scaffold(
      body: tab == 0
          ? Capture(
              extra: TextField(
                controller: text,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: s.textEntry,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                  suffixIcon: IconButton(
                    tooltip: s.review,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: loaded
                        ? () => review(
                            Parser().parse(text.text, DateTime.now()),
                            fresh: true,
                          )
                        : null,
                  ),
                ),
              ),
            )
          : lists(s),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (index) => setState(() {
          tab = index;
          query = '';
        }),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.mic_none),
            label: s.home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.checklist),
            label: s.library,
          ),
        ],
      ),
    );
  }
}
