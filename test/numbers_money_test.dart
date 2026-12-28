import 'package:flutter_test/flutter_test.dart';
import 'package:kitchen_waste_logger/domain/money.dart';
import 'package:kitchen_waste_logger/domain/numbers.dart';

void main() {
  group('typed numbers (trap: stripping every comma)', () {
    int? qty(String s) => parseDecimal(s, 3).value;

    test('plain and decimal numbers read exactly', () {
      expect(qty('2.5'), 2500);
      expect(qty('0.250'), 250);
      expect(qty('.5'), 500);
      expect(qty('12'), 12000);
    });

    test('Indian and international grouping both accepted', () {
      expect(qty('1,00,000'), 100000000);
      expect(qty('12,34,567'), 1234567000);
      expect(qty('100,000'), 100000000);
      expect(qty('1,234.5'), 1234500);
    });

    test('a decimal comma is refused and the message says what was typed', () {
      final r = parseDecimal('1,5', 3);
      expect(r.isOk, isFalse);
      expect(r.error, contains('"1,5"'));
      expect(r.error, contains('decimal comma'));
      expect(parseDecimal('80,50', 2).isOk, isFalse);
    });

    test('a misplaced group is refused, never read as 10,000', () {
      final r = parseDecimal('1,00,00', 2);
      expect(r.isOk, isFalse);
      expect(r.error, contains('not a well-formed number'));
      expect(parseDecimal('10,0000', 2).isOk, isFalse);
      expect(parseDecimal('1,2345', 3).isOk, isFalse);
    });

    test('too many decimals, negatives and junk are refused, not rounded', () {
      expect(parseDecimal('2.5555', 3).error, contains('3 decimal places'));
      expect(parseDecimal('-2', 3).isOk, isFalse);
      expect(parseDecimal('2kg', 3).isOk, isFalse);
      expect(parseDecimal('1.2.3', 3).isOk, isFalse);
      expect(parseDecimal('', 3).isOk, isFalse);
      expect(parseDecimal('.', 3).isOk, isFalse);
    });

    test('prices take a currency sign and refuse absurd values', () {
      expect(parsePrice('₹45.50').value, 4550);
      expect(parsePrice('Rs 1,200').value, 120000);
      expect(parsePrice('₱32.75').value, 3275);
      expect(parsePrice('45.555').isOk, isFalse);
      expect(parsePrice('2,00,000').isOk, isFalse);
    });

    test('formatFixed round-trips', () {
      expect(formatFixed(2500, 3), '2.5');
      expect(formatFixed(250, 3), '0.25');
      expect(formatFixed(4550, 2), '45.5');
      expect(formatFixed(0, 3), '0');
    });
  });

  group('money', () {
    test('grouping follows the currency', () {
      expect(formatMoney(123456700, Currency.inr), '₹12,34,567');
      expect(formatMoney(123456700, Currency.php), '₱1,234,567');
      expect(formatMoney(4550, Currency.inr), '₹45.50');
    });

    test('cost is exact: 2.5 kg at ₹33.30/kg is ₹83.25', () {
      expect(costMilli(2500, 3330), 8325000);
      expect(formatCost(8325000, Currency.inr), '₹83.25');
    });

    test('rounding is half up to the paisa, only at display', () {
      // 0.333 kg at ₹1.50/kg = 49.95 paise -> 50 paise.
      expect(roundMilliMinor(costMilli(333, 150)), 50);
      // 0.001 kg at ₹4.50/kg = 0.45 paise -> 0.
      expect(roundMilliMinor(costMilli(1, 450)), 0);
    });

    test('a tiny cost is never shown as ₹0 (trap: rounded to nothing)', () {
      // 1 g (0.001 kg) of rock salt at ₹4/kg = 0.4 paise.
      final one = costMilli(1, 400);
      expect(one, 400);
      expect(formatCost(one, Currency.inr), 'under ₹0.01');
      // 250 of them are summed exactly (1 rupee), not as 250 zeros.
      expect(formatCost(one * 250, Currency.inr), '₹1');
      // And 5 g at ₹20/kg is 10 paise.
      expect(formatCost(costMilli(5, 2000), Currency.inr), '₹0.10');
      expect(formatCost(0, Currency.inr), '₹0');
    });

    test('shares are rounded down to a tenth of a percent', () {
      expect(shareTenths(1, 3), 333);
      expect(formatTenthsPercent(333), '33.3%');
      expect(formatTenthsPercent(500), '50%');
      expect(shareTenths(1, 0), isNull);
    });
  });
}
