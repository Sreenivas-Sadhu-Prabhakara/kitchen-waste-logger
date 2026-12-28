import 'package:flutter/material.dart';

import '../domain/replay.dart';
import 'app_scope.dart';
import 'common.dart';
import 'entry_screen.dart';
import 'theme.dart';
import 'waste_form.dart';

class LogTab extends StatelessWidget {
  const LogTab({required this.onItems, super.key});

  final VoidCallback onItems;

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final today = store.today();
    final todays = [
      for (final e in effectiveEntries(log.entries))
        if (e.date == today) e,
    ];
    if (log.items.isEmpty) {
      return Notice(
        tone: Tone.info,
        title: 'Add the items you throw away first',
        lines: const [
          'Each item has one unit (kg, L, portion…) and a cost per unit. '
              'Then logging waste is a tap on the item, a quantity and a '
              'reason.',
        ],
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: FilledButton(
            onPressed: onItems,
            child: const Text('Go to Items'),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WasteForm(),
        SectionTitle('Today, $today'),
        if (todays.isEmpty) const Text('Nothing logged today yet.'),
        for (final e in todays) EntryTile(entry: e),
        if (todays.isEmpty) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: store.damagedData != null
                ? null
                : () async {
                    final ok = await confirm(
                      context,
                      'Nothing wasted today?',
                      'This marks $today as checked with nothing thrown '
                          'away, so it is not counted as a day nobody '
                          'logged. If waste is logged later today, the mark '
                          'is struck out.',
                      'Mark nothing wasted',
                    );
                    if (!ok || !context.mounted) return;
                    final r = await store.markNothingWasted();
                    if (context.mounted && r.isNotEmpty) {
                      showMessage(context, r.join(' '));
                    }
                  },
            icon: const Icon(Icons.done_all),
            label: const Text('Nothing wasted today'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const HistoryScreen()),
          ),
          icon: const Icon(Icons.history),
          label: Text('Every entry (${log.entries.length})'),
        ),
      ],
    );
  }
}
