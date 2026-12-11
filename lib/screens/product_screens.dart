import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../scanner.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

class AvailableProducts extends StatefulWidget {
  const AvailableProducts({super.key});
  @override
  State<AvailableProducts> createState() => _AvailableProductsState();
}

class _AvailableProductsState extends State<AvailableProducts> {
  List<Map<String, Object?>> rows = [];
  String q = '';
  String? category;
  final searchCtl = TextEditingController();
  bool get showExpiry => Prefs.b('showExpiry', true);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final like = '%$q%';
    final r = await d.query('products',
        where: '(name LIKE ? OR barcode LIKE ?)${category == null ? '' : ' AND category = ?'}',
        whereArgs: [like, like, if (category != null) category],
        orderBy: 'name COLLATE NOCASE');
    if (mounted) setState(() => rows = r);
  }

  int? daysLeft(String? exp) {
    final d = DateTime.tryParse(exp ?? '');
    return d?.difference(DateTime.now()).inDays;
  }

  Future<void> filter() async {
    final d = await Db.get();
    final cats = [for (final r in await d.query('product_category', orderBy: 'name')) '${r['name']}'];
    String? sel = category;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('فرز حسب التصنيف', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 16)),
          content: DropdownButtonFormField<String?>(
            value: sel,
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87),
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            items: [const DropdownMenuItem(value: null, child: Text('جميع التصنيفات')), for (final x in cats) DropdownMenuItem(value: x, child: Text(x))],
            onChanged: (v) => set(() => sel = v),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [GradBtn('رجوع', red: true, onTap: () => Navigator.pop(c, false)), GradBtn('حسنا', onTap: () => Navigator.pop(c, true))],
        ),
      ),
    );
    if (ok == true) {
      category = sel;
      load();
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الأصناف المتوفرة في المخزن',
        actions: [
          IconButton(icon: const Icon(Icons.filter_alt_outlined), onPressed: filter),
        ],
        body: Column(children: [
          Text('الأصناف المعرّفة : ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          Padding(
            padding: const EdgeInsets.all(8),
            child: WField(
              c: searchCtl,
              hint: 'اسم الصنف او رقم الباركود',
              fill: Colors.white,
              prefix: const Icon(Icons.search, color: Colors.black38, size: 18),
              suffix: ScanButton(color: Colors.black87, onCode: (code) {
                searchCtl.text = code;
                q = code;
                load();
              }),
              onChanged: (v) {
                q = v;
                load();
              },
            ),
          ),
          THead(['الكمية', 'السعر', 'الصنف', if (showExpiry) 'الأيام المتبقية قبل الانتهاء']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                final dl = daysLeft(r['expairy'] as String?);
                return TRow([
                  Text(money(r['quantity'] as num)),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), color: C.field, child: Text(money(r['price'] as num))),
                  Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (showExpiry) Text(dl == null ? '—' : '$dl', style: TextStyle(color: (dl ?? 1) <= 0 ? Colors.red : null)),
                ], index: i, onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => ProductForm(product: r)));
                  load();
                });
              },
            ),
          ),
        ]),
      );
}

class ProductForm extends StatefulWidget {
  final Map<String, Object?>? product;
  const ProductForm({super.key, this.product});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final c = <String, TextEditingController>{};
  static const keys = [
    'barcode', 'name', 'details', 'notes', 'batchNum', 'buyprice', 'price', 'price_1', 'price_2', 'unit', 'unit2', 'unit3',
    'quantity', 'unit2Qty', 'unit3Qty', 'expairy', 'minQty'
  ];
  bool taxed = false, useUnits = false, serial = false, service = false;
  String? category, company, storage, currency;
  List<String> cats = [], companies = [], stores = [], units = [], currencies = [];

  bool get isNew => widget.product == null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    for (final k in keys) {
      c[k] = TextEditingController(text: p == null ? '' : (p[k] ?? '').toString());
    }
    if (isNew) {
      c['barcode']!.text = '';
      c['unit2Qty']!.text = '2';
      c['quantity']!.text = '';
    }
    taxed = (p?['isTaxed'] ?? 0) == 1;
    serial = (p?['useSerial'] ?? 0) == 1;
    service = (p?['isServProd'] ?? 0) == 1;
    useUnits = ((p?['unit2'] ?? '') as String).isNotEmpty && Prefs.b('multiUnits', true);
    category = p?['category'] as String?;
    company = p?['company'] as String?;
    storage = p?['storageN'] as String?;
    currency = p?['currency'] as String?;
    loadLists();
    if (isNew && Prefs.b('autoBarcode', true)) genBarcode();
  }

  Future<void> genBarcode() async {
    final d = await Db.get();
    final r = await d.rawQuery("SELECT MAX(CAST(barcode AS INTEGER)) m FROM products WHERE barcode GLOB '[0-9]*'");
    final m = (r.first['m'] as num?)?.toInt() ?? 10000;
    if (mounted) setState(() => c['barcode']!.text = '${(m < 10000 ? 10000 : m) + 1}');
  }

  Future<void> loadLists() async {
    final d = await Db.get();
    Future<List<String>> names(String t) async => [for (final r in await d.query(t, orderBy: '_id')) '${r['name']}'];
    final r = await Future.wait([names('product_category'), names('product_company'), names('product_storage'), names('product_units'), names('currencies')]);
    if (!mounted) return;
    setState(() {
      cats = r[0];
      companies = r[1];
      stores = r[2];
      units = r[3];
      currencies = r[4];
      storage ??= stores.isEmpty ? null : stores.first;
      currency ??= Prefs.currency;
      if (!currencies.contains(currency)) currencies = [currency!, ...currencies];
      if (isNew && c['unit']!.text.isEmpty && units.isNotEmpty) c['unit']!.text = units.first;
    });
  }

  Widget dd(String label, String? v, List<String> items, void Function(String?) on, {String hint = 'اختر'}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12))),
        DropdownButtonFormField<String>(
          value: items.contains(v) ? v : null,
          isDense: true,
          isExpanded: true,
          dropdownColor: Colors.white,
          style: const TextStyle(color: Colors.black87, fontSize: 14),
          hint: Text(hint, style: const TextStyle(color: Colors.black38)),
          decoration: InputDecoration(filled: true, fillColor: C.field, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none)),
          items: [for (final s in items) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: on,
        ),
      ]);

  Widget lbl(String t, TextEditingController ctl, {bool number = false, bool ro = false, String? hint}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(t, style: const TextStyle(color: Colors.black54, fontSize: 12))),
        WField(c: ctl, number: number, readOnly: ro, hint: hint),
      ]);

  Future<void> save() async {
    final name = c['name']!.text.trim();
    if (name.isEmpty) return toast(context, 'أدخل اسم الصنف');
    final d = await Db.get();
    final barcode = c['barcode']!.text.trim();
    if (barcode.isNotEmpty) {
      final dup = await d.query('products', where: 'barcode = ? AND _id != ?', whereArgs: [barcode, widget.product?['_id'] ?? -1]);
      if (dup.isNotEmpty) return toast(context, 'الباركود مسجل مسبقًا!');
    }
    final price = num0(c['price']!.text);
    final data = <String, Object?>{
      'name': name,
      'barcode': barcode.isEmpty ? null : barcode,
      'details': c['details']!.text.trim(),
      'notes': c['notes']!.text.trim(),
      'batchNum': c['batchNum']!.text.trim(),
      'category': category,
      'company': company,
      'storageN': storage,
      'currency': currency,
      'buyprice': num0(c['buyprice']!.text),
      'price': price,
      'price_1': c['price_1']!.text.isEmpty ? price : num0(c['price_1']!.text),
      'price_2': c['price_2']!.text.isEmpty ? price : num0(c['price_2']!.text),
      'price_3': price,
      'unit': c['unit']!.text.trim(),
      'unit2': useUnits ? c['unit2']!.text.trim() : '',
      'unit3': useUnits ? c['unit3']!.text.trim() : '',
      'unit2Qty': num0(c['unit2Qty']!.text),
      'unit3Qty': num0(c['unit3Qty']!.text),
      'expairy': c['expairy']!.text.trim(),
      'minQty': num0(c['minQty']!.text),
      'isTaxed': taxed ? 1 : 0,
      'taxValue': taxed ? Prefs.taxPercent : 0,
      'useSerial': serial ? 1 : 0,
      'isServProd': service ? 1 : 0,
    };
    if (isNew) {
      final q = num0(c['quantity']!.text);
      data['quantity'] = q;
      data['time'] = nowIso();
      final id = await d.insert('products', data);
      if (storage != null) await d.insert('product_stock', {'prodId': id, 'storage': storage, 'qty': q});
      if (q > 0) {
        await d.insert('product_traffic', {
          'isArchived': 0, 'isIn': 1, 'prodId': id, 'accountName': '', 'time': nowIso(), 'process': 'رصيد افتتاحي',
          'price': data['buyprice'], 'quantity': q, 'prodUnit': data['unit'], 'total': q * (data['buyprice'] as double), 'storageName': storage,
        });
      }
    } else {
      await d.update('products', data, where: '_id = ?', whereArgs: [widget.product!['_id']]);
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> addCategory() async {
    final n = TextEditingController();
    if (!await appDialog(context, 'تصنيف جديد', content: WField(c: n, hint: 'اسم التصنيف'))) return;
    if (n.text.trim().isEmpty) return;
    final d = await Db.get();
    await d.insert('product_category', {'name': n.text.trim(), 'time': nowIso()});
    category = n.text.trim();
    loadLists();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: isNew ? 'إضافة صنف جديد' : 'تعديل صنف حالي',
        actions: [IconButton(tooltip: 'حفظ', icon: const Icon(Icons.check), onPressed: save)],
        body: ListView(padding: const EdgeInsets.all(10), children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Theme(
              data: ThemeData(brightness: Brightness.light, useMaterial3: true),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Center(child: Icon(Icons.add_photo_alternate, size: 54, color: C.blue)),
                Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text('باركود الصنف', style: const TextStyle(color: Colors.black54, fontSize: 12))),
                WField(
                  c: c['barcode']!,
                  hint: 'اتركه فارغًا إن لم يوجد',
                  suffix: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: 'توليد باركود', icon: const Icon(Icons.autorenew, color: Colors.black54), onPressed: genBarcode),
                    ScanButton(color: C.blue, onCode: (v) => setState(() => c['barcode']!.text = v)),
                  ]),
                ),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('الضريبة على الصنف', style: TextStyle(color: Colors.black54, fontSize: 12)), value: taxed, onChanged: (v) => setState(() => taxed = v!)),
                lbl('اسم الصنف بالمواصفات تفصيلي', c['name']!),
                lbl('ملاحظات على الصنف', c['notes']!),
                lbl('رقم التشغيلة الخاص بالصنف', c['batchNum']!),
                dd('عملة الصنف', currency, currencies, (v) => setState(() => currency = v)),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: lbl('سعر الشراء', c['buyprice']!, number: true)),
                  const SizedBox(width: 8),
                  Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: dd('التصنيف', category, cats, (v) => setState(() => category = v))),
                    TextButton(onPressed: addCategory, child: const Text('تصنيف جديد', style: TextStyle(fontSize: 11))),
                  ])),
                ]),
                lbl('سعر البيع - تجزئة', c['price']!, number: true),
                lbl('سعر البيع - جملة', c['price_1']!, number: true),
                lbl('سعر البيع - حد أدنى للسعر', c['price_2']!, number: true),
                if (Prefs.b('multiUnits', true)) CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text('إدخال وحدة الصنف  (الوحدة الافتراضية: ${c['unit']!.text})', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  value: useUnits,
                  onChanged: (v) => setState(() => useUnits = v!),
                ),
                if (useUnits)
                  Row(children: [
                    Expanded(child: dd('وحدة 1', c['unit']!.text.isEmpty ? null : c['unit']!.text, units, (v) => setState(() => c['unit']!.text = v ?? ''))),
                    const SizedBox(width: 6),
                    Expanded(child: dd('وحدة 2', c['unit2']!.text.isEmpty ? null : c['unit2']!.text, units, (v) => setState(() => c['unit2']!.text = v ?? ''))),
                    const SizedBox(width: 6),
                    Expanded(child: dd('وحدة 3', c['unit3']!.text.isEmpty ? null : c['unit3']!.text, units, (v) => setState(() => c['unit3']!.text = v ?? ''))),
                  ])
                else
                  dd('الوحدة', c['unit']!.text.isEmpty ? null : c['unit']!.text, units, (v) => setState(() => c['unit']!.text = v ?? '')),
                if (useUnits)
                  Row(children: [
                    Expanded(child: lbl('الكمية (وحدة 1)', c['quantity']!, number: true, ro: !isNew)),
                    const SizedBox(width: 6),
                    Expanded(child: lbl('= وحدة 2', c['unit2Qty']!, number: true)),
                    const SizedBox(width: 6),
                    Expanded(child: lbl('= وحدة 3', c['unit3Qty']!, number: true)),
                  ])
                else
                  lbl('الكمية المتوفرة في المخزن (بالحبة)', c['quantity']!, number: true, ro: !isNew),
                lbl('حد التنبيه (الحد الأدنى للكمية)', c['minQty']!, number: true),
                dd('اسم الشركة', company, companies, (v) => setState(() => company = v), hint: 'بدون اسم'),
                if (Prefs.b('showExpiry', true)) lbl('تاريخ انتهاء صلاحية الصنف', c['expairy']!, hint: 'yyyy-mm-dd'),
                dd('اسم المخزن', storage, stores, (v) => setState(() => storage = v)),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: Text('إدخال الرقم التسلسلي للصنف ${c['name']!.text}', style: const TextStyle(color: Colors.black54, fontSize: 12)), value: serial, onChanged: (v) => setState(() => serial = v!)),
                CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, title: const Text('خدمة (بدون مخزون)', style: TextStyle(color: Colors.black54, fontSize: 12)), value: service, onChanged: (v) => setState(() => service = v!)),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  if (!isNew)
                    GradBtn('حذف الصنف', red: true, onTap: () async {
                      if (!await appDialog(context, 'حذف الصنف؟', ok: 'حذف')) return;
                      final d = await Db.get();
                      await d.delete('products', where: '_id = ?', whereArgs: [widget.product!['_id']]);
                      await d.delete('product_stock', where: 'prodId = ?', whereArgs: [widget.product!['_id']]);
                      if (mounted) Navigator.pop(context);
                    }),
                  GradBtn('حفظ البيانات', onTap: save),
                ]),
              ]),
            ),
          ),
        ]),
      );
}

class MinStockScreen extends StatefulWidget {
  const MinStockScreen({super.key});
  @override
  State<MinStockScreen> createState() => _MinStockScreenState();
}

class _MinStockScreenState extends State<MinStockScreen> {
  List<Map<String, Object?>> rows = [];
  double? threshold;

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('products',
        where: threshold == null ? 'isServProd IS NOT 1 AND quantity <= COALESCE(minQty,0)' : 'isServProd IS NOT 1 AND quantity <= ?',
        whereArgs: threshold == null ? null : [threshold],
        orderBy: 'quantity');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'أصناف تنفذ قريبًا من المخزن',
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: GradBtn(threshold == null ? 'إضغط لتحديد الكمية' : 'الكمية أقل من أو تساوي ${money(threshold)}', onTap: () async {
              final q = TextEditingController();
              if (!await appDialog(context, 'فرز كمية الأصناف حسب', content: WField(c: q, hint: 'الكمية', number: true))) return;
              threshold = num0(q.text);
              load();
            }),
          ),
          const THead(['الكمية', 'اسم الصنف']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TRow([Text(money(rows[i]['quantity'] as num), style: const TextStyle(color: Colors.red)), Text('${rows[i]['name']}')], index: i),
            ),
          ),
        ]),
      );
}
