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

/// The next automatic voucher number, or null when numbering is off: the number
/// in the numbering settings, or the first unused one after it.
Future<int?> nextVoucherNumber(Kind k) async {
  if (!Prefs.b('autoVoucher')) return null;
  var n = Prefs.i(k == Kind.sale ? 'clientVoucher' : 'supplierVoucher');
  if (n < 1) n = 1;
  final d = await Db.get();
  while ((await d.query(k.ledgerTable, columns: ['_id'], where: 'billnum = ? AND inv_id IS NULL', whereArgs: [n], limit: 1)).isNotEmpty) {
    n++;
  }
  return n;
}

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
  var showMethods = true;
  var tried = false;
  DateTime? date;
  final shown = await nextVoucherNumber(kind);
  final numberCtl = TextEditingController(text: shown == null ? '' : '$shown');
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
      Widget check(String label, int v) => Expanded(
            child: Padding(padding: const EdgeInsets.all(2), child: FittedBox(fit: BoxFit.scaleDown, child: GradBtn(label, height: 36, outlined: true, on: method == v, onTap: () => set(() => method = v)))),
          );
      return BlurDialog(
        title: '${voucherTitle(kind, receipt)}${chosen == null ? '' : ': ${chosen!['name']}'}',
        children: [
              if (party == null) Autocomplete<Map<String, Object?>>(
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
                  decoration: InputDecoration(hintText: 'ابحث باسم $who', hintStyle: const TextStyle(color: Colors.black38, fontSize: 13), filled: true, fillColor: C.field, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none)),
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
              if (party == null && chosen != null)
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
                Text(receipt ? 'إضافة لـ: ' : 'خصم من: ', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(gradient: const LinearGradient(colors: [C.blue, C.blue2]), border: Border.all(color: Colors.white54), borderRadius: BorderRadius.circular(22)),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: boxId,
                        isExpanded: true,
                        isDense: true,
                        iconEnabledColor: Colors.white,
                        dropdownColor: C.blue2,
                        style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                        items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Center(child: Text('${b['name']}')))],
                        onChanged: (v) => set(() => boxId = v),
                      ),
                    ),
                  ),
                ),
              ]),
              if (currencies.length > 1)
                DropdownButton<int>(
                  value: slot,
                  isExpanded: true,
                  dropdownColor: C.blue2,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: [for (final x in currencies) DropdownMenuItem(value: x.$1, child: Text(x.$2))],
                  onChanged: (v) => set(() {
                    slot = v!;
                    rate.text = slot == 1 ? '1' : '${rates[chosen!['cur$slot']] ?? 1}';
                  }),
                ),
              const SizedBox(height: 6),
              WField(c: amount, hint: 'المبلغ بال${slot == 1 ? Prefs.currency : chosen!['cur$slot']}', number: true, center: true, suffix: const Icon(Icons.monetization_on, color: Colors.blueGrey), error: tried && num0(amount.text) <= 0),
              if (shown != null) ...[const SizedBox(height: 6), WField(c: numberCtl, hint: 'رقم السند', number: true, center: true)],
              if (slot != 1) ...[
                const SizedBox(height: 6),
                WField(c: rate, hint: 'سعر الصرف', number: true, center: true),
                Text('سعر الصرف إلى ${Prefs.currency}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ],
              const SizedBox(height: 6),
              WField(c: notes, hint: 'البيان', center: true),
              const SizedBox(height: 8),
              Center(
                child: GradBtn(() {
                  final t = date ?? DateTime.now();
                  return '${t.day}-${t.month}-${t.year}   ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
                }(), height: 36, width: 220, onTap: () async {
                  final day = await showDatePicker(context: c, initialDate: date ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime.now());
                  if (day == null) return;
                  final now = DateTime.now();
                  set(() => date = DateTime(day.year, day.month, day.day, now.hour, now.minute, now.second));
                }),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: () => set(() => showMethods = !showMethods),
                child: Row(children: [
                  Icon(showMethods ? Icons.expand_less : Icons.expand_more, color: Colors.white70, size: 20),
                  const Text('طريقة الدفع', style: TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
              if (showMethods) Row(children: [check('دفع نقدي', 0), check('بطاقة/شبكة', 1), check('تحويل بنكي', 2)]),
        ],
        actions: [
          GradBtn('إلغاء', red: true, onTap: () => Navigator.pop(c, false)),
          GradBtn(receipt ? 'قبض' : 'صرف', onTap: () {
            if (chosen == null) return toast(c, 'اختر $who اولًا');
            if (num0(amount.text) <= 0) {
              set(() => tried = true);
              shakeRequired();
              return;
            }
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
  // a number typed by hand wins; the sequence then continues from the highest one
  final number = shown == null ? null : (int.tryParse(numberCtl.text.trim()) ?? shown);
  await Svc.voucher(kind, id,
      receipt: receipt, amount: value, boxId: boxId!, slot: slot, rate: slot == 1 ? 1 : num0(rate.text), notes: notes.text.trim(), payMeth: method, number: number, date: date);
  if (number != null && number >= shown!) await Prefs.setI(kind == Kind.sale ? 'clientVoucher' : 'supplierVoucher', number);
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
