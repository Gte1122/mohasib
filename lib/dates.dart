/// Reads a stored day in any of the forms found in databases: 2026-12-19, 19-12-2026,
/// 19/12/2026, with or without a time, in Latin or Arabic digits, or epoch milliseconds.
DateTime? parseDay(Object? value) {
  final s = '${value ?? ''}'.trim().replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}');
  if (RegExp(r'^\d{11,}$').hasMatch(s)) return DateTime.fromMillisecondsSinceEpoch(int.parse(s));
  final m = RegExp(r'^(\d{1,4})[-/.](\d{1,2})[-/.](\d{1,4})').firstMatch(s);
  if (m == null) return null;
  final a = int.parse(m[1]!), month = int.parse(m[2]!), c = int.parse(m[3]!);
  final yearFirst = m[1]!.length == 4;
  if (!yearFirst && m[3]!.length != 4) return null;
  if (month < 1 || month > 12) return null;
  return DateTime(yearFirst ? a : c, month, yearFirst ? c : a);
}
