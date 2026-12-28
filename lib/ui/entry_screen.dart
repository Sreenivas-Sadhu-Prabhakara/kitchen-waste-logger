import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/numbers.dart';
import '../domain/replay.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';
import 'waste_form.dart';

/// One line describing [e].
String describe(Entry e, Currency c) => switch (e.kind) {
  EntryKind.waste =>
    '${formatFixed(e.qtyMilli, 3)} ${e.unit!.label} ${e.itemName} · '
        '${e.reason!.label} · '
        '${e.priceMinor == null ? 'no price' : formatCost(e.costMilliMinor!, c)}',
  EntryKind.nothingWasted => 'Nothing wasted',
  EntryKind.voided => 'Strike-out: ${e.why}',
};

String _recorded(Entry e) {
  final t = DateTime.tryParse(e.recordedAt)?.toLocal();
  if (t == null) return e.recordedAt;
  final late = daysBetween(e.date, isoOf(t));
  return 'saved ${isoOf(t)} ${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}'
      '${late > 1 ? ' ($late days after the day of the waste)' : ''}';
}

class EntryTile extends StatelessWidget {
  const EntryTile({required this.entry, this.showStatus = false, super.key});

  final Entry entry;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final log = LogScope.of(context).log;
    final status = statusOf(entry, log.entries);
    final gone =
        status == EntryStatus.replaced || status == EntryStatus.struckOut;
    final s = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(
          describe(entry, log.currency),
          style: gone
              ? TextStyle(
                  decoration: TextDecoration.lineThrough,
                  color: s.onSurfaceVariant,
                )
              : null,
        ),
        subtitle: Text(
          [
            shortDate(entry.date),
            if (entry.isCorrection) 'correction',
            if (showStatus && status != EntryStatus.counts)
              status.label.toUpperCase(),
            if (entry.note.isNotEmpty) entry.note,
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => EntryScreen(entryId: entry.id),
          ),
        ),
      ),
    );
  }
}

class EntryScreen extends StatelessWidget {
  const EntryScreen({required this.entryId, super.key});

  final String entryId;

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final e = log.entryById(entryId)!;
    final status = statusOf(e, log.entries);
    final by = replacementOf(e, log.entries);
    final of = e.supersedes == null ? null : log.entryById(e.supersedes!);
    final open = status == EntryStatus.counts && store.damagedData == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Entry')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (status == EntryStatus.replaced || status == EntryStatus.struckOut)
            Notice(
              tone: Tone.warn,
              title: 'This entry was ${status.label}',
              lines: [
                if (by != null) 'Reason: ${by.why}',
                'It stays in the log but no longer counts in any total.',
              ],
            ),
          Text(
            describe(e, log.currency),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text('Day of the waste: ${shortDate(e.date)} ${e.date}'),
          Text(_recorded(e)),
          if (e.kind == EntryKind.waste)
            Text(
              e.priceMinor == null
                  ? 'Saved with no price: not in any total.'
                  : 'Costed at ${formatMoney(e.priceMinor!, log.currency)}/'
                        '${e.unit!.label}, the price when it was saved.',
            ),
          if (e.note.isNotEmpty) Text('Note: ${e.note}'),
          if (of != null) ...[
            const SizedBox(height: 8),
            Text('Corrects: ${describe(of, log.currency)} (${of.date})'),
            Text('Why: ${e.why}'),
          ],
          const SizedBox(height: 24),
          if (open && e.kind == EntryKind.waste) ...[
            FilledButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => CorrectScreen(original: e),
                ),
              ),
              icon: const Icon(Icons.edit_note),
              label: const Text('Correct this entry'),
            ),
            const SizedBox(height: 12),
          ],
          if (open)
            OutlinedButton.icon(
              onPressed: () async {
                final why = await askText(
                  context,
                  title: 'Strike out this entry?',
                  label: 'Why? (required)',
                  hint: 'e.g. logged twice',
                  action: 'Strike out',
                );
                if (why == null || !context.mounted) return;
                final r = await store.strikeOut(e.id, why);
                if (!context.mounted) return;
                showMessage(context, r.isEmpty ? 'Struck out.' : r.join(' '));
              },
              icon: const Icon(Icons.block),
              label: const Text('Strike out'),
            ),
          const SizedBox(height: 16),
          const Text(
            'Entries are never edited or deleted. A correction or strike-out '
            'is a new entry with its reason; this one stays, marked.',
          ),
        ],
      ),
    );
  }
}

class CorrectScreen extends StatelessWidget {
  const CorrectScreen({required this.original, super.key});

  final Entry original;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Correct entry')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        WasteForm(original: original, onSaved: () => Navigator.pop(context)),
      ],
    ),
  );
}

/// Every entry ever saved, newest first, with what became of it.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final log = LogScope.of(context).log;
    return Scaffold(
      appBar: AppBar(title: const Text('Every entry')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${log.entries.length} entries, newest saved first. Crossed-out '
            'ones were replaced or struck out and do not count.',
          ),
          const SizedBox(height: 12),
          for (final e in log.entries.reversed)
            EntryTile(entry: e, showStatus: true),
        ],
      ),
    );
  }
}
