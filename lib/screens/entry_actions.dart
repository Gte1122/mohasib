import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import '../voucher_pdf.dart';
import 'invoices_list.dart' show InvoiceDetail;
import 'parties_screen.dart' show openPartyEntry;
import 'report_widgets.dart';

double _n(Object? v) => ((v as num?) ?? 0).toDouble();

/// The amount, statement and date window shared by vouchers and expenses.
Future<(double, String, DateTime)?> askEdit(BuildContext context, double amount, String notes, DateTime date) async {
  final a = TextEditingController(text: money(amount).replaceAll(',', ''));
  final t = TextEditingController(text: notes);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => BlurDialog(title: 'تعديل السند', children: [
        WField(c: a, hint: 'المبلغ', number: true, center: true),
        const SizedBox(height: 8),
        WField(c: t, hint: 'البيان', center: true),
        const SizedBox(height: 8),
        GradBtn('${date.day}-${date.month}-${date.year}', width: double.infinity, onTap: () async {
          final d = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
          if (d != null) set(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute, date.second));
        }),
        const SizedBox(height: 12),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          GradBtn('إلغاء', red: true, width: 110, onTap: () => Navigator.pop(c, false)),
          GradBtn('تعديل', width: 110, onTap: () {
            if (num0(a.text) <= 0) return fail(c, 'أدخل المبلغ');
            Navigator.pop(c, true);
          }),
        ]),
      ]),
    ),
  );
  return ok == true ? (num0(a.text).toDouble(), t.text.trim(), date) : null;
}

/// The print window of a plain movement, with the edit button when [edit] is given.
Future<void> _voucher(BuildContext context, {required String title, required int number, required DateTime date, required String account, required int? boxId, required double amount, required String statement, double balance = 0, VoidCallback? edit}) =>
    printReport(
      context,
      () => ReportDoc('$title $number',
          pdf: (roll) => voucherPdf(title: title, number: number, date: date, account: account, box: '${boxId ?? '-'}', amount: amount, currency: Prefs.currency, statement: statement, balance: balance, roll: roll),
          sections: [
            ReportSection(const ['البيان', 'المبلغ'], [
              [statement, money(amount)]
            ])
          ]),
      footer: edit == null
          ? null
          : Builder(
              builder: (d) => GradBtn('تعديل السند', width: double.infinity, onTap: () {
                Navigator.pop(d);
                edit();
              })),
    );

/// A line of the box report: its invoice, its party voucher, or a plain voucher.
Future<void> openMovement(BuildContext context, Map<String, Object?> r, Future<void> Function() reload) async {
  final d = await Db.get();
  final process = '${r['process']}';
  final amount = _n(r['money']).abs();
  final date = DateTime.tryParse('${r['time']}') ?? DateTime.now();
  Duration apart(Object? time) => (DateTime.tryParse('$time') ?? DateTime(0)).difference(date).abs();
  Map<String, Object?>? nearest(List<Map<String, Object?>> list) => list.isEmpty ? null : ([...list]..sort((a, b) => apart(a['time']).compareTo(apart(b['time'])))).first;

  final numbered = RegExp(r'رقم (\d+)').firstMatch(process);
  if (process.contains('فاتورة') && numbered != null && !process.startsWith('حذف') && !process.startsWith('تعديل')) {
    final kind = process.contains('مشتر') ? Kind.buy : Kind.sale;
    final invoice = nearest(await d.query(kind.invTable, where: 'invoiceNum = ?', whereArgs: [int.parse(numbered[1]!)]));
    if (invoice != null && context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: kind, invoice: invoice)));
      await reload();
      return;
    }
  }
  if (process == 'سند قبض' || process == 'سند صرف') {
    Kind? kind;
    Map<String, Object?>? entry;
    for (final k in const [Kind.sale, Kind.buy]) {
      final found = nearest(await d.query(k.ledgerTable, where: 'boxId = ? AND inv_id IS NULL AND process = ? AND ABS(onHim + forHim - ?) < 0.001', whereArgs: [r['boxId'], process, amount]));
      if (found != null && (entry == null || apart(found['time']) < apart(entry['time']))) {
        kind = k;
        entry = found;
      }
    }
    // only an entry of the same moment is this movement
    if (entry != null && apart(entry['time']) < const Duration(minutes: 1) && context.mounted) {
      await openPartyEntry(context, kind!, entry, reload);
      return;
    }
  }
  if (!context.mounted) return;
  await _voucher(context, title: process, number: (r['_id'] as int?) ?? 0, date: date, account: process, boxId: r['boxId'] as int?, amount: amount, statement: '${r['notes'] ?? process}');
}

/// A line of the expenses report. Expenses of employees and damage are edited from their own accounts.
Future<void> openExpense(BuildContext context, Map<String, Object?> r, Future<void> Function() reload) async {
  final notes = '${r['notes'] ?? ''}';
  final amount = _n(r['money']);
  final date = DateTime.tryParse('${r['time']}') ?? DateTime.now();
  final own = !notes.startsWith('مصروف : للموظف') && !notes.startsWith('إتلاف');
  Future<void> edit() async {
    if (!await guard(context, 'lockExpenseDelete') || !context.mounted) return;
    final res = await askEdit(context, amount, notes, date);
    if (res == null) return;
    await Svc.editExpense(r['_id'] as int, amount: res.$1, notes: res.$2, date: res.$3);
    await reload();
  }

  await _voucher(context, title: 'سند مصروف', number: (r['_id'] as int?) ?? 0, date: date, account: 'المصروفات', boxId: r['boxId'] as int?, amount: amount, statement: notes, edit: own && r['boxId'] != null ? edit : null);
}
