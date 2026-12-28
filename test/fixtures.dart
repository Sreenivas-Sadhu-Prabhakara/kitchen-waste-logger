import 'package:kitchen_waste_logger/domain/model.dart';

/// Wednesday. This week runs Mon 28 Dec 2026 to Sun 3 Jan 2027.
const String today = '2026-12-30';

const Item rice = Item(
  id: 'i-rice',
  name: 'Rice',
  unit: Unit.kg,
  priceMinor: 5000,
);
const Item biryani = Item(
  id: 'i-biryani',
  name: 'Veg biryani',
  unit: Unit.portion,
  priceMinor: 6000,
);
const Item milk = Item(
  id: 'i-milk',
  name: 'Milk',
  unit: Unit.l,
  priceMinor: 5600,
);

/// Never priced.
const Item coriander = Item(id: 'i-cor', name: 'Coriander', unit: Unit.kg);

var _n = 0;

Entry waste(
  Item item,
  String date,
  int qtyMilli,
  Reason reason, {
  String? id,
  String? supersedes,
  String why = '',
  int? Function()? price,
}) => Entry(
  id: id ?? 'e${_n++}',
  kind: EntryKind.waste,
  date: date,
  recordedAt: '${date}T15:00:00.000Z',
  supersedes: supersedes,
  why: why,
  itemId: item.id,
  itemName: item.name,
  unit: item.unit,
  qtyMilli: qtyMilli,
  priceMinor: price == null ? item.priceMinor : price(),
  reason: reason,
);

Entry nothing(String date) => Entry(
  id: 'e${_n++}',
  kind: EntryKind.nothingWasted,
  date: date,
  recordedAt: '${date}T22:00:00.000Z',
);

/// Hand-worked totals are in the tests that use this.
///
/// Last week (Mon 21 – Wed 23 costed ₹1,109; Thu 24 nothing wasted):
///   Mon 21  Veg biryani 10 portions, overproduction  10 × ₹60  = ₹600
///   Mon 21  Rice 2.5 kg, spoilage                    2.5 × ₹50 = ₹125
///   Tue 22  Milk 1.5 L, spoilage                     1.5 × ₹56 = ₹84
///   Wed 23  Veg biryani 5 portions, plate waste      5 × ₹60   = ₹300
/// This week so far (Mon 28 – Wed 30; full days Mon–Tue costed ₹290):
///   Mon 28  Veg biryani 4 portions, overproduction   4 × ₹60   = ₹240
///   Tue 29  Rice 1 kg, spoilage                      1 × ₹50   = ₹50
///   Wed 30  Coriander 0.5 kg, prep & trim            no price
WasteLog sampleLog() => WasteLog(
  kitchenName: 'Test Canteen',
  items: const [rice, biryani, milk, coriander],
  entries: [
    waste(biryani, '2026-12-21', 10000, Reason.overproduction, id: 'b1'),
    waste(rice, '2026-12-21', 2500, Reason.spoilage, id: 'r1'),
    waste(milk, '2026-12-22', 1500, Reason.spoilage, id: 'm1'),
    waste(biryani, '2026-12-23', 5000, Reason.plate, id: 'b2'),
    nothing('2026-12-24'),
    waste(biryani, '2026-12-28', 4000, Reason.overproduction, id: 'b3'),
    waste(rice, '2026-12-29', 1000, Reason.spoilage, id: 'r2'),
    waste(coriander, '2026-12-30', 500, Reason.trim, id: 'c1'),
  ],
);
