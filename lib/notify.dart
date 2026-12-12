import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'prefs.dart';
import 'widgets.dart';

/// WhatsApp or SMS link with the message filled in. WhatsApp needs the number with its country code.
Uri noticeUri(String phone, String? via, String text) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (via == 'sms') return Uri.parse('sms:$digits?body=${Uri.encodeComponent(text)}');
  return Uri.parse('https://wa.me/${digits.replaceFirst(RegExp(r'^00'), '')}?text=${Uri.encodeComponent(text)}');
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

/// Notice for a saved purchase invoice, when the matching setting is on.
Future<void> notifySupplierInvoice(int supplierId, int invoiceId) async {
  final d = await Db.get();
  final inv = (await d.query('buyinvoices', where: '_id = ?', whereArgs: [invoiceId])).first;
  if (!Prefs.b(inv['type'] == 1 ? 'nBuyCash' : 'nBuyCredit')) return;
  final s = (await d.query('suppliers', where: '_id = ?', whereArgs: [supplierId])).first;
  final total = inv['total'] as num, paid = inv['prepayment'] as num;
  final items = Prefs.b('nItems') ? await d.query('buyinvoicestrans', where: 'invoice_id = ?', whereArgs: [invoiceId]) : const <Map<String, Object?>>[];
  await _send(s, [
    Prefs.shopName,
    'فاتورة مشتريات رقم ${inv['invoiceNum']}',
    for (final l in items) '- ${l['brandname']}: ${money(l['quantity'] as num)} ${l['unitName'] ?? ''}',
    'الإجمالي: ${moneyC(total)}',
    'المدفوع: ${moneyC(paid)}',
    'رصيدكم: ${moneyC((s['totalremainOne'] as num?) ?? 0)}',
  ].join('\n'));
}

/// Notice for a payment voucher to a supplier ([slot] 1 = main currency).
Future<void> notifySupplierVoucher(int supplierId, double amount, int slot) async {
  if (!Prefs.b('nSupplierVoucher')) return;
  final d = await Db.get();
  final s = (await d.query('suppliers', where: '_id = ?', whereArgs: [supplierId])).first;
  final currency = slot == 1 ? Prefs.currency : '${s['cur$slot']}';
  final balance = (s[slot == 1 ? 'totalremainOne' : 'bal$slot'] as num?) ?? 0;
  await _send(s, '${Prefs.shopName}\nسند صرف بمبلغ ${money(amount)} $currency\nرصيدكم: ${money(balance)} $currency');
}
