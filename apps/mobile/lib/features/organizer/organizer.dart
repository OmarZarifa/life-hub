import '../assistant/session.dart';
import '../assistant/panel.dart';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../voice/dictation.dart';
import '../voice/recordings.dart';
import 'entry.dart';
import 'journal.dart';
import '../assistant/nano.dart';

import 'package:flutter/services.dart';

import 'reminders.dart';
import 'review.dart';

class Organizer extends StatefulWidget {
  const Organizer({super.key, required this.journal});
  final Journal? journal;
  @override
  State<Organizer> createState() => _OrganizerState();
}

class _OrganizerState extends State<Organizer> {
  Session? session;
  Future<void> changeConnection() async {
    final s = Strings.of(context)!;
    final token = session == null ? await connect(context) : null;
    if (!mounted || (session == null && token == null)) return;
    setState(() => waiting = true);
    try {
      if (token == null) {
        await Session.disconnect();
        if (mounted) setState(() => session = null);
      } else {
        final next = await Session.connect(token);
        if (mounted) setState(() => session = next);
      }
    } on InvalidSession {
      if (mounted) message(s.invalidToken);
    } catch (_) {
      if (mounted) message(s.connectionError);
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  bool waiting = false;
  Future<void> submit() async {
    final prompt = text.text.trim();
    if (waiting || prompt.isEmpty || !loaded) return;
    setState(() => waiting = true);
    final s = Strings.of(context)!;
    try {
      final items =
          await (session?.assistant.extract(prompt) ?? Nano.extract(prompt));
      if (mounted && text.text.trim() == prompt) {
        await review(items, fresh: true);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'download') {
        final consent = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Gemini Nano'),
            content: Text(s.nanoDownload),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(s.download),
              ),
            ],
          ),
        );
        if (consent == true && mounted) {
          try {
            final ok = await Nano.download();
            if (mounted) message(ok ? s.retry : s.noAi);
          } catch (_) {
            if (mounted) message(s.noAi);
          }
        }
      } else {
        message(s.noAi);
      }
    } catch (_) {
      if (mounted) message(s.noAi);
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  final reminders = Reminders();
  final text = TextEditingController();
  List<Entry> entries = [];
  Kind? filter;
  String query = '';
  int tab = 0;
  bool listening = false;
  bool writing = false;
  bool loaded = false;
  bool needsAlerts = false;
  Future<void> restoreAlerts(List<Entry> data, {bool request = false}) async {
    var ok = false;
    try {
      ok = await reminders.restore(data, request: request);
    } catch (_) {
      // Keep local entries usable even if Android or iOS rejects scheduling.
    }
    if (mounted) setState(() => needsAlerts = !ok);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      if (widget.journal != null) {
        try {
          session = await Session.restore();
        } catch (_) {
          if (mounted) message(Strings.of(context)!.connectionError);
        }
      }
      final data = await widget.journal?.read() ?? <Entry>[];
      if (mounted && widget.journal != null) await restoreAlerts(data);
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
      await widget.journal?.apply(changes, delete: delete);
      if (!mounted) return;
      final timed = entries
          .where((e) => ids.contains(e.id) && e.reminderAt != null)
          .map((e) => e.id)
          .toSet();
      setState(() => entries = next);
      for (final item in changes) {
        if (item.reminderAt == null && !timed.contains(item.id)) continue;
        try {
          final success = await reminders.sync(item, deleted: delete);
          if (!success && mounted) {
            setState(() => needsAlerts = true);
            message(s.noAlert);
          }
        } catch (_) {
          if (mounted) {
            setState(() => needsAlerts = true);
            message(s.noAlert);
          }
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
                  if (e.due != null)
                    dateLabel(context, e.due!, dateOnly: e.dateOnly),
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
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.question_answer_outlined),
                label: Text(s.assistant),
                onPressed: listening || waiting
                    ? null
                    : () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              AssistantPanel(entries, session?.assistant),
                        ),
                      ),
              ),
              Flexible(
                child: TextButton.icon(
                  label: Text(
                    session == null ? s.cloud : s.disconnect,
                    overflow: TextOverflow.ellipsis,
                  ),
                  icon: Icon(
                    session == null
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done,
                  ),
                  onPressed: listening || waiting || !loaded
                      ? null
                      : changeConnection,
                ),
              ),
            ],
          ),
          if (waiting) const LinearProgressIndicator(),
          if (needsAlerts)
            TextButton.icon(
              icon: const Icon(Icons.notifications_active_outlined),
              label: Text(s.restoreAlerts),
              onPressed: writing || listening || waiting
                  ? null
                  : () async {
                      setState(() => writing = true);
                      await restoreAlerts(entries, request: true);
                      if (mounted) {
                        setState(() => writing = false);
                        message(needsAlerts ? s.noAlert : s.alertsReady);
                      }
                    },
            ),
          if (tab == 0 && !listening)
            TextButton(
              onPressed: waiting
                  ? null
                  : () {
                      final value = text.text.trim();
                      if (value.isNotEmpty) {
                        review([Entry(value, Kind.note)], fresh: true);
                      }
                    },
              child: Text(s.manualEntry),
            ),
          Expanded(
            child: IndexedStack(
              index: tab,
              children: [
                Dictation(
                  directory: widget.journal?.directory,
                  server: session?.voice,
                  locked: waiting || !loaded,
                  text: text,
                  busy: (v) => setState(() => listening = v),
                  submit: submit,
                ),
                lists(s),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: listening
            ? null
            : (index) {
                if (index == 2) {
                  Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Recordings(widget.journal!.directory),
                    ),
                  );
                  return;
                }
                setState(() {
                  tab = index;
                });
              },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.mic_none),
            label: s.home,
          ),
          NavigationDestination(
            icon: const Icon(Icons.checklist),
            label: s.library,
          ),
          if (widget.journal != null)
            NavigationDestination(
              icon: const Icon(Icons.graphic_eq),
              label: s.audio,
            ),
        ],
      ),
    );
  }
}
