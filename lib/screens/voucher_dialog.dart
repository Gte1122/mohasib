import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// Title of one of the four vouchers.
String voucherTitle(Kind k, bool receipt) {
  if (k == Kind.sale) return receipt ? 'سند قبض من العميل' : 'سند صرف العميل';
  return receipt ? 'سند قبض المورد' : 'سند صرف المورد';
}

/// The next automatic voucher number, or null when numbering is off.
int? nextVoucherNumber(Kind k) =>
    Prefs.b('autoVoucher') ? Prefs.i(k == Kind.sale ? 'clientVoucher' : 'supplierVoucher') + 1 : null;

/// Voucher dialog. [party] is preselected when opened from an account statement.
Future<void> voucherDialog(BuildContext context, Kind kind, {required bool receipt, Map<String, Object?>? party}) async {
  if (!await allowed(context, 'إنشاء السندات') || !context.mounted) return;
  final d = await Db.get();
  final parties = await d.query(kind.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name COLLATE NOCASE');
  final boxes = await listBoxes();
  final rates = {for (final r in await d.query('currencies')) '${r['name']}': (r['rate'] as num).toDouble()};
  if (!context.mounted) return;
  if (parties.isEmpty) return toast(context, 'أضف ${kind.partyLabel} أولًا');

  var chosen = party;
  var slot = 1; // 1 = the main currency
  int? boxId = boxes.isEmpty ? null : boxes.first['_id'] as int;
  var method = 0;
  final shown = nextVoucherNumber(kind);
  final amount = TextEditingController();
  final rate = TextEditingController(text: '1');
  final notes = TextEditingController();
  final who = kind.partyLabel;

  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      final currencies = [
        (1, Prefs.currency),
        if (chosen != null)
          for (final s in const [2, 3])
            if (chosen!['cur$s'] != null) (s, '${chosen!['cur$s']}'),
      ];
      Widget check(String label, int v) => InkWell(
            onTap: () => set(() => method = v),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(color: method == v ? const Color(0xFFCFE6FA) : Colors.white, border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(method == v ? Icons.check_box : Icons.check_box_outline_blank, size: 16, color: C.blue2),
                const SizedBox(width: 4),
                Text(label, style: const TextStyle(color: Colors.black87, fontSize: 12)),
              ]),
            ),
          );
      return AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('${voucherTitle(kind, receipt)}:', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 16)),
        content: SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (shown != null) Text('رقم السند: $shown', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 12)),
              Autocomplete<Map<String, Object?>>(
                initialValue: TextEditingValue(text: '${chosen?['name'] ?? ''}'),
                displayStringForOption: (o) => '${o['name']}',
                optionsBuilder: (v) => parties.where((p) => '${p['name']}'.contains(v.text)),
                onSelected: (o) => set(() {
                  chosen = o;
                  slot = 1;
                  rate.text = '1';
                }),
                fieldViewBuilder: (_, ctl, fn, __) => TextField(
                  controller: ctl,
                  focusNode: fn,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black87),
                  onChanged: (v) {
                    if (chosen != null && v != chosen!['name']) set(() => chosen = null);
                  },
                  decoration: InputDecoration(hintText: 'ابحث باسم $who', hintStyle: const TextStyle(color: Colors.black38, fontSize: 13), filled: true, fillColor: C.field, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)),
                ),
                optionsViewBuilder: (_, onSel, opts) => Align(
                  alignment: Alignment.topRight,
                  child: Material(
                    color: Colors.white,
                    elevation: 4,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 160, maxWidth: 280),
                      child: ListView(shrinkWrap: true, children: [for (final o in opts) ListTile(dense: true, title: Text('${o['name']}', style: const TextStyle(color: Colors.black87)), onTap: () => onSel(o))]),
                    ),
                  ),
                ),
              ),
              if (chosen != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'الرصيد: ${money((chosen![slot == 1 ? 'totalremainOne' : 'bal$slot'] as num?) ?? 0)} ${slot == 1 ? Prefs.currency : chosen!['cur$slot']}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.red2, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Text(receipt ? 'إضافة إلى : ' : 'خصم من : ', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                Expanded(
                  child: chosen == null
                      ? Text('اختر $who اولًا', style: const TextStyle(color: Colors.black87, fontSize: 12))
                      : DropdownButton<int>(
                          value: boxId,
                          isExpanded: true,
                          isDense: true,
                          dropdownColor: Colors.white,
                          style: const TextStyle(color: Colors.black87, fontSize: 13),
                          items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
                          onChanged: (v) => set(() => boxId = v),
                        ),
                ),
              ]),
              if (currencies.length > 1)
                DropdownButton<int>(
                  value: slot,
                  isExpanded: true,
                  dropdownColor: Colors.white,
                  style: const TextStyle(color: Colors.black87, fontSize: 13),
                  items: [for (final x in currencies) DropdownMenuItem(value: x.$1, child: Text(x.$2))],
                  onChanged: (v) => set(() {
                    slot = v!;
                    rate.text = slot == 1 ? '1' : '${rates[chosen!['cur$slot']] ?? 1}';
                  }),
                ),
              const SizedBox(height: 6),
              WField(c: amount, hint: 'المبلغ', number: true, center: true),
              if (slot != 1) ...[
                const SizedBox(height: 6),
                WField(c: rate, hint: 'سعر الصرف', number: true, center: true),
                Text('سعر الصرف إلى ${Prefs.currency}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black45, fontSize: 11)),
              ],
              const SizedBox(height: 6),
              WField(c: notes, hint: 'البيان', center: true),
              const SizedBox(height: 8),
              Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [check('دفع نقدي', 0), check('بطاقة/شبكة', 1), check('تحويل بنكي', 2)]),
            ]),
          ),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          GradBtn('إلغاء', red: true, onTap: () => Navigator.pop(c, false)),
          GradBtn(receipt ? 'قبض' : 'صرف', onTap: () {
            if (chosen == null) return toast(c, 'اختر $who اولًا');
            if (num0(amount.text) <= 0) return toast(c, 'أدخل المبلغ');
            if (boxId == null) return toast(c, 'اختر الصندوق');
            if (slot != 1 && num0(rate.text) <= 0) return toast(c, 'أدخل سعر الصرف');
            Navigator.pop(c, true);
          }),
        ],
      );
    }),
  );
  if (ok != true) return;
  final id = chosen!['_id'] as int;
  final value = num0(amount.text);
  final number = nextVoucherNumber(kind);
  await Svc.voucher(kind, id,
      receipt: receipt, amount: value, boxId: boxId!, slot: slot, rate: slot == 1 ? 1 : num0(rate.text), notes: notes.text.trim(), payMeth: method, number: number);
  if (number != null) await Prefs.setI(kind == Kind.sale ? 'clientVoucher' : 'supplierVoucher', number);
  if (context.mounted) toast(context, 'تم حفظ السند');
  await notifyVoucher(kind, id, value, slot, receipt: receipt);
}

/// The "+" button of the home screen with the four vouchers above it.
class VoucherFab extends StatefulWidget {
  const VoucherFab({super.key});
  @override
  State<VoucherFab> createState() => _VoucherFabState();
}

class _VoucherFabState extends State<VoucherFab> {
  bool open = false;

  Widget item(String label, Kind kind, bool receipt) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FloatingActionButton.extended(
          heroTag: label,
          backgroundColor: C.thead,
          onPressed: () {
            setState(() => open = false);
            voucherDialog(context, kind, receipt: receipt);
          },
          label: Text(label, style: const TextStyle(color: Colors.white)),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        if (open) ...[
          item('سند صرف للمورد', Kind.buy, false),
          item('سند قبض من العميل', Kind.sale, true),
          item('سند صرف للعميل', Kind.sale, false),
          item('سند قبض من المورد', Kind.buy, true),
        ],
        FloatingActionButton.small(backgroundColor: C.blue, onPressed: () => setState(() => open = !open), child: Icon(open ? Icons.close : Icons.add, color: Colors.white)),
      ]);
}
