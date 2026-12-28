import 'package:flutter/material.dart';

import '../domain/analysis.dart';
import '../domain/dates.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/numbers.dart';
import 'app_scope.dart';
import 'common.dart';
import 'theme.dart';

enum _Period { thisWeek, lastWeek, month }

class TrendsTab extends StatefulWidget {
  const TrendsTab({super.key});

  @override
  State<TrendsTab> createState() => _TrendsTabState();
}

class _TrendsTabState extends State<TrendsTab> {
  _Period _period = _Period.month;

  @override
  Widget build(BuildContext context) {
    final store = LogScope.of(context);
    final log = store.log;
    final c = log.currency;
    final today = store.today();
    final start = weekStart(today);
    final s = switch (_period) {
      _Period.thisWeek => Summary.of(log, start, addDays(start, 6), today),
      _Period.lastWeek => Summary.of(
        log,
        addDays(start, -7),
        addDays(start, -1),
        today,
      ),
      _Period.month => Summary.of(log, addDays(today, -27), today, today),
    };
    final verdict = biggestLeak(s, log);
    final leaks = leaksOf(s, log);
    final unpriced = uncostedLeaksOf(s, log);
    final cmp = WeekComparison.of(log, today);
    final weeks = weeklySummaries(log, today);
    final theme = Theme.of(context);
    final top = verdict.top.isEmpty ? null : verdict.top.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<_Period>(
          segments: const [
            ButtonSegment(value: _Period.thisWeek, label: Text('This week')),
            ButtonSegment(value: _Period.lastWeek, label: Text('Last week')),
            ButtonSegment(value: _Period.month, label: Text('28 days')),
          ],
          selected: {_period},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _period = v.first),
        ),
        const SizedBox(height: 8),
        Text(
          '${shortDate(s.from)} to ${shortDate(s.to)} · '
          'costed waste ${formatCost(s.costMilli, c)}',
        ),
        const SizedBox(height: 12),
        Notice(
          tone: top == null
              ? Tone.warn
              : (verdict.cautions.isEmpty ? Tone.ok : Tone.warn),
          title: verdict.headline,
          lines: [
            ...verdict.cautions,
            if (top?.reason == Reason.overproduction)
              'If some of this was safe, untouched surplus, see '
                  '"Surplus food" in More.',
          ],
        ),
        if (leaks.isNotEmpty) const SectionTitle('Where the money went'),
        for (final l in leaks.take(10))
          _Bar(
            label: l.label,
            value: formatCost(l.costMilli, c),
            detail:
                '${formatFixed(l.qtyMilli, 3)} ${l.unit.label} in ${l.count} '
                '${l.count == 1 ? 'entry' : 'entries'} · '
                '${formatTenthsPercent(shareTenths(l.costMilli, s.costMilli)!)}',
            fraction: l.costMilli / leaks.first.costMilli,
          ),
        if (unpriced.isNotEmpty) ...[
          const SectionTitle('Not ranked: no price'),
          for (final l in unpriced)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.label),
              subtitle: Text(
                '${formatFixed(l.qtyMilli, 3)} ${l.unit.label} in ${l.count} '
                '${l.count == 1 ? 'entry' : 'entries'}. Set a price in Items '
                'and re-cost them to rank it.',
              ),
            ),
        ],
        if (s.hasWaste) ...[
          const SectionTitle('By reason'),
          for (final r in Reason.values)
            if (s.costByReason[r]! > 0 || s.uncostedCountByReason[r]! > 0)
              _Bar(
                label: r.label,
                // A reason with only unpriced waste has no cost, not a ₹0 one.
                value: s.costByReason[r]! == 0
                    ? 'no price'
                    : formatCost(s.costByReason[r]!, c),
                detail: [
                  if (s.costMilli > 0 && s.costByReason[r]! > 0)
                    formatTenthsPercent(
                      shareTenths(s.costByReason[r]!, s.costMilli)!,
                    ),
                  if (s.uncostedCountByReason[r]! > 0)
                    '+ ${s.uncostedCountByReason[r]} with no price',
                ].join(' · '),
                fraction: s.costMilli == 0
                    ? 0
                    : s.costByReason[r]! / s.costMilli,
              ),
        ],
        const SectionTitle('This week against last week'),
        Notice(
          tone: cmp.cautions.isEmpty ? Tone.info : Tone.warn,
          title: cmp.headline,
          lines: [
            'Full days only, Monday to yesterday, against the same days last '
                'week. Today counts from tomorrow, so half a day is never set '
                'against a whole one.',
            ...cmp.cautions,
          ],
        ),
        const SectionTitle('Week by week'),
        Text(
          'Weeks run Monday to Sunday. Costed waste only.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        for (final w in weeks)
          _Bar(
            label:
                'Week of ${shortDate(w.from)}'
                '${w.from == start ? ' (so far)' : ''}',
            value: formatCost(w.costMilli, c),
            detail: [
              'logged ${w.daysLogged} of ${w.daysCounted} days',
              if (w.nothingDays.isNotEmpty)
                '${w.nothingDays.length} "nothing wasted"',
              if (w.uncosted.isNotEmpty) '${w.uncosted.length} with no price',
            ].join(' · '),
            fraction: _frac(w.costMilli, weeks),
            warn: w.daysNotLogged > 0 || w.uncosted.isNotEmpty,
          ),
      ],
    );
  }

  double _frac(int v, List<Summary> weeks) {
    final most = weeks.fold(0, (m, w) => w.costMilli > m ? w.costMilli : m);
    return most == 0 ? 0 : v / most;
  }
}

/// A label, an amount and a bar, stacked so it reads on a phone.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.value,
    required this.detail,
    required this.fraction,
    this.warn = false,
  });

  final String label;
  final String value;
  final String detail;
  final double fraction;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                Text(label, style: t.titleSmall),
                Text(value, style: t.titleSmall),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: fraction.clamp(0, 1).toDouble(),
                minHeight: 8,
                backgroundColor: s.surfaceContainerHighest,
                color: s.primary,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                if (warn)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Icon(
                      Tone.warn.icon,
                      size: 16,
                      color: s.onSurfaceVariant,
                    ),
                  ),
                Expanded(
                  child: Text(
                    detail,
                    style: t.bodySmall?.copyWith(color: s.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
