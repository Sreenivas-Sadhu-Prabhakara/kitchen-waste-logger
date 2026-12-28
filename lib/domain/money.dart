/// Money in integer minor units: paise for rupees, centavos for pesos.
///
/// A waste entry's cost is quantity × unit price. The quantity is held in
/// thousandths of a unit, so that product is in **thousandths of a minor
/// unit** and is exact. Costs are summed in those units and rounded half up
/// to the minor unit only when shown, so 5 g of salt at ₹20/kg (0.1 paise)
/// is never rounded to nothing before it is added up.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'numbers.dart';

enum Currency {
  inr('INR', '₹', true),
  php('PHP', '₱', false);

  const Currency(this.code, this.symbol, this.indianGrouping);

  final String code;
  final String symbol;

  /// `12,34,567` when true, `1,234,567` when false.
  final bool indianGrouping;

  static Currency fromCode(Object? code) {
    for (final c in Currency.values) {
      if (c.code == code) return c;
    }
    throw FormatException('unknown currency $code');
  }
}

/// The highest unit price a field accepts: 1,00,000 per unit, in minor
/// units. Keeps quantity × price well inside a 64-bit integer.
const int maxPriceMinor = 10000000;

String _group(String digits, bool indian) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  final rest = digits.substring(0, digits.length - 3);
  final size = indian ? 2 : 3;
  final out = <String>[];
  var end = rest.length;
  while (end > size) {
    out.insert(0, rest.substring(end - size, end));
    end -= size;
  }
  out.insert(0, rest.substring(0, end));
  return '${out.join(',')},$last3';
}

/// `₹1,200`, `₹45.50`. The fraction shows only when it is not zero.
String formatMoney(int minor, Currency c) {
  final neg = minor < 0;
  final abs = minor.abs();
  final frac = abs % 100;
  final body =
      _group('${abs ~/ 100}', c.indianGrouping) +
      (frac == 0 ? '' : '.${frac.toString().padLeft(2, '0')}');
  return '${neg ? '-' : ''}${c.symbol}$body';
}

/// Rounds thousandths of a minor unit half up (away from zero) to minor
/// units.
int roundMilliMinor(int milliMinor) => milliMinor < 0
    ? -((-milliMinor + 500) ~/ 1000)
    : (milliMinor + 500) ~/ 1000;

/// A cost held in thousandths of a minor unit, for display. A cost above
/// zero that rounds to nothing says so instead of showing `₹0`.
String formatCost(int milliMinor, Currency c) {
  final minor = roundMilliMinor(milliMinor);
  if (milliMinor > 0 && minor == 0) return 'under ${c.symbol}0.01';
  return formatMoney(minor, c);
}

/// What [qtyMilli] thousandths of a unit cost at [priceMinor] per unit, in
/// thousandths of a minor unit. Exact.
int costMilli(int qtyMilli, int priceMinor) => qtyMilli * priceMinor;

/// Reads a typed unit price into minor units. A leading `₹`, `₱` or `Rs`
/// is allowed; commas follow [parseDecimal]'s rules.
Parsed parsePrice(String text) {
  var s = text.trim();
  for (final p in const ['₹', '₱', 'Rs.', 'Rs', 'rs']) {
    if (s.startsWith(p)) {
      s = s.substring(p.length).trim();
      break;
    }
  }
  final r = parseDecimal(s, 2, maxWhole: maxPriceMinor ~/ 100);
  if (r.isOk && r.value! > maxPriceMinor) {
    return const Parsed.bad('That price is larger than this field allows.');
  }
  return r;
}

/// `600.00`: what a spreadsheet reads back as a number.
String minorToDecimal(int minor) {
  final abs = minor.abs();
  return '${minor < 0 ? '-' : ''}${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

/// `200` or `45.5`, for putting a price back into a field.
String priceToInput(int minor) => formatFixed(minor, 2);
