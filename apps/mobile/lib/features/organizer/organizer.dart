import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/generated/strings.dart';
import '../assistant/memory.dart';
import '../assistant/nano.dart';
import '../assistant/panel.dart';
import '../assistant/session.dart';
import '../voice/dictation.dart';
import '../voice/recordings.dart';
import '../voice/voice_button.dart';
import 'attachments.dart';
import 'commands.dart';
import 'entry.dart';
import 'journal.dart';
import 'labels.dart';
import 'parser.dart';
import 'reminders.dart';
import 'review.dart';
import 'share_list.dart';
import 'today.dart';
import 'topics.dart';
import 'vault_lock.dart';

class Organizer extends StatefulWidget {
  const Organizer({super.key, required this.journal, this.capture});
  final ValueNotifier<String>? capture;
  final Journal? journal;
  @override
  State<Organizer> createState() => _OrganizerState();
}

class _OrganizerState extends State<Organizer> with WidgetsBindingObserver {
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

  static const _widgetChannel = MethodChannel('lifehub/widget');
  final dictation = GlobalKey<DictationState>();
  final search = TextEditingController();
  String? section;
  String? pendingRoute;
  void onWidget() {
    final route = widget.capture?.value;
    if (route != null && route.isNotEmpty) widgetRoute(route);
  }

  Future<void> widgetRoute(String path) async {
    final uri = Uri.tryParse(path);
    if (uri == null ||
        uri.scheme != 'lifehub' ||
        uri.host != 'capture' ||
        uri.pathSegments.length != 1) {
      return;
    }
    if (!loaded) {
      pendingRoute = path;
      return;
    }
    if (writing &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      pendingRoute = path;
      return;
    }
    if (listening || waiting || widget.journal == null) return;
    for (var i = 0; i < 50 && writing && mounted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    if (!mounted || writing) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!mounted ||
        prefs.getString('captureKey') != uri.pathSegments.single ||
        listening ||
        writing ||
        waiting) {
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      pendingRoute = path;
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => tab = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        dictation.currentState?.startWidgetCapture();
      }
    });
  }

  Future<void> handleEdit(EditRequest cmd, Strings s) async {
    if (cmd.options.isEmpty) {
      message(s.noMatches);
      return;
    }
    final item = cmd.options.length == 1
        ? cmd.options.single
        : await showDialog<Entry>(
            context: context,
            builder: (c) => SimpleDialog(
              title: Text(
                s.label("أي عنصر تقصد؟", "Which item?", "Vilken post?"),
              ),
              children: [
                for (final e in cmd.options)
                  ListTile(
                    title: Text(e.title),
                    subtitle: Text(
                      e.due == null
                          ? category(s, e.kind)
                          : dateLabel(c, e.due!, dateOnly: e.dateOnly),
                    ),
                    onTap: () => Navigator.pop(c, e),
                  ),
              ],
            ),
          );
    if (item == null || !mounted) return;
    if (cmd.action == ActionType.delete) {
      await remove(item);
      if (mounted && !entries.any((e) => e.id == item.id)) {
        text.clear();
        search.clear();
        setState(() {
          tab = 1;
          section = null;
          query = '';
          filter = null;
        });
      }
    } else {
      await review([cmd.apply(item)], fresh: true);
    }
  }

  bool waiting = false;
  Future<void> submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final prompt = text.text.trim();
    if (waiting || prompt.isEmpty || !loaded || writing) return;
    setState(() => waiting = true);
    final s = Strings.of(context)!;
    try {
      final submitted = DateTime.now();
      final edit = command(prompt, publicEntries, submitted);
      if (edit != null) {
        await handleEdit(edit, s);
        return;
      }
      if (isQuestion(prompt)) {
        text.clear();
        await Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => AssistantPanel(
              publicEntries,
              session?.assistant,
              initialQuestion: prompt,
              voice: session?.voice,
            ),
          ),
        );
        return;
      }
      List<Entry> items;
      try {
        items =
            await (session?.assistant.extract(prompt) ?? Nano.extract(prompt));
      } catch (_) {
        final local = [Entry(cleanFallbackTitle(prompt), Kind.task)];
        items = repeating(
          resolveDelay(local, prompt, submitted),
          prompt,
          submitted,
        );
        if (items.single.due == null) rethrow;
      }
      if (mounted && text.text.trim() == prompt) {
        await review(
          repeating(resolveDelay(items, prompt, submitted), prompt, submitted),
          fresh: true,
        );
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
    WidgetsBinding.instance.addObserver(this);
    widget.capture?.addListener(onWidget);
    _widgetChannel.setMethodCallHandler((call) async {
      final key = call.arguments;
      if (call.method == 'capture' && key is String && key.isNotEmpty) {
        await widgetRoute('lifehub://capture/$key');
      }
    });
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
      if (mounted && widget.journal != null) {
        await restoreAlerts(data);
      }
      if (mounted) {
        setState(() {
          entries = data;
          loaded = true;
        });
        final path =
            pendingRoute ??
            WidgetsBinding.instance.platformDispatcher.defaultRouteName;
        pendingRoute = null;
        await widgetRoute(path);
        await _nativeCapture();
      }
    } catch (_) {
      if (mounted) message(Strings.of(context)!.error);
    }
  }

  /// Picks up a tap on the home screen widget that started the app.
  Future<void> _nativeCapture() async {
    try {
      final key = await _widgetChannel.invokeMethod<String>('consumeCapture');
      if (key != null && key.isNotEmpty && mounted) {
        await widgetRoute('lifehub://capture/$key');
      }
    } catch (_) {
      // No native side (tests, iOS): nothing to pick up.
    }
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if ((state == AppLifecycleState.inactive ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.detached) &&
        vaultUnlocked) {
      setState(() {
        vaultUnlocked = false;
        if (section == 'vault') section = null;
      });
    }
    if (state != AppLifecycleState.resumed ||
        writing ||
        !loaded ||
        widget.journal == null) {
      return;
    }
    setState(() => writing = true);
    await restoreAlerts(entries);
    if (mounted) {
      setState(() => writing = false);
      if (pendingRoute != null) {
        final path = pendingRoute!;
        pendingRoute = null;
        await widgetRoute(path);
      }
    }
  }

  void message(String value) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
  );
  @override
  void dispose() {
    unawaited(clearTrash());
    widget.capture?.removeListener(onWidget);
    _widgetChannel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    text.dispose();
    super.dispose();
  }

  List<Entry>? undoItems;
  bool undoDeletes = false;
  bool vaultUnlocked = false;
  List<Entry> get publicEntries =>
      entries.where((e) => e.section != 'vault').toList();
  final Map<String, String> trashedFiles = {};

  Future<void> clearTrash() async {
    if (trashedFiles.isEmpty) return;
    final paths = trashedFiles.values.toList();
    trashedFiles.clear();
    await Attachments.purgeTrash(paths);
  }

  Future<void> commit(
    List<Entry> changes, {
    bool delete = false,
    bool undoing = false,
  }) async {
    if (writing || !loaded) return;
    if (!undoing) {
      unawaited(clearTrash());
    }
    final s = Strings.of(context)!;
    setState(() => writing = true);
    var effectiveChanges = changes;
    if (undoing && !delete && trashedFiles.isNotEmpty) {
      final restoredList = <Entry>[];
      for (final entry in changes) {
        if (entry.attachments.any((a) => trashedFiles.containsKey(a.path))) {
          final newAtts = <Attachment>[];
          for (final att in entry.attachments) {
            final backup = trashedFiles.remove(att.path);
            if (backup != null) {
              final restored = await Attachments.restore(backup, att);
              newAtts.add(restored ?? att);
            } else {
              newAtts.add(att);
            }
          }
          restoredList.add(entry.revised(files: newAtts));
        } else {
          restoredList.add(entry);
        }
      }
      effectiveChanges = restoredList;
    }
    final ids = effectiveChanges.map((e) => e.id).toSet();
    final previous = entries.where((e) => ids.contains(e.id)).toList();
    final next = [
      if (!delete) ...effectiveChanges,
      ...entries.where((e) => !ids.contains(e.id)),
    ];
    try {
      await widget.journal?.apply(effectiveChanges, delete: delete);
      if (!mounted) return;
      final timed = entries
          .where((e) => ids.contains(e.id) && e.reminderAt != null)
          .map((e) => e.id)
          .toSet();
      setState(() {
        entries = next;
        undoDeletes = previous.isEmpty;
        undoItems = undoing
            ? null
            : previous.isEmpty
            ? effectiveChanges
            : previous;
      });
      if (undoing) {
        unawaited(clearTrash());
      } else {
        final keptPaths = {
          for (final e in next)
            for (final a in e.attachments) a.path,
        };
        final removed = [
          for (final prev in previous)
            for (final a in prev.attachments)
              if (!keptPaths.contains(a.path)) a,
        ];
        for (final file in removed) {
          final backup = await Attachments.trash(file);
          if (backup != null) {
            trashedFiles[file.path] = backup;
          } else {
            await Attachments.delete(file);
          }
        }
      }
      if (delete && !undoing && mounted) {
        final back = undoItems;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(s.label('تم الحذف', 'Removed', 'Borttaget')),
              behavior: SnackBarBehavior.floating,
              persist: false,
              duration: const Duration(seconds: 4),
              action: back == null
                  ? null
                  : SnackBarAction(
                      label: s.undo,
                      onPressed: () =>
                          commit(back, delete: undoDeletes, undoing: true),
                    ),
            ),
          );
      }
      if (timed.isNotEmpty || changes.any((item) => item.reminderAt != null)) {
        await restoreAlerts(
          next,
          request: !delete && changes.any((e) => e.reminderAt != null),
        );
        if (mounted && needsAlerts) {
          message(reminders.denied ? s.alertPermission : s.noAlert);
        } else if (mounted &&
            !delete &&
            changes.any(
              (e) =>
                  e.occurrences(DateTime.now()).isNotEmpty ||
                  (e.snooze?.isAfter(DateTime.now()) ?? false),
            )) {
          message(s.alertsReady);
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
      MaterialPageRoute(builder: (_) => Review(draft, existing: entries)),
    );
    if (changes == null || !mounted) return;
    final collisions = <String>{};
    final seen = [...entries];
    for (final item in changes) {
      if (seen.any((e) => duplicate(e, item))) collisions.add(item.title);
      seen.add(item);
    }
    if (collisions.isNotEmpty) {
      final s = Strings.of(context)!;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(
            s.label(
              "معلومات مكررة، تحفظها مرة ثانية؟",
              "Save duplicates?",
              "Spara dubbletter?",
            ),
          ),
          content: SingleChildScrollView(child: Text(collisions.join('\n'))),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(s.save),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    await commit(changes);
    if (mounted && fresh && entries.any((e) => e.id == changes.first.id)) {
      text.clear();
      final topics = Topics(entries);
      final savedTopics = changes
          .map((e) => topics.of(e) ?? '__other__')
          .toSet();
      setState(() {
        tab = 1;
        filter = null;
        query = '';
        search.clear();
        section = savedTopics.length == 1 ? savedTopics.single : null;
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

  DateTime displayDate(Entry e) {
    final far = DateTime(9999);
    if (e.frequency == Frequency.once || e.reminderAt == null) {
      return e.due ?? far;
    }
    return e.occurrences(DateTime.now()).firstOrNull ?? e.due ?? far;
  }

  IconData _topicIcon(String key) => switch (key) {
    'car' => Icons.directions_car_outlined,
    'papers' => Icons.description_outlined,
    'home' => Icons.home_outlined,
    'bills' => Icons.receipt_long_outlined,
    'family' => Icons.family_restroom_outlined,
    'ideas' => Icons.lightbulb_outline,
    'shopping' => Icons.shopping_cart_outlined,
    'calendar' => Icons.calendar_month_outlined,
    'vault' => Icons.lock_rounded,
    '__other__' => Icons.inbox_outlined,
    _ => Icons.folder_outlined,
  };

  Future<void> _openVault(Strings s) async {
    final result = await VaultLock.authenticate(
      title: s.label(
        'فتح الخزنة الخاصة',
        'Unlock Private Vault',
        'Lås upp privat valv',
      ),
      subtitle: s.label(
        'استخدم البصمة أو الوجه أو قفل الهاتف',
        'Use face, fingerprint, or device PIN',
        'Använd biometri eller skärmlås',
      ),
    );
    if (!mounted) return;
    if (result == VaultAuthResult.unlocked) {
      setState(() {
        vaultUnlocked = true;
        section = 'vault';
        filter = null;
      });
    } else if (result == VaultAuthResult.noLock) {
      message(
        s.label(
          'فعّل قفل الشاشة أو البصمة من إعدادات الهاتف أولاً',
          'Enable screen lock or biometrics in phone settings first',
          'Aktivera skärmlås eller biometri i telefonens inställningar först',
        ),
      );
    }
  }

  Future<void> _shareShoppingList(List<Entry> items, Strings s) async {
    final body = formatShoppingList(items, s);
    if (body.isEmpty) return;
    final shared = await ShareList.shareText(
      body,
      subject: topicTitle('shopping', s),
    );
    if (!shared && mounted) {
      message(
        s.label(
          'تم نسخ قائمة المشتريات',
          'Shopping list copied',
          'Inköpslistan kopierad',
        ),
      );
    }
  }

  String _sectionLabel(String key, Strings s) => key == '__other__'
      ? s.label('أخرى', 'Other', 'Övrigt')
      : topicTitle(key, s);

  Widget _entryCard(Entry e, Topics topics, Strings s, {bool inside = false}) =>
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
              if (inside)
                category(s, e.kind)
              else if (topics.of(e) != null)
                topicName(topics.of(e)!, s)
              else
                category(s, e.kind),
              if (e.due != null)
                dateLabel(context, displayDate(e), dateOnly: e.dateOnly),
              if (e.advance > 0) s.lead(e.advance),
              if (e.frequency != Frequency.once) s.series(e.frequency),
              if (e.snooze?.isAfter(DateTime.now()) ?? false)
                '⏰ ${TimeOfDay.fromDateTime(e.snooze!).format(context)}',
              if (e.attachments.isNotEmpty) '📎 ${e.attachments.length}',
            ].join(' · '),
          ),
          onTap: () => review([e]),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (e.reminderAt != null)
                IconButton(
                  tooltip: s.snoozeLabel,
                  icon: const Icon(Icons.snooze),
                  onPressed: writing
                      ? null
                      : () => commit([e.remindAgain(DateTime.now())]),
                ),
              IconButton(
                tooltip: s.remove,
                onPressed: writing ? null : () => remove(e),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      );

  Widget _categoryTile(
    String key,
    Strings s,
    int count,
    Color tint,
    ThemeData theme,
  ) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(24),
    child: InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () {
        if (key == 'vault') {
          unawaited(_openVault(s));
        } else {
          setState(() {
            section = key;
            filter = null;
          });
        }
      },
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tint.withValues(alpha: 0.14),
              tint.withValues(alpha: 0.04),
            ],
          ),
          border: Border.all(color: tint.withValues(alpha: 0.22)),
        ),
        child: Stack(
          children: [
            if (key == 'vault')
              PositionedDirectional(
                top: 10,
                end: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                ),
              )
            else if (count > 0)
              PositionedDirectional(
                top: 10,
                end: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [tint, Color.lerp(tint, Colors.black, 0.18)!],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: tint.withValues(alpha: 0.28),
                            blurRadius: 12,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(
                        _topicIcon(key),
                        color: Colors.white,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _sectionLabel(key, s),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget lists(Strings s) {
    final theme = Theme.of(context);
    final topics = Topics(entries);
    final searching = query.trim().isNotEmpty;
    final byId = {for (final e in entries) e.id: e};
    final searchBar = TextField(
      controller: search,
      onChanged: (value) => setState(() => query = value),
      decoration: InputDecoration(
        prefixIcon: VoiceButton((words) {
          search.text = words;
          setState(() => query = words);
        }, server: session?.voice),
        suffixIcon: undoItems == null
            ? null
            : IconButton(
                tooltip: s.undo,
                icon: const Icon(Icons.undo),
                onPressed: writing
                    ? null
                    : () => commit(
                        undoItems!,
                        delete: undoDeletes,
                        undoing: true,
                      ),
              ),
        hintText: s.search,
        border: const OutlineInputBorder(),
      ),
    );

    if (searching) {
      final found = recall(
        query,
        publicEntries,
        limit: publicEntries.length,
      ).map((e) => byId[e.id]!).toList();
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          searchBar,
          const SizedBox(height: 12),
          if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(s.noMatches)),
            ),
          for (final e in found) _entryCard(e, topics, s),
        ],
      );
    }

    if (section != null) {
      final key = section!;
      if (key == 'vault' && !vaultUnlocked) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            searchBar,
            const SizedBox(height: 24),
            Center(
              child: Column(
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    s.label(
                      'الخزنة مقفولة لحماية أغراضك الخاصة',
                      'Vault is locked to protect private items',
                      'Valvet är låst för att skydda privata objekt',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _openVault(s),
                    icon: const Icon(Icons.fingerprint),
                    label: Text(
                      s.label('فتح الخزنة', 'Unlock Vault', 'Lås upp valv'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      final bucket = entries
          .where((e) => (topics.of(e) ?? '__other__') == key)
          .toList();
      final meta = topicMeta(key, items: bucket);
      final tint = Color(meta.colorValue);
      final allowed = meta.kinds;
      final activeFilter = filter != null && allowed.contains(filter)
          ? filter
          : null;
      final visible = bucket
          .where((e) => activeFilter == null || e.kind == activeFilter)
          .toList();
      if (key == 'calendar' || activeFilter == Kind.event) {
        visible.sort((a, b) => displayDate(a).compareTo(displayDate(b)));
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          searchBar,
          const SizedBox(height: 12),
          Row(
            children: [
              IconButton(
                tooltip: s.label('رجوع', 'Back', 'Tillbaka'),
                icon: const BackButtonIcon(),
                onPressed: () => setState(() {
                  section = null;
                  filter = null;
                  vaultUnlocked = false;
                }),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(_topicIcon(key), color: Colors.white, size: 24),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _sectionLabel(key, s),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (key == 'vault')
                IconButton(
                  tooltip: s.label('قفل', 'Lock', 'Lås'),
                  icon: const Icon(Icons.lock_outline),
                  onPressed: () => setState(() {
                    vaultUnlocked = false;
                    section = null;
                  }),
                ),
              if (key == 'shopping')
                IconButton(
                  tooltip: s.label(
                    'مشاركة القائمة',
                    'Share list',
                    'Dela lista',
                  ),
                  icon: const Icon(Icons.share_outlined),
                  onPressed: visible.isEmpty || writing
                      ? null
                      : () => unawaited(_shareShoppingList(visible, s)),
                ),
              IconButton(
                tooltip: s.manualEntry,
                icon: const Icon(Icons.add_circle_outline),
                onPressed: writing
                    ? null
                    : () => review([
                        Entry(
                          '',
                          meta.defaultKind,
                          section: key == '__other__' ? null : key,
                        ),
                      ], fresh: true),
              ),
            ],
          ),
          if (allowed.length > 1) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 6,
                children: [
                  for (final k in <Kind?>[null, ...allowed])
                    ChoiceChip(
                      label: Text(k == null ? s.all : category(s, k)),
                      selected: k == activeFilter,
                      onSelected: (_) => setState(() => filter = k),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  key == 'vault'
                      ? s.label(
                          'احفظ هنا أماكن المفاتيح والأغراض المهمة مع صورة أو ملاحظة — محمية بقفل الهاتف ولا تظهر بالبحث أو مدير الملفات.',
                          'Save where keys and valuables are stored with a note or photo — locked by biometrics and hidden from search and File Manager.',
                          'Spara var nycklar och värdesaker ligger med anteckning eller foto — låst med biometri och dolt från sökning.',
                        )
                      : s.empty,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          for (final e in visible) _entryCard(e, topics, s, inside: true),
        ],
      );
    }

    final counts = <String, int>{};
    for (final e in entries) {
      final k = topics.of(e) ?? '__other__';
      counts[k] = (counts[k] ?? 0) + 1;
    }
    final ordered = [
      ...groups.keys,
      ...counts.keys.where((k) => !groups.containsKey(k) && k != '__other__'),
      if ((counts['__other__'] ?? 0) > 0) '__other__',
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        searchBar,
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            s.label('كل التصنيفات', 'All categories', 'Alla kategorier'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 600 ? 4 : 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          childAspectRatio: 1.05,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final key in ordered)
              _categoryTile(
                key,
                s,
                counts[key] ?? 0,
                Color(topicMeta(key).colorValue),
                theme,
              ),
          ],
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
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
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
                            builder: (_) => AssistantPanel(
                              publicEntries,
                              session?.assistant,
                              voice: session?.voice,
                            ),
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
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              if (needsAlerts || (tab == 0 && !listening))
                TextButton.icon(
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text(needsAlerts ? s.restoreAlerts : s.testAlert),
                  onPressed: !loaded || writing || listening || waiting
                      ? null
                      : () async {
                          setState(() => writing = true);
                          if (!needsAlerts) {
                            try {
                              final ok = await reminders.preview(s.testAlert);
                              if (mounted) {
                                message(ok ? s.testSent : s.alertPermission);
                              }
                            } catch (_) {
                              if (mounted) message(s.noAlert);
                            } finally {
                              if (mounted) setState(() => writing = false);
                            }
                            return;
                          }
                          await restoreAlerts(entries, request: true);
                          if (mounted) {
                            setState(() => writing = false);
                            message(
                              needsAlerts
                                  ? (reminders.denied
                                        ? s.alertPermission
                                        : s.noAlert)
                                  : s.alertsReady,
                            );
                          }
                        },
                ),
              if (tab == 0 && !listening)
                TextButton(
                  onPressed: waiting
                      ? null
                      : () {
                          final value = text.text.trim();
                          review([Entry(value, Kind.note)], fresh: true);
                        },
                  child: Text(s.manualEntry),
                ),
            ],
          ),
          Expanded(
            child: IndexedStack(
              index: tab,
              children: [
                Dictation(
                  key: dictation,
                  directory: widget.journal?.directory,
                  server: session?.voice,
                  locked: waiting || !loaded || writing,
                  text: text,
                  busy: (v) => setState(() => listening = v),
                  submit: submit,
                ),
                lists(s),
                Today(
                  publicEntries,
                  (e) => review([e]),
                  onToggle: (e) => commit([e.toggle()]),
                  () => setState(() {
                    tab = 1;
                    section = null;
                    filter = Kind.shopping;
                    query = "";
                    search.clear();
                  }),
                ),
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
                if (index == 3) {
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
          NavigationDestination(
            icon: const Icon(Icons.wb_sunny_outlined),
            label: s.label('اليوم', 'Today', 'Idag'),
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
