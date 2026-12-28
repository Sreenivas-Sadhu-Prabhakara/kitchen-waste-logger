import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitchen_waste_logger/data/log_repository.dart';
import 'package:kitchen_waste_logger/data/log_store.dart';
import 'package:kitchen_waste_logger/domain/model.dart';
import 'package:kitchen_waste_logger/domain/replay.dart';
import 'package:kitchen_waste_logger/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The real app, store and screens over the test storage plugin, on a
/// 390x844 phone, at normal text size and at 1.3x. Any overflow or
/// exception fails the test.
Future<LogStore> pumpApp(WidgetTester tester, double textScale) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({});
  final store = LogStore(
    LogRepository(await SharedPreferences.getInstance()),
    clock: () => DateTime(2026, 12, 30, 21, 15),
  );
  await tester.pumpWidget(WasteLoggerApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

/// Scrolls the page's list until [f] is built, then onto the screen.
Future<void> reveal(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    final list = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.fling(list, const Offset(0, 5000), 8000);
    await tester.pumpAndSettle();
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 200, scrollable: list);
    }
  }
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await reveal(tester, f);
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, String label, String value) async {
  final f = find.widgetWithText(TextField, label);
  await reveal(tester, f);
  await tester.enterText(f.last, value);
  await tester.pump();
}

void clearSnack(WidgetTester tester) => tester
    .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
    .removeCurrentSnackBar();

Future<void> addItem(
  WidgetTester tester,
  String name,
  String unit,
  String price,
) async {
  await tapText(tester, 'Add item');
  await fill(tester, 'Item name', name);
  await tester.tap(find.byType(DropdownButtonFormField<Unit>));
  await tester.pumpAndSettle();
  await tester.tap(find.text(unit).last);
  await tester.pumpAndSettle();
  if (price.isNotEmpty) {
    await fill(tester, 'Cost per $unit (optional)', price);
  }
  await tapText(tester, 'Save item');
}

Future<void> walkEveryScreen(WidgetTester tester, double scale) async {
  final store = await pumpApp(tester, scale);

  // A new log opens on Items.
  expect(find.text('Add item'), findsOneWidget);
  await addItem(tester, 'Rice', 'kg', '50');
  await addItem(tester, 'Veg biryani', 'portion', '60');
  await addItem(tester, 'Coriander', 'kg', '');
  expect(store.log.items.length, 3);
  expect(find.text('1 item has no price'), findsOneWidget);

  // One item typed two ways is refused, and look-alikes are shown.
  await tapText(tester, 'Add item');
  await fill(tester, 'Item name', 'Rices');
  await tester.pumpAndSettle();
  expect(find.text('Looks like: Rice'), findsOneWidget);
  await fill(tester, 'Item name', ' rice.');
  await tester.tap(find.byType(DropdownButtonFormField<Unit>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('kg').last);
  await tester.pumpAndSettle();
  await tapText(tester, 'Save item');
  expect(find.textContaining('"Rice" is already an item'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(store.log.items.length, 3);

  // Log: 2.5 kg rice, spoilage, with the cost shown before saving.
  await tapText(tester, 'Log');
  await tapText(tester, 'Rice (kg)');
  await fill(tester, 'Quantity in kg', '1,5');
  await tester.pumpAndSettle();
  expect(find.textContaining('decimal comma'), findsOneWidget);
  await fill(tester, 'Quantity in kg', '2.5');
  await tester.pumpAndSettle();
  expect(find.text('= ₹125'), findsOneWidget);
  // No reason picked: refused.
  await tapText(tester, 'Save to the log');
  expect(find.text('Pick a reason.'), findsOneWidget);
  await tapText(tester, 'Spoilage');
  await tapText(tester, 'Save to the log');
  expect(store.log.entries.length, 1);
  expect(find.textContaining('Saved: 2.5 kg Rice'), findsOneWidget);
  clearSnack(tester);
  // Nothing carries over.
  expect(
    tester
        .widget<TextField>(find.widgetWithText(TextField, 'Quantity'))
        .controller!
        .text,
    '',
  );

  // Ten portions of biryani, overproduction; coriander with no price.
  await tapText(tester, 'Veg biryani (portion)');
  await fill(tester, 'Quantity in portion', '10');
  await tapText(tester, 'Overproduction');
  await tapText(tester, 'Save to the log');
  clearSnack(tester);
  await tapText(tester, 'Coriander (kg)');
  await fill(tester, 'Quantity in kg', '0.5');
  await tester.pumpAndSettle();
  expect(find.text('Coriander has no price'), findsOneWidget);
  await tapText(tester, 'Prep & trim');
  await tapText(tester, 'Save to the log');
  clearSnack(tester);

  // A quantity 10x the largest so far asks first (grams typed into kg).
  await tapText(tester, 'Rice (kg)');
  await fill(tester, 'Quantity in kg', '250');
  await tapText(tester, 'Mistake');
  await tapText(tester, 'Save to the log');
  expect(find.text('Is 250 kg right?'), findsOneWidget);
  await tapText(tester, 'Cancel');
  expect(store.log.entries.length, 3);

  // Correct the rice entry: 2.5 -> 1.5 kg.
  await fill(tester, 'Quantity in kg', '');
  await tapText(tester, '2.5 kg Rice · Spoilage · ₹125');
  expect(find.text('Entry'), findsOneWidget);
  await tapText(tester, 'Correct this entry');
  await fill(tester, 'Quantity in kg', '1.5');
  await tapText(tester, 'Save correction');
  expect(find.text('Say why it is being corrected.'), findsOneWidget);
  await fill(
    tester,
    'Why is it being corrected? (required)',
    'typed 2.5 for 1.5',
  );
  await tapText(tester, 'Save correction');
  clearSnack(tester);
  expect(find.text('This entry was replaced by a correction'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();

  // History shows the replaced original.
  await tapText(tester, 'Every entry (4)');
  expect(find.textContaining('REPLACED BY A CORRECTION'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();

  // Trends: ₹75 + ₹600 costed; biryani overproduction is the leak.
  await tapText(tester, 'Trends');
  expect(find.textContaining('costed waste ₹675'), findsOneWidget);
  expect(
    find.text(
      'Biggest leak: Overproduction: Veg biryani, ₹600 (88.8% of costed waste)',
    ),
    findsOneWidget,
  );
  expect(
    find.textContaining('1 entry with no price (Coriander)'),
    findsWidgets,
  );
  await reveal(tester, find.text('Not ranked: no price'));
  // Everything was logged today, which is not compared until it is over.
  await reveal(
    tester,
    find.textContaining('No costed waste this week (Mon–Tue)'),
  );
  await tapText(tester, 'This week');
  await tapText(tester, 'Last week');
  expect(find.textContaining('Nothing logged in this period'), findsOneWidget);

  // Items: a price change names the past entries and can re-cost them.
  await tapText(tester, 'Items');
  await tapText(tester, 'Rice');
  expect(
    find.textContaining('Fixed: this item already has entries'),
    findsOneWidget,
  );
  await fill(tester, 'Cost per kg (optional)', '60');
  await tapText(tester, 'Save item');
  expect(find.text('Re-cost 1 past entry?'), findsOneWidget);
  await tapText(tester, 'Re-cost 1');
  final live = effectiveEntries(
    store.log.entries,
  ).where((e) => e.itemName == 'Rice').single;
  expect(live.priceMinor, 6000);
  expect(live.qtyMilli, 1500);

  // More: copy out, surplus food, limits.
  await tapText(tester, 'More');
  await tapText(tester, 'Copy weekly summary');
  clearSnack(tester);
  await tapText(tester, 'Copy every entry as CSV');
  clearSnack(tester);
  await reveal(tester, find.textContaining('Save Food Share Food'));
  await reveal(tester, find.textContaining('not tamper-evident'));
  expect(
    find.textContaining('Fixed: the log already has entries in INR'),
    findsOneWidget,
  );
}

void main() {
  testWidgets(
    'every screen at 390x844, text 1.0',
    (t) => walkEveryScreen(t, 1.0),
  );
  testWidgets(
    'every screen at 390x844, text 1.3',
    (t) => walkEveryScreen(t, 1.3),
  );

  testWidgets('nothing wasted today is a deliberate, confirmed mark', (
    tester,
  ) async {
    final store = await pumpApp(tester, 1.0);
    await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
    await tester.pumpAndSettle();
    await tapText(tester, 'Log');
    expect(find.text('Nothing logged today yet.'), findsOneWidget);
    await tapText(tester, 'Nothing wasted today');
    await tapText(tester, 'Mark nothing wasted');
    expect(store.log.entries.single.kind, EntryKind.nothingWasted);
    expect(find.text('Nothing wasted'), findsOneWidget);
  });

  testWidgets('a quantity with junk in it is refused, not filtered', (
    tester,
  ) async {
    // The field used to drop characters: "1/2" kg became 12 kg (₹600).
    final store = await pumpApp(tester, 1.0);
    await store.saveItem(name: 'Rice', unit: Unit.kg, priceMinor: 5000);
    await tester.pumpAndSettle();
    await tapText(tester, 'Log');
    await tapText(tester, 'Rice (kg)');
    for (final junk in ['1/2', '-2', '2.5kg']) {
      await fill(tester, 'Quantity in kg', junk);
      await tester.pumpAndSettle();
      expect(find.textContaining('"$junk" is not a number'), findsOneWidget);
      expect(find.textContaining('= ₹'), findsNothing);
    }
    await tapText(tester, 'Spoilage');
    await tapText(tester, 'Save to the log');
    expect(store.log.entries, isEmpty);
  });

  testWidgets('a damaged log is shown as damaged and blocks entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      LogRepository.storageKey: '{"format":"openmsme-kitchen-waste-log-v1"',
    });
    final store = LogStore(
      LogRepository(await SharedPreferences.getInstance()),
    );
    await tester.pumpWidget(WasteLoggerApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('The saved log could not be read'), findsOneWidget);
    await tapText(tester, 'More');
    expect(find.text('Copy the damaged data'), findsOneWidget);
  });
}
