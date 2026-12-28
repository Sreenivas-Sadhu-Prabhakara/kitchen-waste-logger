/// The waste log: the kitchen's items with their cost per unit, and an
/// append-only list of entries.
///
/// Immutable values. Nothing here edits or deletes an entry: a correction
/// or a strike-out is a new entry that names the one it replaces.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'money.dart';
import 'names.dart';

/// The unit an item is weighed or counted in. One per item, fixed once the
/// item has entries, so a quantity can never be read in the wrong unit.
enum Unit {
  kg('kg'),
  g('g'),
  l('L'),
  ml('ml'),
  portion('portion'),
  piece('pcs');

  const Unit(this.label);
  final String label;

  static Unit fromName(Object? n) => Unit.values.firstWhere(
    (u) => u.name == n,
    orElse: () => throw FormatException('unknown unit $n'),
  );
}

/// Why it was thrown away. There is no default: a reason picked for the
/// cook would fill the breakdown with whatever the default was.
enum Reason {
  spoilage('Spoilage', 'Spoiled or past its date before use'),
  overproduction('Overproduction', 'Cooked or prepped, never sold'),
  plate('Plate waste', 'Left on customers’ plates'),
  trim('Prep & trim', 'Peel, bones, trimmings'),
  mistake('Mistake', 'Burnt, dropped, wrong order'),
  other('Other', 'Anything else: say what in the note');

  const Reason(this.label, this.help);
  final String label;
  final String help;

  static Reason fromName(Object? n) => Reason.values.firstWhere(
    (r) => r.name == n,
    orElse: () => throw FormatException('unknown reason $n'),
  );
}

/// One item the kitchen throws away: an ingredient or a prepared dish.
class Item {
  const Item({
    required this.id,
    required this.name,
    required this.unit,
    this.priceMinor,
  });

  final String id;
  final String name;
  final Unit unit;

  /// Cost of one [unit], in minor units: the purchase price for an
  /// ingredient, the recipe cost for a dish. `null` until the kitchen
  /// enters it; entries saved meanwhile are uncosted, and say so.
  final int? priceMinor;

  Item copyWith({String? name, Unit? unit, int? Function()? price}) => Item(
    id: id,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    priceMinor: price == null ? priceMinor : price(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'unit': unit.name,
    'price': priceMinor,
  };

  static Item fromJson(Map<String, Object?> j) => Item(
    id: j['id'] as String,
    name: j['name'] as String,
    unit: Unit.fromName(j['unit']),
    priceMinor: _price(j['price'] as int?),
  );
}

enum EntryKind {
  /// Something was thrown away.
  waste,

  /// The kitchen checked and threw nothing away that day. Without it, a day
  /// nobody logged would look the same as a day with no waste.
  nothingWasted,

  /// Strikes out an entry made in error. Holds no quantity.
  voided,
}

class Entry {
  const Entry({
    required this.id,
    required this.kind,
    required this.date,
    required this.recordedAt,
    this.supersedes,
    this.why = '',
    this.itemId = '',
    this.itemName = '',
    this.unit,
    this.qtyMilli = 0,
    this.priceMinor,
    this.reason,
    this.note = '',
  });

  final String id;
  final EntryKind kind;

  /// The day the waste happened, as the kitchen states it (yyyy-mm-dd).
  final String date;

  /// When the phone saved this entry (UTC, ISO 8601). Never typed.
  final String recordedAt;

  /// The entry this one corrects or strikes out.
  final String? supersedes;

  /// Why a correction or strike-out was made. Required for both.
  final String why;

  final String itemId;

  /// The item's name and unit when this entry was saved, so the log still
  /// reads right after an item is renamed.
  final String itemName;
  final Unit? unit;

  /// Thousandths of [unit]: 2.5 kg is 2500.
  final int qtyMilli;

  /// The unit price this entry was costed at, copied in when it was saved.
  /// Changing the item's price later does not change it. `null` = uncosted.
  final int? priceMinor;
  final Reason? reason;
  final String note;

  bool get isCorrection => supersedes != null && kind != EntryKind.voided;

  /// Thousandths of a minor unit, or `null` when uncosted.
  int? get costMilliMinor =>
      priceMinor == null ? null : costMilli(qtyMilli, priceMinor!);

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'date': date,
    'recordedAt': recordedAt,
    if (supersedes != null) 'supersedes': supersedes,
    if (why.isNotEmpty) 'why': why,
    if (kind == EntryKind.waste) ...{
      'itemId': itemId,
      'itemName': itemName,
      'unit': unit!.name,
      'qty': qtyMilli,
      'price': priceMinor,
      'reason': reason!.name,
    },
    if (note.isNotEmpty) 'note': note,
  };

  static Entry fromJson(Map<String, Object?> j) {
    final kind = EntryKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => throw FormatException('unknown entry kind ${j['kind']}'),
    );
    final waste = kind == EntryKind.waste;
    // A stored negative quantity would quietly subtract from every total.
    if (waste && (j['qty'] as int) <= 0) {
      throw FormatException('entry ${j['id']} has quantity ${j['qty']}');
    }
    return Entry(
      id: j['id'] as String,
      kind: kind,
      date: j['date'] as String,
      recordedAt: j['recordedAt'] as String,
      supersedes: j['supersedes'] as String?,
      why: j['why'] as String? ?? '',
      itemId: waste ? j['itemId'] as String : '',
      itemName: waste ? j['itemName'] as String : '',
      unit: waste ? Unit.fromName(j['unit']) : null,
      qtyMilli: waste ? j['qty'] as int : 0,
      priceMinor: waste ? _price(j['price'] as int?) : null,
      reason: waste ? Reason.fromName(j['reason']) : null,
      note: j['note'] as String? ?? '',
    );
  }
}

int? _price(int? minor) => minor == null || minor >= 0
    ? minor
    : throw FormatException('negative price $minor');

class WasteLog {
  const WasteLog({
    this.kitchenName = '',
    this.currency = Currency.inr,
    this.items = const [],
    this.entries = const [],
  });

  static const WasteLog empty = WasteLog();

  /// Tag of the stored format. A file with any other tag is refused.
  static const String format = 'openmsme-kitchen-waste-log-v1';

  final String kitchenName;
  final Currency currency;
  final List<Item> items;

  /// In the order they were saved. Never edited, never shortened.
  final List<Entry> entries;

  Item? itemById(String id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// The item with this name, ignoring case, spaces and punctuation.
  Item? itemNamed(String name) {
    for (final i in items) {
      if (sameName(i.name, name)) return i;
    }
    return null;
  }

  Entry? entryById(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  bool itemHasEntries(String itemId) => entries.any((e) => e.itemId == itemId);

  WasteLog copyWith({
    String? kitchenName,
    Currency? currency,
    List<Item>? items,
    List<Entry>? entries,
  }) => WasteLog(
    kitchenName: kitchenName ?? this.kitchenName,
    currency: currency ?? this.currency,
    items: items ?? this.items,
    entries: entries ?? this.entries,
  );

  Map<String, Object?> toJson() => {
    'format': format,
    'kitchenName': kitchenName,
    'currency': currency.code,
    'items': [for (final i in items) i.toJson()],
    'entries': [for (final e in entries) e.toJson()],
  };

  /// Reads a stored log. Throws [FormatException] on anything that is not
  /// a complete log in this format, so a damaged file is never opened as an
  /// empty or partial one.
  static WasteLog fromJson(Object? json) {
    if (json is! Map) throw const FormatException('not a waste log');
    final j = json.cast<String, Object?>();
    if (j['format'] != format) {
      throw FormatException('unknown format ${j['format']}');
    }
    try {
      List<Map<String, Object?>> list(String key) => [
        for (final e in j[key] as List) (e as Map).cast<String, Object?>(),
      ];
      return WasteLog(
        kitchenName: j['kitchenName'] as String? ?? '',
        currency: Currency.fromCode(j['currency']),
        items: list('items').map(Item.fromJson).toList(),
        entries: list('entries').map(Entry.fromJson).toList(),
      );
    } on TypeError {
      throw const FormatException('damaged waste log');
    }
  }
}
