/// The whole part of an amount in Arabic words.
String moneyWords(num amount) {
  var n = amount.abs().floor();
  if (n == 0) return 'صفر';
  const ones = ['', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', 'ثمانية', 'تسعة', 'عشرة', 'أحد عشر', 'اثنا عشر', 'ثلاثة عشر', 'أربعة عشر', 'خمسة عشر', 'ستة عشر', 'سبعة عشر', 'ثمانية عشر', 'تسعة عشر'];
  const tens = ['', '', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', 'ثمانون', 'تسعون'];
  const hundreds = ['', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', 'سبعمائة', 'ثمانمائة', 'تسعمائة'];
  String under1000(int v) {
    final rest = v % 100;
    return [
      hundreds[v ~/ 100],
      if (rest < 20) ones[rest] else ...[ones[rest % 10], tens[rest ~/ 10]],
    ].where((x) => x.isNotEmpty).join(' و');
  }

  final parts = <String>[];
  for (final (size, one, two, few) in const [(1000000000, 'مليار', 'ملياران', 'مليارات'), (1000000, 'مليون', 'مليونان', 'ملايين'), (1000, 'ألف', 'ألفان', 'آلاف')]) {
    final count = n ~/ size;
    n %= size;
    if (count == 0) continue;
    parts.add(count == 1 ? one : count == 2 ? two : '${under1000(count)} ${count % 100 >= 3 && count % 100 <= 10 ? few : one}');
  }
  if (n > 0) parts.add(under1000(n));
  return parts.join(' و');
}
