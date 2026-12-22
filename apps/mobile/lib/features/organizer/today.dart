import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/strings.dart';
import '../assistant/memory.dart';
import 'entry.dart';
import 'labels.dart';
import 'review.dart';
import 'topics.dart';

class Today extends StatelessWidget {
  const Today(this.data, this.open, this.shop, {this.onToggle, super.key});
  final List<Entry> data;

  /// Marks a task done or not done straight from the day view.
  final ValueChanged<Entry>? onToggle;
  final ValueChanged<Entry> open;
  final VoidCallback shop;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final s = Strings.of(context)!;
    final theme = Theme.of(context);
    final list = data.where((e) => !e.done).toList();
    final today = list.map((e) => onDay(e, now)).whereType<Entry>().toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    final overdue = list
        .where(
          (e) =>
              e.kind == Kind.task &&
              e.frequency == Frequency.once &&
              (e.due?.isBefore(start) ?? false),
        )
        .toList();
    final unscheduled = list
        .where((e) => e.kind == Kind.task && e.due == null)
        .toList();
    final upcoming = <Entry>[
      for (var i = 1; i <= 7; i++)
        ...list
            .where((e) => e.kind == Kind.event || e.kind == Kind.task)
            .map((e) => onDay(e, start.add(Duration(days: i, hours: 12))))
            .whereType<Entry>(),
    ]..sort((a, b) => a.due!.compareTo(b.due!));
    final shopping = list.where((e) => e.kind == Kind.shopping).length;
    final topics = Topics(data);
    Widget line(Entry e) => Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
        leading: e.kind == Kind.task && onToggle != null
            ? Checkbox(
                value: e.done,
                onChanged: (_) =>
                    onToggle!(data.firstWhere((v) => v.id == e.id)),
              )
            : Icon(
                e.kind == Kind.event
                    ? Icons.event_outlined
                    : Icons.radio_button_unchecked,
                color: theme.colorScheme.primary,
              ),
        title: Text(e.title),
        subtitle: Text(
          [
            topicName(topics.of(e) ?? category(s, e.kind), s),
            if (e.due != null) dateLabel(context, e.due!, dateOnly: e.dateOnly),
          ].join(' · '),
        ),
        onTap: () => open(data.firstWhere((v) => v.id == e.id)),
      ),
    );
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(
        text,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              colors: [Color(0xff07594f), Color(0xff15766b)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                MaterialLocalizations.of(context).formatFullDate(now),
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 12),
              Text(
                s.label('ملخّص اليوم', 'Your day', 'Din dag'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  for (final k in [Kind.event, Kind.task])
                    Text(
                      '${today.where((e) => e.kind == k).length}  ${category(s, k)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.shopping_basket_outlined),
            title: Text(s.shopping),
            trailing: Text('$shopping  ›', style: theme.textTheme.titleMedium),
            onTap: shop,
          ),
        ),
        title(s.label('جدول اليوم', 'Today’s schedule', 'Dagens schema')),
        if (today.isEmpty)
          Text(
            s.label(
              'ما في شي مجدول لليوم',
              'Nothing scheduled today',
              'Inget planerat idag',
            ),
          ),
        ...today.map(line),
        if (upcoming.isNotEmpty)
          title(s.label('الأيام القادمة', 'Upcoming', 'Kommande')),
        ...upcoming.map(line),
        if (overdue.isNotEmpty)
          title(s.label('مهام متأخرة', 'Overdue tasks', 'Försenade uppgifter')),
        ...overdue.map(line),
        if (unscheduled.isNotEmpty)
          title(s.label('بدون تاريخ', 'No date', 'Utan datum')),
        ...unscheduled.map(line),
      ],
    );
  }
}
