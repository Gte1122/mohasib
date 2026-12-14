import 'db.dart';
import 'prefs.dart';
import 'widgets.dart';

enum AlertKind { stock, expiry, installment, debt, maintenance }

class Alert {
  final AlertKind kind;
  final String title, detail;
  Alert(this.kind, this.title, this.detail);
}

/// Everything that needs attention now; computed from the data, nothing is stored.
Future<List<Alert>> loadAlerts({DateTime? now}) async {
  final d = await Db.get();
  final today = now ?? DateTime.now();
  final out = <Alert>[];

  for (final p in await d.query('products', where: 'isServProd IS NOT 1 AND quantity <= COALESCE(minQty,0)', orderBy: 'quantity')) {
    out.add(Alert(AlertKind.stock, 'كمية الصنف ${p['name']} على وشك النفاد', 'المتوفر: ${money(p['quantity'] as num)} ${p['unit'] ?? ''}'));
  }

  if (Prefs.b('showExpiry', true)) {
    for (final p in await d.query('products', where: "expairy IS NOT NULL AND expairy != '' AND quantity > 0", orderBy: 'expairy')) {
      final end = DateTime.tryParse('${p['expairy']}');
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
