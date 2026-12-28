import 'package:flutter_test/flutter_test.dart';
import 'package:kitchen_waste_logger/data/log_repository.dart';
import 'package:kitchen_waste_logger/data/log_store.dart';
import 'package:kitchen_waste_logger/domain/analysis.dart';
import 'package:kitchen_waste_logger/domain/model.dart';
import 'package:kitchen_waste_logger/domain/money.dart';
import 'package:kitchen_waste_logger/domain/names.dart';
import 'package:kitchen_waste_logger/domain/replay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FailingRepository extends LogRepository {
  FailingRepository(super.prefs);
  @override
  Future<bool> save(WasteLog log) async => false;
}

DateTime clock = DateTime(2026, 12, 30, 21, 15);

Future<LogStore> freshStore() async {
  SharedPreferences.setMockInitialValues({});
  return LogStore(
    LogRepository(await SharedPreferences.getInstance()),
    clock: () => clock,
  );
}

void main() {
  setUp(() => clock = DateTime(2026, 12, 30, 21, 15));

  test('the log survives a restart', () async {
    final store = await freshStore();
    await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
    final rice = store.log.items.single;
    expect(
      await store.logWaste(
        itemId: rice.id,
        qtyMilli: 2500,
        reason: Reason.spoilage,
      ),
      isEmpty,
    );
    final prefs = await SharedPreferences.getInstance();
    final again = LogStore(LogRepository(prefs), clock: () => clock);
    final e = again.log.entries.single;
    expect(e.date, '2026-12-30', reason: 'blank date = today at saving');
    expect(e.recordedAt, startsWith('2026-12-30'));
    expect(formatCost(e.costMilliMinor!, Currency.inr), '₹125');
  });

  test('"today" is read at the moment of saving, not when opened', () async {
    final store = await freshStore();
    await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
    clock = DateTime(2026, 12, 31, 0, 5); // past midnight, app still open
    await store.logWaste(
      itemId: store.log.items.single.id,
      qtyMilli: 1000,
      reason: Reason.spoilage,
    );
    expect(store.log.entries.single.date, '2026-12-31');
  });

  test(
    'a damaged log is refused, not opened empty, and never overwritten',
    () async {
      for (final raw in [
        '',
        '{"format":"openmsme-kitchen-waste-log-v1","items":[',
        '{"entries":[]}',
      ]) {
        SharedPreferences.setMockInitialValues({LogRepository.storageKey: raw});
        final prefs = await SharedPreferences.getInstance();
        final store = LogStore(LogRepository(prefs));
        expect(store.damagedData, raw);
        final err = await store.saveItem(name: 'Rice', unit: Unit.kg);
        expect(err, contains('damaged'));
        expect(prefs.getString(LogRepository.storageKey), raw);
      }
    },
  );

  test('a failed save leaves memory as it was and says so', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LogStore(
      FailingRepository(await SharedPreferences.getInstance()),
    );
    final err = await store.saveItem(name: 'Rice', unit: Unit.kg);
    expect(err, contains('would not store'));
    expect(store.log.items, isEmpty);
    expect(store.saveError, isNotNull);
  });

  test('one item typed two ways is refused; look-alikes are found', () async {
    final store = await freshStore();
    await store.saveItem(name: 'Tomato', unit: Unit.kg);
    expect(
      await store.saveItem(name: ' tomato. ', unit: Unit.kg),
      contains('"Tomato" is already an item'),
    );
    expect(store.log.items.length, 1);
    expect(lookAlikes('Tomatoes', ['Tomato', 'Onion']), ['Tomato']);
    expect(lookAlikes('Tamato', ['Tomato']), ['Tomato']);
    expect(lookAlikes('Onion', ['Tomato']), isEmpty);
  });

  test('a unit cannot change once an item has entries', () async {
    final store = await freshStore();
    await store.saveItem(name: 'Paneer', unit: Unit.kg, priceMinor: 40000);
    final p = store.log.items.single;
    await store.logWaste(itemId: p.id, qtyMilli: 250, reason: Reason.spoilage);
    final err = await store.saveItem(
      id: p.id,
      name: 'Paneer',
      unit: Unit.g,
      priceMinor: 40000,
    );
    expect(err, contains('cannot change'));
    expect(store.log.items.single.unit, Unit.kg);
  });

  test('the currency is fixed once there are entries', () async {
    final store = await freshStore();
    expect(await store.setCurrency(Currency.php), isNull);
    await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
    await store.logWaste(
      itemId: store.log.items.single.id,
      qtyMilli: 1000,
      reason: Reason.spoilage,
    );
    expect(
      await store.setCurrency(Currency.inr),
      contains('cannot be changed'),
    );
    expect(store.log.currency, Currency.php);
  });

  group('price changes (trap: a value that rewrites history)', () {
    late LogStore store;
    late Item rice;
    setUp(() async {
      store = await freshStore();
      await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 4000);
      rice = store.log.items.single;
      await store.logWaste(
        itemId: rice.id,
        qtyMilli: 2000,
        reason: Reason.spoilage,
      );
      await store.logWaste(
        itemId: rice.id,
        qtyMilli: 1000,
        reason: Reason.plate,
      );
    });

    test('entries keep the price they were saved at', () async {
      await store.saveItem(
        id: rice.id,
        name: 'Rice',
        unit: Unit.kg,
        priceMinor: 5000,
      );
      final m = Summary.of(store.log, '2026-12-01', '2026-12-30', '2026-12-30');
      expect(formatCost(m.costMilli, Currency.inr), '₹120'); // 3 kg × ₹40
    });

    test('the entries at another price are named before saving', () {
      final left = store.entriesNotAt(rice.id, 5000);
      expect(left.length, 2);
      expect(store.entriesNotAt(rice.id, 4000), isEmpty);
    });

    test('re-costing adds corrections; the originals stay marked', () async {
      await store.saveItem(
        id: rice.id,
        name: 'Rice',
        unit: Unit.kg,
        priceMinor: 5000,
      );
      final left = store.entriesNotAt(rice.id, 5000);
      expect(
        await store.recost(left, 5000, 'price was ₹50/kg, not ₹40'),
        isEmpty,
      );
      expect(store.log.entries.length, 4);
      final m = Summary.of(store.log, '2026-12-01', '2026-12-30', '2026-12-30');
      expect(formatCost(m.costMilli, Currency.inr), '₹150');
      expect(
        store.log.entries.take(2).map((e) => statusOf(e, store.log.entries)),
        everyElement(EntryStatus.replaced),
      );
    });

    test('a quantity correction keeps the price of the day', () async {
      await store.saveItem(
        id: rice.id,
        name: 'Rice',
        unit: Unit.kg,
        priceMinor: 5000,
      );
      final first = store.log.entries.first;
      expect(
        await store.correct(
          first.id,
          itemId: rice.id,
          qtyMilli: 1500,
          reason: Reason.spoilage,
          date: first.date,
          why: 'weighed again',
        ),
        isEmpty,
      );
      expect(store.log.entries.last.priceMinor, 4000);
      expect(store.log.entries.last.supersedes, first.id);
    });

    test('an uncosted entry is costed only by an explicit re-cost', () async {
      await store.saveItem(name: 'Coriander', unit: Unit.kg);
      final c = store.log.itemNamed('coriander')!;
      await store.logWaste(itemId: c.id, qtyMilli: 500, reason: Reason.trim);
      await store.saveItem(
        id: c.id,
        name: 'Coriander',
        unit: Unit.kg,
        priceMinor: 8000,
      );
      expect(store.log.entries.last.priceMinor, isNull);
      final left = store.entriesNotAt(c.id, 8000);
      expect(left.single.priceMinor, isNull);
      await store.recost(left, 8000, 'price entered');
      expect(store.log.entries.last.priceMinor, 8000);
    });
  });

  test(
    'waste on a "nothing wasted" day strikes the mark out, visibly',
    () async {
      final store = await freshStore();
      await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
      expect(await store.markNothingWasted(), isEmpty);
      expect(await store.markNothingWasted(), [
        '2026-12-30 is already marked "nothing wasted".',
      ]);
      await store.logWaste(
        itemId: store.log.items.single.id,
        qtyMilli: 1000,
        reason: Reason.mistake,
      );
      final mark = store.log.entries.first;
      expect(statusOf(mark, store.log.entries), EntryStatus.struckOut);
      expect(replacementOf(mark, store.log.entries)!.why, contains('later'));
      final s = Summary.of(store.log, '2026-12-30', '2026-12-30', '2026-12-30');
      expect(s.nothingDays, isEmpty);
      expect(s.wasteDays, {'2026-12-30'});
    },
  );

  test(
    'items with entries stay; delete everything empties the phone',
    () async {
      final store = await freshStore();
      await store.saveItem(name: 'Rice', unit: Unit.kg);
      final id = store.log.items.single.id;
      await store.logWaste(itemId: id, qtyMilli: 1000, reason: Reason.other);
      expect(await store.deleteItem(id), contains('stays'));
      await store.deleteEverything();
      expect(store.log.entries, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LogRepository.storageKey), isNull);
    },
  );
}
