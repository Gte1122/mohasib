import '../dates.dart';
import 'purchase_orders_screen.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'serial_picker.dart';
import '../lock.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// Blue price tag shown beside a product.
Widget priceChip(num price) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(8)),
      child: Text('${money(price)} ${Prefs.currency}', style: const TextStyle(color: Colors.white, fontSize: 11)),
    );

/// «اختر الصنف»: white bottom sheet with a 4-column card grid; chosen cards get a +/− bar.
Future<void> productPicker(
  BuildContext context,
  List<Map<String, Object?>> products, {
  required bool buy,
  String? title, // for screens other than invoices
  String? badge,
  String? totalLabel,
  required void Function(Map<String, Object?>) onPick,
  required double Function(Map<String, Object?>) qtyOf,
  required String Function(Map<String, Object?>) unitOf,
  required void Function(Map<String, Object?>, int) onStep,
  required ({int count, double total}) Function() totals,
}) async {
  final d = await Db.get();
  final cats = [for (final r in await d.query('product_category', orderBy: '_id')) '${r['name']}'];
  if (!context.mounted) return;
  String? cat; // null = all, '' = without a category
  var q = '';
  const ink = Color(0xFF0B4A6F);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => StatefulBuilder(builder: (c, set) {
      final shown = products.where((p) => (cat == null || '${p['category'] ?? ''}' == cat) && '${p['name']}'.toLowerCase().contains(q.toLowerCase())).toList();
      final t = totals();
      Widget chip(String label, String value) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () => set(() => cat = cat == value ? null : value),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: cat == value ? C.hl : Colors.white, border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(18)),
                child: Text(label, style: const TextStyle(color: ink, fontSize: 13)),
              ),
            ),
          );
      Widget step(IconData i, Map<String, Object?> p, int dlt) => GestureDetector(
            onTap: () {
              onStep(p, dlt);
              set(() {});
            },
            child: Icon(i, color: Colors.white, size: 20),
          );
      Widget card(Map<String, Object?> p) {
        final qty = qtyOf(p);
        final img = '${p['image'] ?? ''}';
        final price = (buy ? p['buyprice'] : p['price']) as num;
        final out = !buy && ((p['quantity'] as num?) ?? 0) <= 0 && (p['isServProd'] ?? 0) != 1;
        return GestureDetector(
          onTap: () {
            onPick(p);
            set(() {});
          },
          child: Stack(children: [
            Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: qty > 0 ? const Color(0xFF1E9BC9) : Colors.black12, width: qty > 0 ? 2 : 1)),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Container(
                    color: const Color(0xFFE7EFF9),
                    child: img.isNotEmpty && File(img).existsSync() ? Image.file(File(img), fit: BoxFit.cover) : const Icon(Icons.inventory_2_outlined, size: 34, color: Colors.black26),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(height: 32, child: Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontSize: 12, height: 1.2))),
                    Text('${money(price)} ${Prefs.currency}', style: const TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.bold)),
                  ]),
                ),
              ]),
            ),
            if (out) Positioned(top: 4, right: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1), decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(8)), child: const Text('نفد', style: TextStyle(color: Colors.white, fontSize: 10)))),
            if (qty > 0)
              Positioned(
                left: 0,
                right: 0,
                top: 40,
                child: Container(
                  height: 34,
                  color: ink.withValues(alpha: .9),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    step(Icons.add, p, 1),
                    Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(money(qty), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                      Text(unitOf(p), style: const TextStyle(color: Colors.white70, fontSize: 9)),
                    ]),
                    step(qty <= 1 ? Icons.delete_outline : Icons.remove, p, -1),
                  ]),
                ),
              ),
          ]),
        );
      }
      return SizedBox(
        height: MediaQuery.of(c).size.height * .93,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(children: [
              Container(width: 46, height: 46, decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.inventory_2_outlined, color: Colors.white)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title ?? 'اختر الصنف', style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.bold)),
                Text('كل المخازن · ${products.length} أصناف', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5), decoration: BoxDecoration(color: C.hl, borderRadius: BorderRadius.circular(16)), child: Text(badge ?? (buy ? 'مشتريات' : 'مبيعات'), style: const TextStyle(color: ink, fontSize: 12))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              onChanged: (v) => set(() => q = v),
              style: const TextStyle(color: Colors.black87),
              decoration: InputDecoration(hintText: 'ابحث عن صنف...', hintStyle: const TextStyle(color: Colors.black38), suffixIcon: const Icon(Icons.search, color: Colors.black45), filled: true, fillColor: Colors.white, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 14), border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.black12))),
            ),
          ),
          SingleChildScrollView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [chip('بدون تصنيف', ''), for (final x in cats) chip(x, x)])),
          const SizedBox(height: 6),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 8, mainAxisSpacing: 8, childAspectRatio: .66),
              itemCount: shown.length,
              itemBuilder: (_, i) => card(shown[i]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: const BoxDecoration(color: Color(0xFF0B4A6F), borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${totalLabel ?? 'إجمالي الفاتورة'} · ${t.count} أصناف', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Text('${money(t.total)} ${Prefs.currency}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              ])),
              GestureDetector(
                onTap: () => Navigator.pop(c),
                child: Container(width: 120, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)), child: Text(t.count == 0 ? 'رجوع' : 'تم', style: const TextStyle(color: ink, fontSize: 17, fontWeight: FontWeight.bold))),
              ),
            ]),
          ),
        ]),
      );
    }),
  );
}

/// "تعديل بيانات الصنف": unit, quantity and price of one invoice line.
/// Returns true to remove the line, false when it was saved, null when dismissed.
Future<bool?> editLineDialog(BuildContext context, Line l, Map<String, Object?>? p, {required bool buy, required bool priceLocked, bool isReturn = false, double rate = 1, String sym = '', String ownSym = ''}) async {
  String plain(double v) => money(v).replaceAll(',', '');
  final units = p == null ? [(l.unit, l.factor)] : unitsOf(p);
  var unit = l.unit;
  var factor = l.factor;
  final qty = TextEditingController(text: plain(l.qty));
  final price = TextEditingController(text: plain(l.price));
  final bonus = TextEditingController(text: l.bonus > 0 ? plain(l.bonus) : '');
  var serials = [...l.serials];
  final useSerial = Prefs.b('prodSerial') && (p?['useSerial'] ?? 0) == 1;
  // a sale picks from the numbers in stock, a sale return from the sold ones
  final pickable = <String>[];
  if (useSerial && !buy) {
    final d = await Db.get();
    final rows = await d.query('product_serials', where: 'prodId = ? AND sold = ?', whereArgs: [l.productId, isReturn ? 1 : 0], orderBy: '_id');
    pickable.addAll({...serials, for (final r in rows) '${r['serial']}'});
  }
  if (!context.mounted) return null;
  const white = TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold);
  num tierValue(String column) => ((p?[column] as num?) ?? 0) * rate * factor;
  const columns = ['price', 'price_1', 'price_2'];
  final showTiers = !buy && p != null && rate > 0;
  var picked = 0;
  for (var i = 2; showTiers && i >= 0; i--) {
    if ((tierValue(columns[i]) - l.price).abs() < 0.001) picked = i;
  }
  String? expiry; // set only when the user picks a date
  return showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(builder: (c, set) {
      final q = num0(qty.text);
      final cost = l.cost / l.factor * factor;
      final profit = (num0(price.text) - cost) * q;
      void step(double d) {
        if (q + d > 0) set(() => qty.text = plain(q + d));
      }

      Widget round(IconData icon, Color color, double d) => IconButton(onPressed: () => step(d), icon: CircleAvatar(radius: 14, backgroundColor: color, child: Icon(icon, color: Colors.white, size: 18)));
      Widget mark() => Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text(sym, style: const TextStyle(color: Color(0xFF00ACC1), fontWeight: FontWeight.bold)));
      Widget row(String label, Widget field, {VoidCallback? onTap, bool on = false}) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              SizedBox(
                width: 112,
                child: Container(
                  decoration: on ? BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(14)) : null,
                  child: GradBtn(label, outlined: !on, width: 112, onTap: onTap ?? () {}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: field),
            ]),
          );
      Widget priceField() => WField(dense: true, c: price, number: true, center: true, readOnly: priceLocked, suffix: mark(), onChanged: (_) => set(() {}));
      // the price in the product's own currency, when the invoice uses another one
      Widget converted() => rate > 0 && rate != 1
          ? Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(color: C.blue, borderRadius: BorderRadius.circular(10)),
                child: Text('${money(num0(price.text) / rate)} $ownSym', style: white),
              ),
            )
          : const SizedBox.shrink();
      Widget box(String label, String value, Color color) => Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              SizedBox(width: 80, child: Text(label, style: white)),
              Expanded(child: Container(alignment: Alignment.center, padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)), child: Text(value, style: white))),
            ]),
          );
      final date = parseDay(expiry ?? '${p?['expairy'] ?? ''}');
      Future<void> pickDate() async {
        final d = await showDatePicker(context: c, initialDate: date ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
        if (d != null) set(() => expiry = d.toIso8601String().substring(0, 10));
      }

      return Dialog(
        backgroundColor: C.bg,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('تعديل بيانات الصنف ${l.name}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
            if (p != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text('${money((p['quantity'] as num?) ?? 0)} ${p['unit'] ?? ''} متوفر بـ${p['storageN'] ?? 'المخزن'}', style: const TextStyle(color: Color(0xFFEF9A9A), fontSize: 14, fontWeight: FontWeight.bold))),
            const SizedBox(height: 8),
            for (final u in units)
              if (u.$1.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: unit == u.$1 ? BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(14)) : null,
                  child: GradBtn(u.$1, width: double.infinity, outlined: unit != u.$1, onTap: () => set(() {
                        price.text = plain(num0(price.text) / factor * u.$2);
                        unit = u.$1;
                        factor = u.$2;
                      })),
                ),
            Row(children: [
              Text('الكمية بالـ$unit', style: white),
              const Spacer(),
              round(Icons.remove, C.red2, -1),
              SizedBox(width: 72, child: WField(dense: true, c: qty, number: true, center: true, onChanged: (_) => set(() {}))),
              round(Icons.add, C.green, 1),
            ]),
            if (Prefs.b('bonus', true)) row('البونص', WField(dense: true, c: bonus, number: true, center: true, hint: '0')),
            if (useSerial) ...[
              const SizedBox(height: 10),
              GradBtn('إضغط لتحديد الرقم التسلسلي (${serials.length})', width: double.infinity, onTap: () async {
                final need = ((num0(qty.text) + num0(bonus.text)) * factor).round();
                final r = await pickSerials(c, buy: buy, need: need, selected: serials, stock: pickable);
                if (r != null) set(() => serials = r);
              }),
            ],
            if (showTiers)
              for (final (i, label) in const ['سعر تجزئة', 'سعر جملة', 'حد أدنى للسعر'].indexed) ...[
                row(
                  label,
                  i == picked ? priceField() : WField(dense: true, c: TextEditingController(text: plain(tierValue(columns[i]).toDouble())), readOnly: true, center: true, suffix: mark()),
                  on: i == picked,
                  onTap: priceLocked || tierValue(columns[i]) <= 0 ? null : () => set(() {
                        picked = i;
                        price.text = plain(tierValue(columns[i]).toDouble());
                      }),
                ),
                if (i == picked) converted(),
              ]
            else ...[
              row(buy ? 'سعر الشراء' : 'سعر البيع', priceField(), on: true),
              converted(),
            ],
            if (!buy && p?['consumerPct'] != null && Prefs.b('consumerPriceOn'))
              Text('سعر المستهلك المقترح: ${money(num0(price.text) * (1 + (p!['consumerPct'] as num) / 100))}', style: white),
            if (buy && !isReturn && p != null)
              row(
                'تاريخ إنتهاء الصنف',
                Row(children: [
                  Expanded(child: WField(dense: true, c: TextEditingController(text: date == null ? '' : '${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year}'), readOnly: true, center: true, onTap: pickDate)),
                  IconButton(onPressed: pickDate, icon: const Icon(Icons.calendar_month, color: Colors.white)),
                ]),
                onTap: pickDate,
              ),
            if (!buy && !isReturn && cost > 0 && can('عرض أرباح فواتير المبيعات')) ...[
              const SizedBox(height: 8),
              Text('سعر الشراء : ${money(cost)} $sym', style: const TextStyle(color: Color(0xFFEF9A9A), fontWeight: FontWeight.bold)),
              box('الربح', '${money(profit)} $sym (${(profit / (cost * q) * 100).toStringAsFixed(2)}%)', C.green),
            ],
            box('الإجمالي', '${money(num0(price.text) * q)} $sym', C.blue),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              GradBtn('حذف', red: true, width: 90, onTap: () => Navigator.pop(c, true)),
              GradBtn('حفظ', width: 160, onTap: () {
            if (num0(qty.text) <= 0) return;
            if (l.maxBase != null && num0(qty.text) * factor > l.maxBase! + 1e-6) {
              fail(c, 'لا يمكن إرجاع أكثر من الكمية المتاحة (${money(l.maxBase! / factor)} $unit)');
              return;
            }
            final unitCost = l.cost / l.factor;
            l
              ..unit = unit
              ..factor = factor
              ..cost = unitCost * factor
              ..qty = num0(qty.text)
              ..price = num0(price.text)
              ..bonus = num0(bonus.text)
              ..serials = serials
              ..expiry = expiry ?? l.expiry;
            Navigator.pop(c, false);
              }),
            ]),
          ]),
        ),
      );
    }),
  );
}

/// "إنشاء أمر شراء" / "إنشاء عرض سعر": the current lines as a PDF, without saving an invoice.
/// Returns the notes typed in the dialog.
Future<String> quoteDialog(BuildContext context, {required bool sale, required int number, required List<Line> lines, required String notes}) async {
  final note = TextEditingController(text: notes);
  final title = sale ? 'إنشاء عرض سعر' : 'إنشاء أمر شراء';
  Future<void> make({bool preview = false, bool image = false, bool roll = false, bool printer = false}) async {
    if (lines.isEmpty) return toast(context, 'أضف صنفًا واحدًا على الأقل');
    await PdfService.report(
      '${sale ? 'عرض سعر' : 'أمر شراء رقم $number'}${note.text.trim().isEmpty ? '' : '\n${note.text.trim()}'}',
      const ['الإجمالي', 'السعر', 'الكمية', 'الصنف'],
      [
        for (final l in lines) [money(l.total), money(l.price), '${money(l.qty)} ${l.unit}', l.name],
        [money(lines.fold<double>(0, (a, l) => a + l.total)), '', '', 'الإجمالي'],
      ],
      preview: preview,
      image: image,
      roll: roll || printer,
      printer: printer,
    );
  }

  const faint = TextStyle(color: Colors.white54, fontSize: 12);
  Widget three(bool roll) => Row(children: [
        Expanded(child: GradBtn('فتح', onTap: () => make(preview: true, roll: roll))),
        const SizedBox(width: 6),
        Expanded(child: GradBtn('مشاركة', onTap: () => make(roll: roll))),
        const SizedBox(width: 6),
        Expanded(child: GradBtn('مشاركة كصورة', onTap: () => make(image: true, roll: roll))),
      ]);
  await showDialog(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: C.bg,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 18)),
          const SizedBox(height: 10),
          Text(sale ? 'عرض سعر A4' : 'طباعة أمر الشراء PDF', style: faint),
          const SizedBox(height: 4),
          three(false),
          if (sale) ...[
            const SizedBox(height: 8),
            const Text('عرض سعر للطابعة الحرارية', style: faint),
            const SizedBox(height: 4),
            three(true),
            IconButton(
              iconSize: 34,
              icon: const Icon(Icons.print, color: Colors.white),
              onPressed: () async {
                try {
                  await make(printer: true);
                } catch (_) {
                  if (c.mounted) fail(c, 'الطابعة غير متصلة');
                }
              },
            ),
          ],
          const SizedBox(height: 8),
          WField(c: note, hint: 'ملاحظات الفاتورة', center: true),
          if (!sale) ...[
            const SizedBox(height: 10),
            GradBtn('الانتقال لطلبات الشراء', width: double.infinity, onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const PurchaseOrdersScreen()))),
          ],
        ]),
      ),
    ),
  );
  return note.text.trim();
}
