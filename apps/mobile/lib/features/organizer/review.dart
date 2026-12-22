import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import 'attachments.dart';
import 'entry.dart';
import 'labels.dart';
import 'topics.dart';

String category(Strings s, Kind kind) => switch (kind) {
  Kind.event => s.event,
  Kind.note => s.note,
  Kind.task => s.task,
  Kind.shopping => s.shopping,
};
String dateLabel(BuildContext context, DateTime date, {bool dateOnly = false}) {
  final local = MaterialLocalizations.of(context);
  if (dateOnly) return local.formatFullDate(date);
  return '${local.formatMediumDate(date)} · ${TimeOfDay.fromDateTime(date).format(context)}';
}

class Review extends StatefulWidget {
  const Review(this.items, {super.key, this.existing = const []});
  final List<Entry> existing;
  final List<Entry> items;
  @override
  State<Review> createState() => _ReviewState();
}

class _ReviewState extends State<Review> {
  late final items = List.of(widget.items);
  final List<Attachment> sessionAdded = [];
  bool saved = false;

  @override
  void dispose() {
    if (!saved && sessionAdded.isNotEmpty) {
      for (final a in sessionAdded) {
        unawaited(Attachments.delete(a));
      }
    }
    super.dispose();
  }

  Future<void> schedule(int index) async {
    final item = items[index];
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: item.due ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (date == null || !mounted) return;
    final old = item.due;
    final keep = old != null && !item.dateOnly;
    update(
      index,
      due: keep
          ? DateTime(date.year, date.month, date.day, old.hour, old.minute)
          : date,
      dateOnly: !keep,
    );
  }

  Future<void> pickTime(int index) async {
    final item = items[index];
    final date = item.due!;
    final time = await showTimePicker(
      context: context,
      initialTime: item.dateOnly
          ? TimeOfDay.now()
          : TimeOfDay.fromDateTime(date),
    );
    if (time == null || !mounted) return;
    update(
      index,
      due: DateTime(date.year, date.month, date.day, time.hour, time.minute),
      dateOnly: false,
    );
  }

  Future<void> attachFile(int index) => _addAttachment(
    index,
    () => Attachments.pick(private: items[index].section == 'vault'),
  );

  Future<void> capturePhoto(int index) => _addAttachment(
    index,
    () => Attachments.capture(private: items[index].section == 'vault'),
  );

  Future<void> _addAttachment(
    int index,
    Future<Attachment?> Function() source,
  ) async {
    final s = Strings.of(context)!;
    try {
      final picked = await source();
      if (picked == null || !mounted) return;
      sessionAdded.add(picked);
      update(index, attachments: [...items[index].attachments, picked]);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.label(
              'تعذّر حفظ الملف في ${Attachments.folderLabel}',
              'Could not save file in ${Attachments.folderLabel}',
              'Kunde inte spara filen i ${Attachments.folderLabel}',
            ),
          ),
        ),
      );
    }
  }

  void update(
    int i, {
    String? title,
    Kind? kind,
    DateTime? due,
    bool clear = false,
    bool? dateOnly,
    int? advance,
    Frequency? frequency,
    String? section,
    List<Attachment>? attachments,
  }) {
    final e = items[i];
    setState(
      () => items[i] = Entry(
        title ?? e.title,
        kind ?? e.kind,
        id: e.id,
        done: e.done,
        section: section == "" ? null : section ?? e.section,
        frequency: clear || dateOnly == true
            ? Frequency.once
            : frequency ?? e.frequency,
        advance: clear || dateOnly == true ? 0 : advance ?? e.advance,
        snooze:
            clear ||
                dateOnly == true ||
                due != null ||
                frequency != null ||
                advance != null
            ? null
            : e.snooze,
        dateOnly: clear ? false : dateOnly ?? e.dateOnly,
        due: clear ? null : due ?? e.due,
        attachments: attachments ?? e.attachments,
      ),
    );
  }

  late final topics = Topics(widget.existing);
  Future<void> selectSection(int index) async {
    final s = Strings.of(context)!;
    var name = '';
    final value = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(s.label("التصنيف", "Category", "Kategori")),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, ''),
            child: Text(s.label('تلقائي', 'Automatic', 'Automatisk')),
          ),
          for (final key in {...groups.keys, ...topics.custom})
            if (key != 'vault' || items[index].section == 'vault')
              SimpleDialogOption(
                onPressed: () => Navigator.pop(c, key),
                child: Text(topicName(key, s)),
              ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              maxLength: 28,
              decoration: InputDecoration(
                hintText: s.label("تصنيف جديد", "New category", "Ny kategori"),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    if (name.isNotEmpty) Navigator.pop(c, name);
                  },
                ),
              ),
              onChanged: (v) => name = v.trim(),
              onSubmitted: (v) {
                if (v.trim().isNotEmpty) Navigator.pop(c, v.trim());
              },
            ),
          ),
        ],
      ),
    );
    if (mounted && value != null) update(index, section: value);
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(s.review)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.manual),
            for (var i = 0; i < items.length; i++)
              Card(
                key: ValueKey(items[i].id),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButton<Kind>(
                              value: items[i].kind,
                              isExpanded: true,
                              items: [
                                for (final k in Kind.values)
                                  DropdownMenuItem(
                                    value: k,
                                    child: Text(category(s, k)),
                                  ),
                              ],
                              onChanged: (v) => update(i, kind: v),
                            ),
                          ),
                          if (items.length > 1)
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () =>
                                  setState(() => items.removeAt(i)),
                            ),
                        ],
                      ),
                      TextFormField(
                        initialValue: items[i].title,
                        decoration: InputDecoration(hintText: s.manualHint),
                        maxLines: null,
                        onChanged: (v) => update(i, title: v),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ActionChip(
                          avatar: const Icon(Icons.label_outline, size: 18),
                          label: Text(
                            topicName(
                              topics.of(items[i]) ??
                                  s.label(
                                    'تصنيف تلقائي',
                                    'Auto category',
                                    'Automatisk kategori',
                                  ),
                              s,
                            ),
                          ),
                          onPressed: () => selectSection(i),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () => schedule(i),
                              icon: const Icon(Icons.calendar_today_outlined),
                              label: Text(
                                items[i].due == null
                                    ? s.when
                                    : MaterialLocalizations.of(context)
                                          .formatFullDate(items[i].due!),
                              ),
                            ),
                          ),
                          if (items[i].due != null)
                            IconButton(
                              onPressed: () => update(i, clear: true),
                              icon: const Icon(Icons.clear),
                            ),
                        ],
                      ),
                      if (items[i].due != null)
                        Wrap(
                          children: [
                            TextButton.icon(
                              onPressed: () => pickTime(i),
                              icon: const Icon(Icons.schedule),
                              label: Text(
                                items[i].dateOnly
                                    ? s.addTime
                                    : TimeOfDay.fromDateTime(items[i].due!)
                                          .format(context),
                              ),
                            ),
                            if (!items[i].dateOnly)
                              TextButton(
                                onPressed: () => update(
                                  i,
                                  due: DateUtils.dateOnly(items[i].due!),
                                  dateOnly: true,
                                ),
                                child: Text(s.noTime),
                              ),
                          ],
                        ),
                      if (items[i].dateOnly ||
                          (items[i].kind == Kind.event && items[i].due == null))
                        Text(
                          items[i].due == null ? s.needsTime : s.dateHint,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (items[i].due != null && !items[i].dateOnly) ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey(
                            'lead-${items[i].id}-${items[i].advance}',
                          ),
                          initialValue: items[i].advance,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: s.alertLabel),
                          items: [
                            for (final n in [0, 10, 60, 1440])
                              DropdownMenuItem(
                                value: n,
                                child: Text(s.lead(n)),
                              ),
                          ],
                          onChanged: (v) => update(i, advance: v),
                        ),
                        DropdownButtonFormField<Frequency>(
                          initialValue: items[i].frequency,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: s.repeatLabel),
                          items: [
                            for (final f in Frequency.values)
                              DropdownMenuItem(
                                value: f,
                                child: Text(s.series(f)),
                              ),
                          ],
                          onChanged: (v) => update(i, frequency: v),
                        ),
                        if (items[i].frequency != Frequency.once)
                          Text(
                            s.repeatHint,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => attachFile(i),
                              icon: const Icon(Icons.attach_file),
                              label: Text(
                                s.label(
                                  'إرفاق PDF أو صورة',
                                  'Attach PDF or image',
                                  'Bifoga PDF eller bild',
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => capturePhoto(i),
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: Text(
                                s.label(
                                  'تصوير بالكاميرا',
                                  'Take photo',
                                  'Ta foto',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (items[i].attachments.isNotEmpty) ...[
                        for (var j = 0; j < items[i].attachments.length; j++)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              items[i].attachments[j].isPdf
                                  ? Icons.picture_as_pdf_outlined
                                  : Icons.image_outlined,
                            ),
                            title: Text(
                              items[i].attachments[j].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              [
                                if (formatSize(items[i].attachments[j].size)
                                    .isNotEmpty)
                                  formatSize(items[i].attachments[j].size),
                                items[i].attachments[j].isPrivate
                                    ? s.label(
                                        'الخزنة الخاصة',
                                        'Private Vault',
                                        'Privat valv',
                                      )
                                    : Attachments.folderLabel,
                              ].join(' · '),
                            ),
                            onTap: () =>
                                Attachments.open(items[i].attachments[j]),
                            trailing: IconButton(
                              tooltip: s.remove,
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                final att = items[i].attachments[j];
                                final idx = sessionAdded.indexWhere(
                                  (a) => a.path == att.path,
                                );
                                if (idx != -1) {
                                  sessionAdded.removeAt(idx);
                                  unawaited(Attachments.delete(att));
                                }
                                update(
                                  i,
                                  attachments: [
                                    ...items[i].attachments.sublist(0, j),
                                    ...items[i].attachments.sublist(j + 1),
                                  ],
                                );
                              },
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            FilledButton(
              onPressed: items.any((e) => e.title.trim().isEmpty)
                  ? null
                  : () async {
                      if (items.any(
                        (e) => e.kind == Kind.event && e.due == null,
                      )) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(s.needsTime)));
                        return;
                      }
                      final now = DateTime.now();
                      final past = items
                          .where(
                            (e) =>
                                e.frequency == Frequency.once &&
                                e.reminderAt != null &&
                                !e.reminderAt!
                                    .subtract(Duration(minutes: e.advance))
                                    .isAfter(now) &&
                                !(e.snooze?.isAfter(now) ?? false),
                          )
                          .toList();
                      if (past.isNotEmpty) {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: Text(s.expired),
                            content: Text(past.map((e) => e.title).join('\n')),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: Text(s.cancel),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: Text(s.keep),
                              ),
                            ],
                          ),
                        );
                        if (ok != true || !context.mounted) return;
                        for (final item in past) {
                          if (item.due!.isAfter(now)) {
                            final i = items.indexOf(item);
                            items[i] = Entry(
                              item.title,
                              item.kind,
                              id: item.id,
                              section: item.section,
                              due: DateUtils.dateOnly(item.due!),
                              dateOnly: true,
                              attachments: item.attachments,
                            );
                          }
                        }
                      }
                      if (context.mounted) {
                        saved = true;
                        Navigator.pop(context, items);
                      }
                    },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
