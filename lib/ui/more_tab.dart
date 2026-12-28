import 'package:flutter/material.dart';

import '../domain/export.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

class MoreTab extends StatefulWidget {
  const MoreTab({super.key});

  @override
  State<MoreTab> createState() => _MoreTabState();
}

class _MoreTabState extends State<MoreTab> {
  late final _name = TextEditingController(
    text: LogScope.read(context).log.kitchenName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final damaged = store.damagedData;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (damaged != null) ...[
          Notice(
            tone: Tone.bad,
            title: 'Damaged log',
            lines: [
              'The stored log (${damaged.length} characters) could not be '
                  'read. Copy it out and keep it before starting again.',
            ],
          ),
          OutlinedButton(
            onPressed: () => copyText(context, damaged, 'Damaged data'),
            child: const Text('Copy the damaged data'),
          ),
          const SizedBox(height: 12),
        ],
        const SectionTitle('Kitchen'),
        TextField(
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Kitchen name (optional, shown in the summary)',
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: damaged != null
              ? null
              : () async {
                  final err = await store.setKitchenName(_name.text);
                  if (context.mounted) showMessage(context, err ?? 'Saved.');
                },
          child: const Text('Save name'),
        ),
        const SizedBox(height: 16),
        Text('Currency', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<Currency>(
          segments: const [
            ButtonSegment(value: Currency.inr, label: Text('₹ INR')),
            ButtonSegment(value: Currency.php, label: Text('₱ PHP')),
          ],
          selected: {log.currency},
          showSelectedIcon: false,
          onSelectionChanged: log.entries.isNotEmpty || damaged != null
              ? null
              : (v) => store.setCurrency(v.first),
        ),
        const SizedBox(height: 4),
        Text(
          log.entries.isEmpty
              ? 'Pick it before the first entry. It cannot change afterwards.'
              : 'Fixed: the log already has entries in ${log.currency.code}.',
        ),
        const SectionTitle('Copy out'),
        const Text(
          'For your own records or a spreadsheet. The app sends nothing '
          'anywhere: these go to the clipboard, and you paste them.',
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () =>
              copyText(context, summaryText(log, store.today()), 'Summary'),
          icon: const Icon(Icons.copy),
          label: const Text('Copy weekly summary'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => copyText(context, toCsv(log), 'CSV of every entry'),
          icon: const Icon(Icons.table_view_outlined),
          label: const Text('Copy every entry as CSV'),
        ),
        const SectionTitle('Surplus food'),
        const Notice(
          tone: Tone.info,
          title: 'Overproduction that is still safe may be donated',
          lines: [
            'India: FSSAI’s Save Food Share Food initiative and its Indian '
                'Food Sharing Alliance list food recovery organisations. The '
                'Food Safety and Standards (Recovery and Distribution of '
                'Surplus Food) Regulations, 2019 set the duties of donors and '
                'of the organisations that collect and distribute surplus '
                'food, and bar distributing food past its shelf life. Read '
                'them before donating: sharefood.fssai.gov.in and fssai.gov.in.',
            'Philippines: this app names no donation rule. Ask your city or '
                'municipal health office before donating cooked food.',
            'This app does not judge whether any food is safe to donate.',
          ],
        ),
        const SectionTitle('What this app does not do'),
        const Text(
          '• It holds no prices of its own. Every cost is the one you typed; '
          'entries with no price are left out of totals and say so.\n'
          '• It does not weigh anything or check a quantity, beyond asking '
          'when one is more than 10 times the largest so far for that item.\n'
          '• Entries are append-only in the app, but the log is not '
          'tamper-evident: there is no cryptographic seal on it.\n'
          '• No account, no cloud, no backup, no sync. The log is on this '
          'phone only; anyone who can open the app on it can read it. Copy '
          'the CSV out now and then as your copy.\n'
          '• It is not an FSSAI or any other official record or return.',
        ),
        const SectionTitle('Start again'),
        OutlinedButton(
          onPressed: () async {
            final ok = await confirm(
              context,
              'Delete the whole log?',
              'Every item and every entry on this phone will be deleted. '
                  'There is no copy anywhere else.',
              'Delete everything',
            );
            if (ok) await store.deleteEverything();
          },
          child: const Text('Delete everything on this phone'),
        ),
      ],
    );
  }
}
