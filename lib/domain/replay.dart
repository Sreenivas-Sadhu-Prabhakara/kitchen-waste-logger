/// Reading the append-only log: which entries still count, and what became
/// of the rest. Worked out from the entries every time, never stored.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'model.dart';

/// The largest quantity one entry may hold: 10,000 units, in thousandths.
const int maxQtyMilli = 10000000;

/// Ids that a later entry corrects or strikes out.
Set<String> supersededIds(Iterable<Entry> entries) => {
  for (final e in entries)
    if (e.supersedes != null) e.supersedes!,
};

/// The entries that still count: not replaced, not struck out, and not
/// strike-outs themselves.
///
/// Worked out as a set, so it does not depend on the order entries were
/// saved in: a correction typed a week late gives the same totals as one
/// typed at once.
List<Entry> effectiveEntries(Iterable<Entry> entries) {
  final gone = supersededIds(entries);
  return entries
      .where((e) => e.kind != EntryKind.voided && !gone.contains(e.id))
      .toList()
    ..sort(byDateThenRecorded);
}

int byDateThenRecorded(Entry a, Entry b) {
  final d = a.date.compareTo(b.date);
  if (d != 0) return d;
  final r = a.recordedAt.compareTo(b.recordedAt);
  return r != 0 ? r : a.id.compareTo(b.id);
}

enum EntryStatus {
  counts('counts'),
  replaced('replaced by a correction'),
  struckOut('struck out'),
  strikeOut('strike-out');

  const EntryStatus(this.label);
  final String label;
}

EntryStatus statusOf(Entry e, Iterable<Entry> all) {
  if (e.kind == EntryKind.voided) return EntryStatus.strikeOut;
  final r = replacementOf(e, all);
  if (r == null) return EntryStatus.counts;
  return r.kind == EntryKind.voided
      ? EntryStatus.struckOut
      : EntryStatus.replaced;
}

/// The entry that replaced or struck out [e], if any.
Entry? replacementOf(Entry e, Iterable<Entry> all) {
  for (final x in all) {
    if (x.supersedes == e.id) return x;
  }
  return null;
}

/// Everything wrong with saving [e] into [log] today. Empty means it may
/// be saved. This is the one gate every entry passes through.
List<String> validateEntry(Entry e, WasteLog log, String today) {
  final out = <String>[];
  if (!isDate(e.date)) {
    out.add('Enter the date as yyyy-mm-dd.');
  } else if (e.date.compareTo(today) > 0) {
    out.add('${e.date} is in the future. Today is $today.');
  } else if (e.date.compareTo('2000-01-01') < 0) {
    out.add('${e.date} is too far back.');
  }
  final live = effectiveEntries(log.entries);
  if (e.supersedes != null) {
    final target = log.entryById(e.supersedes!);
    if (target == null) {
      out.add('The entry being corrected is not in the log.');
    } else if (target.kind == EntryKind.voided) {
      out.add('A strike-out cannot itself be corrected.');
    } else if (!live.contains(target)) {
      out.add(
        'That entry was already corrected or struck out. '
        'Correct its latest version instead.',
      );
    } else if (e.kind == EntryKind.waste && target.kind != EntryKind.waste) {
      out.add('A "nothing wasted" mark can be struck out, not corrected.');
    }
    if (e.why.trim().isEmpty) {
      out.add(
        e.kind == EntryKind.voided
            ? 'Say why it is being struck out.'
            : 'Say why it is being corrected.',
      );
    }
  } else if (e.kind == EntryKind.voided) {
    out.add('A strike-out must name the entry it strikes out.');
  }
  switch (e.kind) {
    case EntryKind.waste:
      if (log.itemById(e.itemId) == null) out.add('Pick an item.');
      if (e.reason == null) out.add('Pick a reason.');
      if (e.qtyMilli <= 0) out.add('Enter how much was thrown away.');
      if (e.qtyMilli > maxQtyMilli) {
        out.add('That quantity is larger than one entry allows.');
      }
    case EntryKind.nothingWasted:
      if (live.any((x) => x.date == e.date && x.kind == EntryKind.waste)) {
        out.add(
          'Waste is already logged on ${e.date}, so it cannot also be '
          'marked "nothing wasted".',
        );
      } else if (live.any(
        (x) => x.date == e.date && x.kind == EntryKind.nothingWasted,
      )) {
        out.add('${e.date} is already marked "nothing wasted".');
      }
    case EntryKind.voided:
      break;
  }
  return out;
}
