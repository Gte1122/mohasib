import 'dates.dart';
import 'package:flutter/services.dart';
import 'db.dart';
import 'prefs.dart';
import 'widgets.dart';

enum AlertKind { stock, expiry, installment, debt, maintenance }

class Alert {
  final AlertKind kind;
  final String title, detail;
  Alert(this.kind, this.title, this.detail);
}

/// The days to warn on: [days] before each product expires, with the number of products.
Map<DateTime, int> expiryWarnings(Iterable<String> expiries, int days, DateTime now) {
  final out = <DateTime, int>{};
  for (final e in expiries) {
    final end = DateTime.tryParse(e);
    if (end == null) continue;
    final at = DateTime(end.year, end.month, end.day - days, 9);
    if (at.isAfter(now)) out[at] = (out[at] ?? 0) + 1;
  }
  return out;
}

/// Hands the coming warnings to Android so they show while the app is closed.
/// Called at start and on leaving the settings; an off setting clears them.
Future<void> scheduleExpiryNotices() async {
  var warnings = <DateTime, int>{};
  if (Prefs.b('showExpiry') && Prefs.b('expiryNotify')) {
    final d = await Db.get();
    final r = await d.query('products', where: "expairy IS NOT NULL AND expairy != '' AND quantity > 0");
    warnings = expiryWarnings([for (final p in r) '${p['expairy']}'], Prefs.i('expiryDays', 30), DateTime.now());
  }
  final soonest = warnings.keys.toList()..sort();
  try {
    await const MethodChannel('mohasib/notify').invokeMethod('schedule', [
      for (final at in soonest.take(60))
        {'at': at.millisecondsSinceEpoch, 'title': 'تنبيه قرب انتهاء الأصناف', 'body': '${warnings[at]} من الأصناف قارب على الانتهاء'},
    ]);
  } on MissingPluginException {
    // tests and other platforms have no alarm manager
  }
}

/// Everything that needs attention now; computed from the data, nothing is stored.
Future<List<Alert>> loadAlerts({DateTime? now}) async {
  final d = await Db.get();
  final today = now ?? DateTime.now();
  final out = <Alert>[];

  for (final p in await d.query('products', where: 'isServProd IS NOT 1 AND quantity <= COALESCE(minQty,0)', orderBy: 'quantity')) {
    out.add(Alert(AlertKind.stock, 'كمية الصنف ${p['name']} على وشك النفاد', 'المتوفر: ${money(p['quantity'] as num)} ${p['unit'] ?? ''}'));
  }

  if (Prefs.b('showExpiry')) {
    for (final p in await d.query('products', where: "expairy IS NOT NULL AND expairy != '' AND quantity > 0", orderBy: 'expairy')) {
      final end = parseDay('${p['expairy']}');
      if (end == null) continue;
      final days = end.difference(DateTime(today.year, today.month, today.day)).inDays;
      if (days > Prefs.i('expiryDays', 30)) continue;
      out.add(Alert(AlertKind.expiry, days <= 0 ? 'انتهى الصنف ${p['name']}' : 'الصنف ${p['name']} قارب على الانتهاء', days <= 0 ? 'تاريخ الانتهاء: ${p['expairy']}' : 'باقي $days يوم'));
    }
  }

  final late = await d.rawQuery(
      'SELECT i.*, c.name AS cname FROM installments i LEFT JOIN clients c ON c._id = i.client_id WHERE i.isPaid = 0 AND i.dueDate < ? ORDER BY i.dueDate',
      [today.toIso8601String()]);
  for (final i in late) {
    out.add(Alert(AlertKind.installment, 'قسط متأخر على ${i['cname'] ?? ''}', '${money(i['amount'] as num)} ${Prefs.currency} - استحق في ${'${i['dueDate']}'.substring(0, 10)}'));
  }

  for (final c in await d.query('clients',
      where: '(isArchived IS NULL OR isArchived = 0) AND money_limitOne > 0 AND totalremainOne > money_limitOne', orderBy: 'name')) {
    out.add(Alert(AlertKind.debt, '${c['name']} تجاوز حد المديونية', 'المديونية ${money(c['totalremainOne'] as num)} من حد ${money(c['money_limitOne'] as num)}'));
  }

  if (Prefs.b('sec_maintenance')) {
    for (final s in await d.query('service_orders', where: "kind = 'maintenance' AND COALESCE(status,'جديد') IN ('جديد','قيد العمل')", orderBy: '_id')) {
      final from = DateTime.tryParse('${s['time']}');
      final days = from == null ? 0 : today.difference(from).inDays;
      if (days < 1) continue;
      out.add(Alert(AlertKind.maintenance, 'صيانة غير مكتملة: ${s['name']}', 'منذ $days يوم'));
    }
  }
  return out;
}
