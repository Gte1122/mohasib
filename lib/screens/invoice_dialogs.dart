import 'dart:io';
import 'package:flutter/material.dart';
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
                const Text('اختر الصنف', style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.bold)),
                Text('كل المخازن · ${products.length} أصناف', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              ])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5), decoration: BoxDecoration(color: C.hl, borderRadius: BorderRadius.circular(16)), child: Text(buy ? 'مشتريات' : 'مبيعات', style: const TextStyle(color: ink, fontSize: 12))),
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
                Text('إجمالي الفاتورة · ${t.count} أصناف', style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
Future<bool?> editLineDialog(BuildContext context, Line l, Map<String, Object?>? p, {required bool buy, required bool priceLocked, bool isReturn = false}) async {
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
  return showDialog<bool>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('تعديل بيانات الصنف', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 16)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (p != null)
              Text('${money((p['quantity'] as num?) ?? 0)} ${p['unit'] ?? ''} متوفر بـ${p['storageN'] ?? 'المخزن'}', style: const TextStyle(color: C.red2, fontSize: 12)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final u in units)
                if (u.$1.isNotEmpty)
                  ChoiceChip(
                    label: Text(u.$1, style: const TextStyle(color: Colors.black87)),
                    selected: unit == u.$1,
                    backgroundColor: Colors.white,
                    selectedColor: C.hl,
                    showCheckmark: false,
                    onSelected: (_) => set(() {
                      // the price follows the unit: scaled by its size
                      price.text = plain(num0(price.text) / factor * u.$2);
                      unit = u.$1;
                      factor = u.$2;
                    }),
                  ),
            ]),
            WField(c: qty, number: true, center: true, hint: 'الكمية'),
            const SizedBox(height: 4),
            Text('الكمية بالـ$unit', style: const TextStyle(color: Colors.black54, fontSize: 11)),
            if (Prefs.b('bonus', true)) ...[
              const SizedBox(height: 8),
              WField(c: bonus, number: true, center: true, hint: '0'),
              const SizedBox(height: 4),
              const Text('الكمية المجانية (البونص)', style: TextStyle(color: Colors.black54, fontSize: 11)),
            ],
            const SizedBox(height: 8),
            WField(c: price, number: true, center: true, readOnly: priceLocked, onChanged: (_) => set(() {})),
            const SizedBox(height: 4),
            Text(buy ? 'سعر الشراء' : 'سعر البيع', style: const TextStyle(color: Colors.black54, fontSize: 11)),
            if (!buy && p?['consumerPct'] != null && Prefs.b('consumerPriceOn'))
              Text('سعر المستهلك المقترح: ${money(num0(price.text) * (1 + (p!['consumerPct'] as num) / 100))}', style: const TextStyle(color: C.blue, fontSize: 12, fontWeight: FontWeight.bold)),
            if (useSerial) ...[
              const SizedBox(height: 8),
              GradBtn('الأرقام التسلسلية (${serials.length})', width: double.infinity, onTap: () async {
                if (!buy) {
                  if (pickable.isEmpty) return toast(c, 'لا توجد أرقام تسلسلية لهذا الصنف');
                  final chosen = {...serials};
                  if (await appDialog(c, 'الأرقام التسلسلية',
                      ok: 'حفظ',
                      content: StatefulBuilder(
                          builder: (_, pick) => SizedBox(
                                width: 320,
                                height: 300,
                                child: ListView(children: [
                                  for (final n in pickable)
                                    CheckboxListTile(dense: true, value: chosen.contains(n), title: Text(n), onChanged: (v) => pick(() => v! ? chosen.add(n) : chosen.remove(n))),
                                ]),
                              )))) {
                    set(() => serials = chosen.toList());
                  }
                  return;
                }
                final t = TextEditingController(text: serials.join('\n'));
                if (await appDialog(c, 'الأرقام التسلسلية', content: WField(c: t, lines: 6, hint: 'رقم في كل سطر'), ok: 'حفظ')) {
                  set(() => serials = t.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList());
                }
              }),
            ],
          ]),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          GradBtn('حذف الصنف من القائمة', red: true, onTap: () => Navigator.pop(c, true)),
          GradBtn('حفظ', onTap: () {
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
              ..serials = serials;
            Navigator.pop(c, false);
          }),
        ],
      ),
    ),
  );
}

/// "إنشاء أمر شراء" / "إنشاء عرض سعر": the current lines as a PDF, without saving an invoice.
/// Returns the notes typed in the dialog.
Future<String> quoteDialog(BuildContext context, {required bool sale, required int number, required List<Line> lines, required String notes}) async {
  final note = TextEditingController(text: notes);
  final title = sale ? 'إنشاء عرض سعر' : 'إنشاء أمر شراء';
  Future<void> make({required bool preview, bool image = false}) async {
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
    );
  }

  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 16)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GradBtn('استعراض كملف PDF', width: double.infinity, onTap: () => make(preview: true)),
          const SizedBox(height: 8),
          GradBtn('مشاركة كملف PDF', width: double.infinity, onTap: () => make(preview: false)),
          const SizedBox(height: 8),
          GradBtn('حفظ كصورة ومشاركة', width: double.infinity, onTap: () => make(preview: false, image: true)),
          const SizedBox(height: 8),
          if (sale) ...[
            GradBtn('طباعة بواسطة الطابعة', width: double.infinity, onTap: () => make(preview: true)),
            const SizedBox(height: 8),
          ],
          if (sale && Prefs.b('printLastSale')) ...[
            GradBtn('طباعة آخر فاتورة مبيعات', width: double.infinity, onTap: () async {
              if (!await PdfService.printLastSale() && c.mounted) toast(c, 'لا توجد فواتير مبيعات بعد');
            }),
            const SizedBox(height: 8),
          ],
          WField(c: note, hint: 'ملاحظات الفاتورة', center: true),
        ]),
      ),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: [
        GradBtn('رجوع', red: true, onTap: () => Navigator.pop(c)),
        GradBtn('حسنًا', onTap: () => Navigator.pop(c)),
      ],
    ),
  );
  return note.text.trim();
}
