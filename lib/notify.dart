import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'prefs.dart';
import 'services.dart';
import 'widgets.dart';

/// WhatsApp or SMS link with the message filled in. WhatsApp needs the number with its country code.
Uri noticeUri(String phone, String? via, String text) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (via == 'sms') return Uri.parse('sms:$digits?body=${Uri.encodeComponent(text)}');
  return Uri.parse('https://wa.me/${digits.replaceFirst(RegExp(r'^00'), '')}?text=${Uri.encodeComponent(text)}');
}

/// The text the owner added under this kind of notice.
List<String> _custom(String group) {
  final t = Prefs.s('nText$group');
  return [if (t.isNotEmpty) t];
}

/// Opens the messaging app; the user presses send there.
Future<void> _send(Map<String, Object?> party, String text) async {
  final phone = '${party['phone'] ?? ''}'.trim();
  if (phone.isEmpty) return;
  try {
    await launchUrl(noticeUri(phone, party['notifyVia'] as String?, text), mode: LaunchMode.externalApplication);
  } catch (_) {
    // no messaging app: the operation itself is already saved
  }
}

/// Date and time the way every notice writes them.
String noticeWhen(DateTime t) => '${t.day}/${t.month}/${t.year} - ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';

/// The total balance in one currency. A client's positive balance is owed by them,
/// a supplier's positive balance is owed to them.
List<String> balanceLines(Kind k, num balance, String currency) {
  final owedByThem = k == Kind.sale ? balance >= 0 : balance < 0;
  return ['إجمالي الرصيد الحالي ${owedByThem ? 'عليكم' : 'لكم'}', '${money(balance.abs())} $currency'];
}

/// The account statement notice: the whole balance, currency by currency.
String statementText(Kind k, Map<String, Object?> p) {
  num v(String column) => (p[column] as num?) ?? 0;
  final held = <(num, String)>[
    (v('totalremainOne'), Prefs.currency),
    for (final s in const [2, 3])
      if ('${p['cur$s'] ?? ''}'.isNotEmpty) (v('bal$s'), '${p['cur$s']}'),
  ];
  final open = held.where((x) => x.$1 != 0).toList();
  return [
    'كشف حساب : ${p['name']}',
    for (final (balance, currency) in open.isEmpty ? [held.first] : open) ...balanceLines(k, balance, currency),
    'بتاريخ : ${noticeWhen(DateTime.now())}',
    Prefs.shopName,
  ].join('\n');
}

/// Opens WhatsApp or SMS with the statement; [via] defaults to the party's choice.
Future<void> sendStatement(Kind k, Map<String, Object?> p, {String? via}) =>
    _send({...p, if (via != null) 'notifyVia': via}, statementText(k, p));

/// Notice for a saved invoice, when the matching setting is on.
Future<void> _invoice(Kind k, int partyId, int invoiceId, String cashKey, String creditKey) async {
  final d = await Db.get();
  final inv = (await d.query(k.invTable, where: '_id = ?', whereArgs: [invoiceId])).first;
  final cash = inv['type'] == 1;
  // an invoice with instalments has its own switch
  final instalments = !cash && k == Kind.sale && (await d.query('installments', where: 'inv_id = ?', whereArgs: [invoiceId], limit: 1)).isNotEmpty;
  if (!Prefs.b(instalments ? 'nSaleInstall' : (cash ? cashKey : creditKey), true)) return;
  final p = (await d.query(k.partyTable, where: '_id = ?', whereArgs: [partyId])).first;
  final currency = '${inv['currency'] ?? Prefs.currency}';
  num v(String column) => (p[column] as num?) ?? 0;
  final balance = p['cur2'] == currency ? v('bal2') : (p['cur3'] == currency ? v('bal3') : v('totalremainOne'));
  final items = Prefs.b('nItems') ? await d.query(k.transTable, where: 'invoice_id = ?', whereArgs: [invoiceId]) : const <Map<String, Object?>>[];
  final total = '${money(inv['total'] as num)} $currency';
  await _send(p, [
    cash ? 'قيمة الفاتورة : $total' : '${k == Kind.sale ? 'عليكم' : 'لكم'} مبلغ : $total',
    'مقابل فاتورة ${k == Kind.sale ? 'مبيعات' : 'مشتريات'} ${cash ? 'نقدية' : 'آجلة'}',
    'بتاريخ : ${noticeWhen(DateTime.tryParse('${inv['time']}') ?? DateTime.now())}',
    'فاتورة رقم : ${inv['invoiceNum']}',
    for (final l in items) '- ${l['brandname']}: ${money(l['quantity'] as num)} ${l['unitName'] ?? ''}',
    ...balanceLines(k, balance, currency),
    ..._custom(k == Kind.sale ? 'Sale' : 'Buy'),
    Prefs.shopName,
  ].join('\n'));
}

Future<void> notifySupplierInvoice(int supplierId, int invoiceId) => _invoice(Kind.buy, supplierId, invoiceId, 'nBuyCash', 'nBuyCredit');

Future<void> notifyClientInvoice(int clientId, int invoiceId) => _invoice(Kind.sale, clientId, invoiceId, 'nSaleCash', 'nSaleCredit');

/// Notice for a voucher ([slot] 1 = main currency).
Future<void> notifyVoucher(Kind k, int partyId, double amount, int slot, {required bool receipt, int? number, String note = '', DateTime? date}) async {
  if (!Prefs.b(k == Kind.sale ? 'nClientVoucher' : 'nSupplierVoucher', true)) return;
  final d = await Db.get();
  final p = (await d.query(k.partyTable, where: '_id = ?', whereArgs: [partyId])).first;
  final currency = slot == 1 ? Prefs.currency : '${p['cur$slot']}';
  final balance = (p[slot == 1 ? 'totalremainOne' : 'bal$slot'] as num?) ?? 0;
  final t = date ?? DateTime.now();
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final when = '${t.day}/${t.month}/${t.year} - $hour:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  // money received is credited to them, money paid is charged to them
  final owedByThem = k == Kind.sale ? balance >= 0 : balance < 0;
  await _send(p, [
    '${receipt ? 'لكم' : 'عليكم'} مبلغ : ${money(amount)} $currency',
    if (note.isNotEmpty) 'مقابل $note',
    'بتاريخ : $when',
    if (number != null) 'سند رقم : $number',
    'إجمالي الرصيد الحالي ${owedByThem ? 'عليكم' : 'لكم'}',
    '${money(balance.abs())} $currency',
    ..._custom(k == Kind.sale ? 'Client' : 'Supplier'),
    Prefs.shopName,
  ].join('\n'));
}

/// Notice for money drawn by an employee.
Future<void> notifyEmployeePay(Map<String, Object?> emp, double amount) async {
  if (!Prefs.b('nEmployee')) return;
  await _send(emp, [Prefs.shopName, 'تم صرف مبلغ ${moneyC(amount)} لكم', ..._custom('Employee')].join('\n'));
}

const serviceDoneText = 'عزيزنا العميل، تم الانتهاء من صيانة جهازكم، يمكنكم استلامه.';

/// Notice that a maintenance job is finished, with the message chosen in the settings.
Future<void> notifyServiceDone(Map<String, Object?> order) async {
  if (!Prefs.b('nMaintDone')) return;
  await _send(order, '${Prefs.shopName}\n${Prefs.s('maintDoneText', serviceDoneText)}');
}
