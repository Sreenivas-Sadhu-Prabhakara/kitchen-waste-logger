import 'package:flutter/foundation.dart';

import '../domain/dates.dart';
import '../domain/model.dart';
import '../domain/money.dart';
import '../domain/names.dart';
import '../domain/replay.dart';
import 'log_repository.dart';

/// Holds the log the app shows and writes every change to the phone.
///
/// A change reaches memory only AFTER the phone has stored it: if the write
/// fails, the screen keeps showing what is really saved, and says why.
class LogStore extends ChangeNotifier {
  LogStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final r = _repository.load();
    _log = r.log;
    damagedData = r.damaged;
  }

  final LogRepository _repository;
  final DateTime Function() _clock;

  late WasteLog _log;
  WasteLog get log => _log;

  /// Set when the stored log could not be read. While set, nothing is saved.
  String? damagedData;

  String? _saveError;
  String? get saveError => _saveError;

  bool get isPersistent => _repository.isPersistent;

  /// The phone's date at the moment it is asked for, never cached.
  String today() => isoOf(_clock());

  int _sequence = 0;
  String _newId(String prefix) {
    _sequence++;
    final stamp = _clock().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// Saves [next]; returns an error sentence, or null once it is stored.
  Future<String?> _commit(WasteLog next) async {
    if (damagedData != null) {
      return 'The stored log is damaged. Copy it out or start a new log in '
          'More before adding anything.';
    }
    final ok = await _repository.save(next);
    if (!ok) {
      _saveError = _repository.isPersistent
          ? 'This phone would not store the last change. It was not saved.'
          : 'This phone gave the app no storage. Nothing can be saved.';
      notifyListeners();
      return _saveError;
    }
    _log = next;
    _saveError = null;
    notifyListeners();
    return null;
  }

  Future<String?> setKitchenName(String name) =>
      _commit(_log.copyWith(kitchenName: name.trim()));

  /// The currency can change only while the log has no entries: changing it
  /// later would relabel every past amount without converting it.
  Future<String?> setCurrency(Currency c) {
    if (_log.entries.isNotEmpty && c != _log.currency) {
      return Future.value(
        'The log already has entries in ${_log.currency.code}. The currency '
        'cannot be changed afterwards.',
      );
    }
    return _commit(_log.copyWith(currency: c));
  }

  /// Adds an item, or saves changes to one (non-empty [id]). Refuses a name
  /// already used, ignoring case, spaces and punctuation, and a unit change
  /// once the item has entries.
  Future<String?> saveItem({
    String id = '',
    required String name,
    required Unit unit,
    int? priceMinor,
  }) {
    final n = name.trim();
    if (n.isEmpty) return Future.value('Give the item a name.');
    if (normalizeName(n).isEmpty) {
      return Future.value('The name needs at least one letter or digit.');
    }
    final clash = _log.itemNamed(n);
    if (clash != null && clash.id != id) {
      return Future.value(
        '"${clash.name}" is already an item. Use it, or pick another name.',
      );
    }
    if (priceMinor != null && (priceMinor < 0 || priceMinor > maxPriceMinor)) {
      return Future.value('That price is outside what this field allows.');
    }
    if (id.isEmpty) {
      final item = Item(
        id: _newId('i'),
        name: n,
        unit: unit,
        priceMinor: priceMinor,
      );
      return _commit(_log.copyWith(items: [..._log.items, item]));
    }
    final old = _log.itemById(id);
    if (old == null) return Future.value('No such item.');
    if (old.unit != unit && _log.itemHasEntries(id)) {
      return Future.value(
        '${old.name} already has entries in ${old.unit.label}. Its unit '
        'cannot change; add a new item instead.',
      );
    }
    final next = old.copyWith(name: n, unit: unit, price: () => priceMinor);
    return _commit(
      _log.copyWith(items: [for (final i in _log.items) i.id == id ? next : i]),
    );
  }

  /// Entries of [itemId] that still count and were saved at a price other
  /// than [priceMinor] (uncosted ones included). Shown before a price
  /// change is saved, so no entry is left at the old price unmentioned.
  List<Entry> entriesNotAt(String itemId, int? priceMinor) => [
    for (final e in effectiveEntries(_log.entries))
      if (e.kind == EntryKind.waste &&
          e.itemId == itemId &&
          e.priceMinor != priceMinor)
        e,
  ];

  /// Removes an item that has never been logged.
  Future<String?> deleteItem(String id) {
    if (_log.itemHasEntries(id)) {
      return Future.value('This item has entries, so it stays in the log.');
    }
    return _commit(
      _log.copyWith(items: _log.items.where((i) => i.id != id).toList()),
    );
  }

  /// The one door into the log: validates, then appends [entries] together.
  Future<List<String>> _append(List<Entry> entries) async {
    var probe = _log;
    final today = this.today();
    for (final e in entries) {
      final problems = validateEntry(e, probe, today);
      if (problems.isNotEmpty) return problems;
      probe = probe.copyWith(entries: [...probe.entries, e]);
    }
    final err = await _commit(probe);
    return err == null ? const [] : [err];
  }

  Entry _waste({
    required String itemId,
    required int qtyMilli,
    required Reason? reason,
    required String date,
    String note = '',
    String? supersedes,
    String why = '',
    int? Function()? price,
  }) {
    final item = _log.itemById(itemId);
    return Entry(
      id: _newId('e'),
      kind: EntryKind.waste,
      date: date.trim().isEmpty ? today() : date.trim(),
      recordedAt: _clock().toUtc().toIso8601String(),
      supersedes: supersedes,
      why: why.trim(),
      itemId: itemId,
      itemName: item?.name ?? '',
      unit: item?.unit,
      qtyMilli: qtyMilli,
      priceMinor: price == null ? item?.priceMinor : price(),
      reason: reason,
      note: note.trim(),
    );
  }

  /// Logs waste, costed at the item's price right now. A blank [date]
  /// means today, read at the moment of saving.
  ///
  /// If that day was marked "nothing wasted", the mark is struck out in the
  /// same save, with the reason recorded, and the result says so.
  Future<List<String>> logWaste({
    required String itemId,
    required int qtyMilli,
    required Reason? reason,
    String date = '',
    String note = '',
  }) async {
    final e = _waste(
      itemId: itemId,
      qtyMilli: qtyMilli,
      reason: reason,
      date: date,
      note: note,
    );
    final marks = [
      for (final x in effectiveEntries(_log.entries))
        if (x.kind == EntryKind.nothingWasted && x.date == e.date) x,
    ];
    return _append([
      for (final m in marks) _void(m.id, 'Waste was logged on this day later'),
      e,
    ]);
  }

  /// Marks a day as checked with nothing thrown away.
  Future<List<String>> markNothingWasted([String date = '']) => _append([
    Entry(
      id: _newId('e'),
      kind: EntryKind.nothingWasted,
      date: date.trim().isEmpty ? today() : date.trim(),
      recordedAt: _clock().toUtc().toIso8601String(),
    ),
  ]);

  /// Replaces [originalId] with a corrected entry. The original stays in
  /// the log, marked replaced. The correction keeps the original's unit
  /// price when the item is unchanged (the price on the day of the waste);
  /// a different item is costed at that item's price now.
  Future<List<String>> correct(
    String originalId, {
    required String itemId,
    required int qtyMilli,
    required Reason? reason,
    required String date,
    String note = '',
    required String why,
  }) {
    final old = _log.entryById(originalId);
    if (old == null) return Future.value(const ['No such entry.']);
    return _append([
      _waste(
        itemId: itemId,
        qtyMilli: qtyMilli,
        reason: reason,
        date: date,
        note: note,
        supersedes: originalId,
        why: why,
        price: itemId == old.itemId ? () => old.priceMinor : null,
      ),
    ]);
  }

  Entry _void(String id, String why) => Entry(
    id: _newId('e'),
    kind: EntryKind.voided,
    date: _log.entryById(id)?.date ?? today(),
    recordedAt: _clock().toUtc().toIso8601String(),
    supersedes: id,
    why: why.trim(),
  );

  /// Strikes out an entry made in error. The original stays, marked.
  Future<List<String>> strikeOut(String entryId, String why) =>
      _append([_void(entryId, why)]);

  /// Re-costs every entry in [entries] at [priceMinor] by appending one
  /// correction each, with the reason. The originals stay, marked replaced.
  Future<List<String>> recost(
    List<Entry> entries,
    int priceMinor,
    String why,
  ) => _append([
    for (final e in entries)
      _waste(
        itemId: e.itemId,
        qtyMilli: e.qtyMilli,
        reason: e.reason,
        date: e.date,
        note: e.note,
        supersedes: e.id,
        why: why,
        price: () => priceMinor,
      ),
  ]);

  /// Deletes the whole log on this phone, damaged or not. There is no copy
  /// anywhere else, so the caller must confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    damagedData = null;
    _log = WasteLog.empty;
    _saveError = null;
    notifyListeners();
  }
}
