/// The log as CSV and as a short text summary, for the kitchen's own
/// records. This is the tool's own working layout, not any official form.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'analysis.dart';
import 'dates.dart';
import 'model.dart';
import 'money.dart';
import 'numbers.dart';
import 'replay.dart';

const List<String> csvHeader = [
  'entry_id',
  'status',
  'kind',
  'event_date',
  'recorded_at_utc',
  'item',
  'unit',
  'quantity',
  'reason',
  'unit_price',
  'currency',
  'cost',
  'note',
  'corrects_entry',
  'why',
];

/// Quotes a CSV field when needed, and defuses a leading `=`, `+`, `-` or
/// `@` so a spreadsheet does not run it as a formula.
String csvField(String v) {
  var s = v;
  if (s.isNotEmpty && '=+-@'.contains(s[0])) s = "'$s";
  if (s.contains(RegExp(r'[",\n\r]'))) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

/// Every entry ever saved, in the order saved, with what became of it.
/// Replaced and struck-out entries are included and marked.
String toCsv(WasteLog log) {
  final rows = <List<String>>[csvHeader];
  for (final e in log.entries) {
    final waste = e.kind == EntryKind.waste;
    final cost = e.costMilliMinor;
    rows.add([
      e.id,
      statusOf(e, log.entries).label,
      e.kind.name,
      e.date,
      e.recordedAt,
      e.itemName,
      waste ? e.unit!.label : '',
      waste ? formatFixed(e.qtyMilli, 3) : '',
      waste ? e.reason!.label : '',
      e.priceMinor == null ? '' : minorToDecimal(e.priceMinor!),
      waste ? log.currency.code : '',
      // Rounded half up to the minor unit; blank when uncosted.
      cost == null ? '' : minorToDecimal(roundMilliMinor(cost)),
      e.note,
      e.supersedes ?? '',
      e.why,
    ]);
  }
  return '${rows.map((r) => r.map(csvField).join(',')).join('\r\n')}\r\n';
}

/// A plain-text summary of this week and the last four weeks.
String summaryText(WasteLog log, String today) {
  final c = log.currency;
  final b = StringBuffer()
    ..writeln(
      'Kitchen waste summary${log.kitchenName.isEmpty ? '' : ' · ${log.kitchenName}'}',
    )
    ..writeln('As of ${shortDate(today)} $today. Costs in ${c.code}.')
    ..writeln();
  final cmp = WeekComparison.of(log, today);
  b.writeln(cmp.headline);
  for (final x in cmp.cautions) {
    b.writeln('! $x');
  }
  b.writeln();
  final month = Summary.of(log, addDays(today, -27), today, today);
  final v = biggestLeak(month, log);
  b
    ..writeln('Last 28 days (${month.from} to $today):')
    ..writeln('Costed waste: ${formatCost(month.costMilli, c)}')
    ..writeln(v.headline);
  for (final x in v.cautions) {
    b.writeln('! $x');
  }
  final leaks = leaksOf(month, log);
  if (leaks.isNotEmpty) b.writeln('Top leaks:');
  for (final l in leaks.take(5)) {
    b.writeln(
      '- ${l.label}: ${formatCost(l.costMilli, c)} '
      '(${formatFixed(l.qtyMilli, 3)} ${l.unit.label}, ${l.count}x)',
    );
  }
  b
    ..writeln()
    ..writeln(
      'Made with Kitchen Waste Logger (Open MSME). Costs use the unit '
      'price saved with each entry; entries with no price are left out.',
    );
  return b.toString();
}
