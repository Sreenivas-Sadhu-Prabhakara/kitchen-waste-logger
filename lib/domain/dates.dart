/// Calendar days as `yyyy-mm-dd` strings, compared as text. A week runs
/// Monday to Sunday.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

final RegExp _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The calendar date of [t] in its own time zone.
String isoOf(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-'
    '${t.month.toString().padLeft(2, '0')}-'
    '${t.day.toString().padLeft(2, '0')}';

/// Whether [s] is a real calendar date written yyyy-mm-dd.
bool isDate(String s) {
  final m = _iso.firstMatch(s);
  if (m == null) return false;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final t = DateTime.utc(y, mo, d);
  return t.year == y && t.month == mo && t.day == d;
}

DateTime _utc(String iso) => DateTime.parse('${iso}T00:00:00Z');

/// [iso] moved by [days] (negative for earlier).
String addDays(String iso, int days) =>
    isoOf(_utc(iso).add(Duration(days: days)));

/// The Monday of the week [iso] falls in.
String weekStart(String iso) =>
    addDays(iso, -(_utc(iso).weekday - DateTime.monday));

/// Days from [a] to [b]; positive when [b] is later.
int daysBetween(String a, String b) => _utc(b).difference(_utc(a)).inDays;

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const List<String> _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// `Mon 28 Dec`.
String shortDate(String iso) {
  final t = _utc(iso);
  return '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
}
