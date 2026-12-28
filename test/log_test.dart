import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kitchen_waste_logger/domain/analysis.dart';
import 'package:kitchen_waste_logger/domain/dates.dart';
import 'package:kitchen_waste_logger/domain/export.dart';
import 'package:kitchen_waste_logger/domain/model.dart';
import 'package:kitchen_waste_logger/domain/money.dart';
import 'package:kitchen_waste_logger/domain/replay.dart';

import 'fixtures.dart';

void main() {
  group('dates', () {
    test('weeks start on Monday', () {
      expect(weekStart('2026-12-30'), '2026-12-28');
      expect(weekStart('2026-12-28'), '2026-12-28');
      expect(weekStart('2027-01-03'), '2026-12-28');
      expect(addDays('2026-12-30', 3), '2027-01-02');
      expect(isDate('2026-02-30'), isFalse);
      expect(shortDate('2026-12-30'), 'Wed 30 Dec');
    });
  });

  group('the biggest leak (hand-worked, see fixtures.dart)', () {
    final log = sampleLog();
    final month = Summary.of(log, addDays(today, -27), today, today);

    test('costed total and leaks match the hand calculation', () {
      // 600 + 125 + 84 + 300 + 240 + 50 = ₹1,399.
      expect(formatCost(month.costMilli, Currency.inr), '₹1,399');
      final leaks = leaksOf(month, log);
      expect(leaks.map((l) => l.label).toList(), [
        'Overproduction: Veg biryani',
        'Plate waste: Veg biryani',
        'Spoilage: Rice',
        'Spoilage: Milk',
      ]);
      expect(formatCost(leaks.first.costMilli, Currency.inr), '₹840');
      expect(leaks.first.qtyMilli, 14000);
      expect(leaks[2].count, 2);
    });

    test('headline names it with its share, and its cautions', () {
      final v = biggestLeak(month, log);
      // 840 / 1399 = 60.04% -> 60.0% rounded down.
      expect(
        v.headline,
        'Biggest leak: Overproduction: Veg biryani, ₹840 (60% of costed waste)',
      );
      // Uncosted coriander is named, not silently dropped.
      expect(v.cautions.first, contains('1 entry with no price (Coriander)'));
      // 7 of 28 days logged.
      expect(v.cautions.last, startsWith('21 days of 28 have nothing logged'));
    });

    test('a tie is reported as a tie, not a pick', () {
      final tied = WasteLog(
        items: const [rice, milk],
        entries: [
          waste(rice, today, 1120, Reason.spoilage), // ₹56
          waste(milk, today, 1000, Reason.spoilage), // ₹56
        ],
      );
      final v = biggestLeak(Summary.of(tied, today, today, today), tied);
      expect(v.top.length, 2);
      expect(v.headline, contains('tie between 2'));
      expect(v.headline, contains('50% of costed waste each'));
    });

    test('nothing logged is not "no waste"', () {
      const empty = WasteLog(items: [rice]);
      final v = biggestLeak(
        Summary.of(empty, '2026-12-28', today, today),
        empty,
      );
      expect(v.headline, contains('That is not the same as no waste'));
      expect(v.cautions.single, contains('3 days of 3 have nothing logged'));
    });

    test('a day marked "nothing wasted" counts as logged', () {
      final s = Summary.of(log, '2026-12-24', '2026-12-24', today);
      expect(s.daysLogged, 1);
      expect(s.daysNotLogged, 0);
      expect(
        biggestLeak(s, log).headline,
        'No waste logged. 1 day was marked "nothing wasted".',
      );
    });

    test('all uncosted: no leak is named, and it says why', () {
      final s = Summary.of(log, today, today, today);
      final v = biggestLeak(s, log);
      expect(v.top, isEmpty);
      expect(v.headline, contains('none of the 1 entry has a price'));
      expect(uncostedLeaksOf(s, log).single.label, 'Prep & trim: Coriander');
    });

    test('a renamed item stays one leak', () {
      final renamed = log.copyWith(
        items: [
          for (final i in log.items)
            i.id == biryani.id ? i.copyWith(name: 'Biryani (veg)') : i,
        ],
      );
      final m = Summary.of(renamed, addDays(today, -27), today, today);
      final top = leaksOf(m, renamed).first;
      expect(top.itemName, 'Biryani (veg)');
      expect(top.count, 2);
    });
  });

  group('this week against the same days last week', () {
    test('compares full days Mon–Tue with Mon–Tue, not with a whole week', () {
      final c = WeekComparison.of(sampleLog(), today);
      // Wednesday is today, so not yet compared. ₹240 + ₹50 = ₹290 against
      // ₹600 + ₹125 + ₹84 = ₹809: (809-290)/809 = 64.15% -> 64.1%.
      expect(
        c.headline,
        'This week, full days (Mon–Tue): ₹290, down 64.1% on the same days '
        'last week (₹809).',
      );
      expect(c.thisWeek.to, '2026-12-29');
      expect(c.lastWeek.to, '2026-12-22');
      expect(c.cautions, isEmpty); // Wednesday's unpriced coriander waits.
    });

    test('half of today is never set against all of that day last week', () {
      // Tue 29 Dec at 11 am: Monday ₹100 on both weeks, last Tuesday ₹500,
      // and only breakfast's milk (₹84) logged today. Comparing today read
      // "₹184, down 69.3% on ₹600" with no caution.
      final log = WasteLog(
        items: const [rice, milk],
        entries: [
          waste(rice, '2026-12-21', 2000, Reason.overproduction),
          waste(rice, '2026-12-22', 10000, Reason.overproduction),
          waste(rice, '2026-12-28', 2000, Reason.overproduction),
          waste(milk, '2026-12-29', 1500, Reason.spoilage),
        ],
      );
      final c = WeekComparison.of(log, '2026-12-29');
      expect(
        c.headline,
        'This week, full days (Mon): ₹100, the same as the same days last '
        'week (₹100).',
      );
      final monday = WeekComparison.of(log, '2026-12-28');
      expect(monday.headline, startsWith('No full day this week yet'));
      expect(monday.thisWeek.costed, isEmpty);
    });

    test('fewer days logged this week is flagged next to a drop', () {
      final log = sampleLog();
      final missing = log.copyWith(
        entries: log.entries.where((e) => e.date != '2026-12-29').toList(),
      );
      final c = WeekComparison.of(missing, today);
      expect(c.headline, contains('down'));
      expect(
        c.cautions.first,
        contains('Fewer days logged this week (1 of 2)'),
      );
    });

    test('weekly rows start at the first logged week', () {
      final weeks = weeklySummaries(sampleLog(), today);
      expect(weeks.map((w) => w.from), ['2026-12-28', '2026-12-21']);
      expect(weeks.first.daysCounted, 3);
      expect(weeks.last.daysCounted, 7);
      expect(weeks.last.daysNotLogged, 3); // Fri, Sat, Sun.
    });
  });

  group('append-only replay', () {
    final log = sampleLog();
    final fix = waste(
      rice,
      '2026-12-21',
      1500,
      Reason.spoilage,
      id: 'r1fix',
      supersedes: 'r1',
      why: 'typed 2.5 for 1.5',
    );
    final corrected = log.copyWith(entries: [...log.entries, fix]);

    test(
      'a correction replaces the original in totals; the original stays',
      () {
        final m = Summary.of(corrected, addDays(today, -27), today, today);
        // 1399 - 125 + 75 = ₹1,349.
        expect(formatCost(m.costMilli, Currency.inr), '₹1,349');
        expect(
          statusOf(log.entries[1], corrected.entries),
          EntryStatus.replaced,
        );
        expect(corrected.entries.length, log.entries.length + 1);
      },
    );

    test('a correction stored out of order gives the same totals', () {
      final shuffled = corrected.copyWith(
        entries: [fix, ...corrected.entries.reversed.where((e) => e != fix)],
      );
      final a = Summary.of(corrected, '2026-12-01', today, today).costMilli;
      final b = Summary.of(shuffled, '2026-12-01', today, today).costMilli;
      expect(b, a);
    });

    test('an entry already replaced cannot be corrected again', () {
      final again = waste(
        rice,
        '2026-12-21',
        1000,
        Reason.spoilage,
        supersedes: 'r1',
        why: 'again',
      );
      expect(
        validateEntry(again, corrected, today).single,
        contains('already corrected or struck out'),
      );
      // Its latest version can be.
      final ok = waste(
        rice,
        '2026-12-21',
        1000,
        Reason.spoilage,
        supersedes: 'r1fix',
        why: 'weighed again',
      );
      expect(validateEntry(ok, corrected, today), isEmpty);
    });

    test('the gate refuses a future date, no reason, no quantity', () {
      final bad = Entry(
        id: 'x',
        kind: EntryKind.waste,
        date: '2026-12-31',
        recordedAt: '',
        itemId: rice.id,
        itemName: 'Rice',
        unit: Unit.kg,
      );
      expect(validateEntry(bad, log, today), [
        '2026-12-31 is in the future. Today is 2026-12-30.',
        'Pick a reason.',
        'Enter how much was thrown away.',
      ]);
    });

    test('a correction or strike-out needs a reason', () {
      final v = Entry(
        id: 'v',
        kind: EntryKind.voided,
        date: today,
        recordedAt: '',
        supersedes: 'c1',
      );
      expect(validateEntry(v, log, today), ['Say why it is being struck out.']);
    });

    test('a day with waste cannot also be marked nothing wasted', () {
      expect(
        validateEntry(nothing('2026-12-28'), log, today).single,
        contains('Waste is already logged on 2026-12-28'),
      );
    });

    test('the stored form round-trips and refuses anything else', () {
      final back = WasteLog.fromJson(corrected.toJson());
      expect(back.entries.length, corrected.entries.length);
      expect(back.entries.last.supersedes, 'r1');
      expect(toCsv(back), toCsv(corrected));
      expect(
        () => WasteLog.fromJson({'format': 'other'}),
        throwsFormatException,
      );
      final cut = corrected.toJson()..remove('entries');
      expect(() => WasteLog.fromJson(cut), throwsFormatException);
      expect(() => WasteLog.fromJson([]), throwsFormatException);
    });

    test('a stored negative quantity or price is refused, not subtracted', () {
      // -10 portions of biryani loaded and turned ₹1,399 into ₹199.
      Map<String, Object?> damaged(String key, int value) {
        final j = jsonDecode(jsonEncode(sampleLog().toJson())) as Map;
        ((j['entries'] as List).first as Map)[key] = value;
        return j.cast<String, Object?>();
      }

      expect(
        () => WasteLog.fromJson(damaged('qty', -10000)),
        throwsFormatException,
      );
      expect(() => WasteLog.fromJson(damaged('qty', 0)), throwsFormatException);
      expect(
        () => WasteLog.fromJson(damaged('price', -6000)),
        throwsFormatException,
      );
      final item = jsonDecode(jsonEncode(sampleLog().toJson())) as Map;
      ((item['items'] as List).first as Map)['price'] = -5000;
      expect(
        () => WasteLog.fromJson(item.cast<String, Object?>()),
        throwsFormatException,
      );
    });
  });

  group('export', () {
    test('CSV keeps replaced rows, marks them, and quotes safely', () {
      final log = sampleLog();
      final withNote = log.copyWith(
        entries: [
          ...log.entries,
          waste(rice, today, 100, Reason.other, id: 'x1'),
          Entry(
            id: 'x2',
            kind: EntryKind.voided,
            date: today,
            recordedAt: 't',
            supersedes: 'x1',
            why: '=HYPERLINK("bad"), typo',
          ),
        ],
      );
      final csv = toCsv(withNote).split('\r\n');
      expect(csv.first, startsWith('entry_id,status,kind,event_date'));
      expect(
        csv[1],
        'b1,counts,waste,2026-12-21,2026-12-21T15:00:00.000Z,'
        'Veg biryani,portion,10,Overproduction,60.00,INR,600.00,,,',
      );
      expect(
        csv.firstWhere((r) => r.startsWith('x1,')),
        contains('struck out'),
      );
      expect(csv.firstWhere((r) => r.startsWith('c1,')), contains(',,INR,,'));
      expect(
        csv.firstWhere((r) => r.startsWith('x2,')),
        endsWith('"\'=HYPERLINK(""bad""), typo"'),
      );
    });

    test('summary text carries the cautions with the totals', () {
      final t = summaryText(sampleLog(), today);
      expect(t, contains('down 64.1%'));
      expect(t, contains('Costed waste: ₹1,399'));
      expect(t, contains('! 1 entry with no price (Coriander)'));
      expect(
        t,
        contains('- Overproduction: Veg biryani: ₹840 (14 portion, 2x)'),
      );
    });
  });
}
