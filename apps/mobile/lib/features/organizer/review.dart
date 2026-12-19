import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import 'entry.dart';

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
  const Review(this.items, {super.key});
  final List<Entry> items;
  @override
  State<Review> createState() => _ReviewState();
}

class _ReviewState extends State<Review> {
  late final items = List.of(widget.items);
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

  void update(
    int i, {
    String? title,
    Kind? kind,
    DateTime? due,
    bool clear = false,
    bool? dateOnly,
  }) {
    final e = items[i];
    setState(
      () => items[i] = Entry(
        title ?? e.title,
        kind ?? e.kind,
        id: e.id,
        done: e.done,
        dateOnly: clear ? false : dateOnly ?? e.dateOnly,
        due: clear ? null : due ?? e.due,
      ),
    );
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
                        maxLines: null,
                        onChanged: (v) => update(i, title: v),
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
                    ],
                  ),
                ),
              ),
            FilledButton(
              onPressed: items.any((e) => e.title.trim().isEmpty)
                  ? null
                  : () {
                      if (items.any(
                        (e) => e.kind == Kind.event && e.due == null,
                      )) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(s.needsTime)));
                        return;
                      }
                      Navigator.pop(context, items);
                    },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }
}
