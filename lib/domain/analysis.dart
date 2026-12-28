/// Weekly totals, the like-for-like week comparison and the biggest leak.
///
/// Everything is read from the entries that still count. Costs are summed
/// exactly in thousandths of a minor unit (see money.dart). Uncosted waste
/// and days nobody logged are counted and reported, never read as zero.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'model.dart';
import 'money.dart';
import 'numbers.dart';
import 'replay.dart';

/// The waste between two dates, both included.
class Summary {
  Summary._({
    required this.from,
    required this.to,
    required this.daysCounted,
    required this.costed,
    required this.uncosted,
    required this.wasteDays,
    required this.nothingDays,
  });

  /// [to] is clamped to [today]: days that have not happened yet are not
  /// counted as "not logged".
  factory Summary.of(WasteLog log, String from, String to, String today) {
    final end = to.compareTo(today) > 0 ? today : to;
    final costed = <Entry>[];
    final uncosted = <Entry>[];
    final wasteDays = <String>{};
    final nothingDays = <String>{};
    for (final e in effectiveEntries(log.entries)) {
      if (e.date.compareTo(from) < 0 || e.date.compareTo(end) > 0) continue;
      if (e.kind == EntryKind.nothingWasted) {
        nothingDays.add(e.date);
      } else if (e.kind == EntryKind.waste) {
        wasteDays.add(e.date);
        (e.priceMinor == null ? uncosted : costed).add(e);
      }
    }
    final span = end.compareTo(from) < 0 ? 0 : daysBetween(from, end) + 1;
    return Summary._(
      from: from,
      to: to,
      daysCounted: span,
      costed: costed,
      uncosted: uncosted,
      wasteDays: wasteDays,
      nothingDays: nothingDays.difference(wasteDays),
    );
  }

  final String from;
  final String to;

  /// Days in the period up to today.
  final int daysCounted;
  final List<Entry> costed;
  final List<Entry> uncosted;
  final Set<String> wasteDays;

  /// Days marked "nothing wasted" with no waste logged.
  final Set<String> nothingDays;

  int get daysLogged => wasteDays.length + nothingDays.length;
  int get daysNotLogged => daysCounted - daysLogged;
  bool get hasWaste => costed.isNotEmpty || uncosted.isNotEmpty;

  /// Thousandths of a minor unit, costed entries only.
  int get costMilli => costed.fold(0, (s, e) => s + e.costMilliMinor!);

  Map<Reason, int> get costByReason {
    final out = {for (final r in Reason.values) r: 0};
    for (final e in costed) {
      out[e.reason!] = out[e.reason!]! + e.costMilliMinor!;
    }
    return out;
  }

  Map<Reason, int> get uncostedCountByReason {
    final out = {for (final r in Reason.values) r: 0};
    for (final e in uncosted) {
      out[e.reason!] = out[e.reason!]! + 1;
    }
    return out;
  }

  /// The sentences that must sit next to any total from this summary.
  List<String> cautions(Currency c) => [
    if (uncosted.isNotEmpty)
      '${_n(uncosted.length, 'entry', 'entries')} with no price '
          '(${_names(uncosted)}) ${uncosted.length == 1 ? 'is' : 'are'} '
          'left out of every total and every ranking. Set a price in '
          'Items.',
    if (daysNotLogged > 0)
      '${_n(daysNotLogged, 'day', 'days')} of $daysCounted '
          '${daysNotLogged == 1 ? 'has' : 'have'} nothing logged, not even '
          '"nothing wasted". Waste on those days is missing, not zero.',
  ];
}

String _n(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String _names(List<Entry> es) {
  final names = <String>[];
  for (final e in es) {
    if (!names.contains(e.itemName)) names.add(e.itemName);
  }
  return names.length <= 3
      ? names.join(', ')
      : '${names.take(3).join(', ')} and ${names.length - 3} more';
}

/// One item thrown away for one reason, over a period.
class Leak {
  Leak(this.itemId, this.itemName, this.unit, this.reason);

  final String itemId;
  final String itemName;
  final Unit unit;
  final Reason reason;
  int costMilli = 0;
  int qtyMilli = 0;
  int count = 0;

  String get label => '${reason.label}: $itemName';
}

List<Leak> _group(List<Entry> es, WasteLog log) {
  final by = <String, Leak>{};
  for (final e in es) {
    final key = '${e.itemId}|${e.reason!.name}';
    // The item's current name, so a rename does not split a leak.
    final name = log.itemById(e.itemId)?.name ?? e.itemName;
    final l = by.putIfAbsent(
      key,
      () => Leak(e.itemId, name, e.unit!, e.reason!),
    );
    l.costMilli += e.costMilliMinor ?? 0;
    l.qtyMilli += e.qtyMilli;
    l.count++;
  }
  return by.values.toList();
}

/// Costed waste grouped by item and reason, dearest first. Grouped by the
/// item's id, so a renamed item stays one leak.
List<Leak> leaksOf(Summary s, WasteLog log) =>
    _group(s.costed, log)..sort((a, b) {
      final c = b.costMilli.compareTo(a.costMilli);
      if (c != 0) return c;
      final n = a.itemName.compareTo(b.itemName);
      return n != 0 ? n : a.reason.index.compareTo(b.reason.index);
    });

/// Uncosted waste grouped the same way, most entries first. These cannot
/// be ranked against the costed ones.
List<Leak> uncostedLeaksOf(Summary s, WasteLog log) =>
    _group(s.uncosted, log)..sort((a, b) => b.count.compareTo(a.count));

/// The single biggest leak in a period, or why there is none.
class LeakVerdict {
  const LeakVerdict({
    required this.headline,
    required this.top,
    required this.cautions,
    this.shareTenths,
  });

  final String headline;

  /// The biggest leak, and any tied with it. Empty when none can be named.
  final List<Leak> top;

  /// The top leak's share of the costed waste, in tenths of a percent.
  final int? shareTenths;
  final List<String> cautions;
}

LeakVerdict biggestLeak(Summary s, WasteLog log) {
  final c = log.currency;
  final cautions = s.cautions(c);
  if (!s.hasWaste) {
    return LeakVerdict(
      headline: s.daysLogged == 0
          ? 'Nothing logged in this period. That is not the same as no waste.'
          : 'No waste logged. ${_n(s.daysLogged, 'day was', 'days were')} '
                'marked "nothing wasted".',
      top: const [],
      cautions: cautions,
    );
  }
  if (s.costed.isEmpty) {
    return LeakVerdict(
      headline:
          'Cannot name the biggest leak: none of the '
          '${_n(s.uncosted.length, 'entry', 'entries')} has a price.',
      top: const [],
      cautions: cautions,
    );
  }
  final all = leaksOf(s, log);
  final top = all.where((l) => l.costMilli == all.first.costMilli).toList();
  final share = shareTenths(top.first.costMilli, s.costMilli)!;
  final cost = formatCost(top.first.costMilli, c);
  final pct = formatTenthsPercent(share);
  final headline = top.length == 1
      ? 'Biggest leak: ${top.first.label}, $cost '
            '($pct of costed waste)'
      : 'Biggest leak is a tie between ${top.length}: '
            '${top.map((l) => l.label).join('; ')}, $cost each '
            '($pct of costed waste each)';
  return LeakVerdict(
    headline: headline,
    top: top,
    shareTenths: share,
    cautions: cautions,
  );
}

/// This week's full days so far (Monday to yesterday) against the same days
/// of last week. Today is left out until it is over: half of today set
/// against all of the same day last week read as a fall in waste.
class WeekComparison {
  WeekComparison._(this.thisWeek, this.lastWeek, this.headline, this.cautions);

  factory WeekComparison.of(WasteLog log, String today) {
    final start = weekStart(today);
    final end = addDays(today, -1);
    final now = Summary.of(log, start, end, today);
    final before = Summary.of(log, addDays(start, -7), addDays(end, -7), today);
    if (start == today) {
      return WeekComparison._(
        now,
        before,
        'No full day this week yet: Monday is not over. From tomorrow, '
        'each full day is compared with the same day last week.',
        const [],
      );
    }
    final c = log.currency;
    final span = start == end
        ? shortDate(end).substring(0, 3)
        : '${shortDate(start).substring(0, 3)}–'
              '${shortDate(end).substring(0, 3)}';
    final cautions = <String>[];
    if (now.daysLogged < before.daysLogged) {
      cautions.add(
        'Fewer days logged this week (${now.daysLogged} of '
        '${now.daysCounted}) than on the same days last week '
        '(${before.daysLogged} of ${before.daysCounted}). A lower total may '
        'only mean missing entries.',
      );
    }
    if (now.uncosted.isNotEmpty || before.uncosted.isNotEmpty) {
      cautions.add(
        'Entries with no price are left out of both totals: '
        '${now.uncosted.length} this week, ${before.uncosted.length} on the '
        'same days last week.',
      );
    }
    String headline;
    final a = now.costMilli;
    final b = before.costMilli;
    if (before.costed.isEmpty) {
      headline = now.costed.isEmpty
          ? 'No costed waste this week ($span) or on the same days last week.'
          : 'This week, full days ($span): ${formatCost(a, c)}. Nothing costed '
                'on the same days last week to compare with.';
    } else {
      final pct = formatTenthsPercent(shareTenths((a - b).abs(), b)!);
      final dir = a == b
          ? 'the same as'
          : (a < b ? 'down $pct on' : 'up $pct on');
      headline =
          'This week, full days ($span): ${formatCost(a, c)}, $dir the same '
          'days last week (${formatCost(b, c)}).';
    }
    return WeekComparison._(now, before, headline, cautions);
  }

  final Summary thisWeek;
  final Summary lastWeek;
  final String headline;
  final List<String> cautions;
}

/// The last [weeks] Monday-to-Sunday weeks, newest first. The first one is
/// the current, unfinished week.
///
/// Weeks before the first entry was saved are left out.
List<Summary> weeklySummaries(WasteLog log, String today, {int weeks = 8}) {
  final start = weekStart(today);
  var first = today;
  for (final e in log.entries) {
    if (e.date.compareTo(first) < 0) first = e.date;
  }
  final available = daysBetween(weekStart(first), start) ~/ 7 + 1;
  return [
    for (var i = 0; i < (available < weeks ? available : weeks); i++)
      Summary.of(
        log,
        addDays(start, -7 * i),
        addDays(start, -7 * i + 6),
        today,
      ),
  ];
}
