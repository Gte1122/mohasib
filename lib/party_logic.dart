/// Sorting choices of the clients / suppliers filter, in the order shown.
const partySorts = [
  'المبلغ - العملة الأولى',
  'المبلغ - العملة الثانية',
  'المبلغ - العملة الثالثة',
  'الاسم ( أ - ي )',
  'الاسم ( ي - أ )',
  'تاريخ إنشاء الحساب (تصاعديًا)',
  'تاريخ إنشاء الحساب (تنازليًا)',
  'آخر تعامل (تصاعديًا)',
  'آخر تعامل (تنازليًا)',
];

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

/// What a party owes (or is owed) in [currency]; [main] is the app currency.
double balanceIn(Map<String, Object?> p, String currency, String main) {
  if (currency == main) return _n(p['totalremainOne']);
  for (final s in const [2, 3]) {
    if (p['cur$s'] == currency) return _n(p['bal$s']);
  }
  return 0;
}

/// Amount sorts list the biggest first.
List<Map<String, Object?>> sortParties(List<Map<String, Object?>> rows, int sort) {
  String text(Object? v) => '${v ?? ''}';
  int by(Map<String, Object?> a, Map<String, Object?> b) => switch (sort) {
        0 => _n(b['totalremainOne']).compareTo(_n(a['totalremainOne'])),
        1 => _n(b['bal2']).compareTo(_n(a['bal2'])),
        2 => _n(b['bal3']).compareTo(_n(a['bal3'])),
        3 => text(a['name']).compareTo(text(b['name'])),
        4 => text(b['name']).compareTo(text(a['name'])),
        5 => text(a['time']).compareTo(text(b['time'])),
        6 => text(b['time']).compareTo(text(a['time'])),
        7 => text(a['lastTransaction']).compareTo(text(b['lastTransaction'])),
        _ => text(b['lastTransaction']).compareTo(text(a['lastTransaction'])),
      };
  return [...rows]..sort(by);
}
