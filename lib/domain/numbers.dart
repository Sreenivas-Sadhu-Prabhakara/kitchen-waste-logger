/// Reading typed numbers exactly.
///
/// A value is held as an integer count of 1/10^scale of its unit: a
/// quantity of 2.5 kg at scale 3 is 2500 (grams), a price of ₹45.50 at
/// scale 2 is 4550 (paise). No binary floating point is ever used.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The outcome of reading one typed number: a value, or a sentence saying
/// what was typed and why it was refused.
class Parsed {
  const Parsed.ok(int this.value) : error = null;
  const Parsed.bad(String this.error) : value = null;

  final int? value;
  final String? error;

  bool get isOk => value != null;
}

final RegExp _digits = RegExp(r'^\d+$');
final RegExp _indian = RegExp(r'^\d{1,2}(,\d{2})*,\d{3}$');
final RegExp _international = RegExp(r'^\d{1,3}(,\d{3})+$');

/// Reads [text] into units of 1/10^[scale].
///
/// A comma is accepted only as a well-formed thousands separator, in Indian
/// (`1,00,000`) or international (`100,000`) grouping. Anything else with a
/// comma is refused with a message, never guessed at: `1,5` is not 15 and
/// not 1.5. More decimal places than [scale] allows are refused, not
/// rounded. [maxWhole] caps the whole-number part.
Parsed parseDecimal(String text, int scale, {int maxWhole = 999999999}) {
  final s = text.trim();
  if (s.isEmpty) return const Parsed.bad('Enter a number.');
  final parts = s.split('.');
  if (parts.length > 2) {
    return Parsed.bad('"$s" has more than one decimal point.');
  }
  var whole = parts[0];
  final frac = parts.length == 2 ? parts[1] : '';
  if (whole.contains(',')) {
    if (!_indian.hasMatch(whole) && !_international.hasMatch(whole)) {
      final last = whole.substring(whole.lastIndexOf(',') + 1);
      if (parts.length == 1 &&
          ','.allMatches(whole).length == 1 &&
          last.isNotEmpty &&
          last.length <= 2) {
        return Parsed.bad(
          '"$s" looks like a decimal comma. Use a dot, e.g. '
          '${whole.replaceAll(',', '.')}',
        );
      }
      return Parsed.bad(
        '"$s" is not a well-formed number. Type it without commas, '
        'or group it as 1,00,000 or 100,000.',
      );
    }
    whole = whole.replaceAll(',', '');
  }
  if (whole.isEmpty && frac.isEmpty) {
    return Parsed.bad('"$s" is not a number.');
  }
  if ((whole.isNotEmpty && !_digits.hasMatch(whole)) ||
      (frac.isNotEmpty && !_digits.hasMatch(frac))) {
    return Parsed.bad('"$s" is not a number. Type it like 2.5');
  }
  if (frac.length > scale) {
    return Parsed.bad(
      scale == 0
          ? '"$s": whole numbers only.'
          : '"$s" has more than $scale decimal places.',
    );
  }
  if (whole.length > 12) return Parsed.bad('"$s" is far too large.');
  final w = whole.isEmpty ? 0 : int.parse(whole);
  if (w > maxWhole) return Parsed.bad('"$s" is larger than this field allows.');
  var factor = 1;
  for (var i = 0; i < scale; i++) {
    factor *= 10;
  }
  final f = frac.isEmpty ? 0 : int.parse(frac.padRight(scale, '0'));
  return Parsed.ok(w * factor + f);
}

/// The plain decimal for [units] at [scale], trailing zeros dropped:
/// `formatFixed(2500, 3)` is `2.5`.
String formatFixed(int units, int scale) {
  final neg = units < 0;
  final digits = units.abs().toString().padLeft(scale + 1, '0');
  final whole = scale == 0
      ? digits
      : digits.substring(0, digits.length - scale);
  var frac = scale == 0 ? '' : digits.substring(digits.length - scale);
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  return '${neg ? '-' : ''}$whole${frac.isEmpty ? '' : '.$frac'}';
}

/// [part] as a share of [total], in tenths of a percent, rounded down.
/// `null` when [total] is not positive.
int? shareTenths(int part, int total) =>
    total <= 0 ? null : (part * 1000) ~/ total;

/// `31.2%` from tenths of a percent.
String formatTenthsPercent(int tenths) =>
    '${tenths ~/ 10}${tenths % 10 == 0 ? '' : '.${tenths % 10}'}%';
