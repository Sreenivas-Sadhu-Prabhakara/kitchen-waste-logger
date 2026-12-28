/// Matching names a person types more than one way: "Rice", "rice " and
/// "RICE." are one item. Every item comparison goes through
/// [normalizeName], so one thing typed two ways never splits a leak in two.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Lower case, letters and digits only (any script's letters kept).
String normalizeName(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');

bool sameName(String a, String b) {
  final x = normalizeName(a);
  return x.isNotEmpty && x == normalizeName(b);
}

/// Levenshtein edit distance, for "looks like" warnings.
int editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final del = prev[j] + 1;
      final ins = cur[j - 1] + 1;
      final sub = prev[j - 1] + cost;
      cur[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Names in [existing] that are not the same as [name] but close to it:
/// within two edits, or one contains the other ("Tomato" / "Tomatoes").
List<String> lookAlikes(String name, Iterable<String> existing) {
  final n = normalizeName(name);
  if (n.length < 3) return const [];
  return [
    for (final e in existing)
      if (!sameName(e, name) &&
          (editDistance(n, normalizeName(e)) <= 2 ||
              (normalizeName(e).length >= 3 &&
                  (n.contains(normalizeName(e)) ||
                      normalizeName(e).contains(n)))))
        e,
  ];
}
