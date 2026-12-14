import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../db.dart';
import '../lock.dart';
import '../prefs.dart';
import '../pdf_service.dart';
import '../scanner.dart';
import '../services.dart';
import '../xlsx.dart';
import 'package:share_plus/share_plus.dart';
import '../ui.dart';
import '../widgets.dart';
import 'import_screen.dart';
import 'warehouse_screen.dart';

class AvailableProducts extends StatefulWidget {
  const AvailableProducts({super.key});
  @override
  State<AvailableProducts> createState() => _AvailableProductsState();
}

class _AvailableProductsState extends State<AvailableProducts> {
  static const sorts = [
    'الاسم (أ - ي)', 'الاسم (ي - أ)', 'أقل كمية', 'أعلى كمية', 'أقل سعر', 'أعلى سعر',
    'تاريخ الإنشاء (الأقدم)', 'تاريخ الإنشاء (الأحدث)', 'آخر تعامل (الأقدم)', 'آخر تعامل (الأحدث)',
    'تاريخ الانتهاء (الأقرب)', 'تاريخ الانتهاء (الأبعد)',
  ];
  static const columns = ['م', 'الصنف', 'الباركود', 'التصنيف', 'المخزن', 'الكمية', 'سعر الشراء', 'سعر البيع'];

  List<Map<String, Object?>> rows = [];
  String q = '';
  int sort = 0;
  String? category, store, company;
  final selected = {...columns};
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
    final r = await d.rawQuery(
        'SELECT p.*, (SELECT MAX(time) FROM product_traffic t WHERE t.prodId = p._id) AS lastDeal FROM products p '
        'WHERE (p.name LIKE ? OR p.barcode LIKE ?)${category == null ? '' : ' AND p.category = ?'}${store == null ? '' : ' AND p.storageN = ?'}${company == null ? '' : ' AND p.company = ?'}',
        [like, like, if (category != null) category, if (store != null) store, if (company != null) company]);
    final list = [...r]..sort(compare);
    if (mounted) setState(() => rows = list);
  }

  int compare(Map<String, Object?> a, Map<String, Object?> b) {
    int by(String k) {
      final x = a[k], y = b[k];
      if (x is num && y is num) return x.compareTo(y);
      return '${x ?? ''}'.toLowerCase().compareTo('${y ?? ''}'.toLowerCase());
    }

    final key = const ['name', 'quantity', 'price', 'time', 'lastDeal', 'expairy'][sort ~/ 2];
    // products without an expiry date go last in both directions
    if (key == 'expairy') {
      final x = '${a[key] ?? ''}'.isEmpty, y = '${b[key] ?? ''}'.isEmpty;
      if (x != y) return x ? 1 : -1;
    }
    return sort.isOdd ? -by(key) : by(key);
  }

  int? daysLeft(String? exp) {
    final d = DateTime.tryParse(exp ?? '');
    return d?.difference(DateTime.now()).inDays;
  }

  String cell(String column, int i) {
    final p = rows[i];
    return switch (column) {
      'م' => '${i + 1}',
      'الصنف' => '${p['name']}',
      'الباركود' => '${p['barcode'] ?? ''}',
      'التصنيف' => '${p['category'] ?? ''}',
      'المخزن' => '${p['storageN'] ?? ''}',
      'الكمية' => money(p['quantity'] as num),
      'سعر الشراء' => money(p['buyprice'] as num),
      _ => money(p['price'] as num),
    };
  }

  String get reportTitle => 'الأصناف المتوفرة في ${store == null ? 'جميع المخازن' : store!}${category == null ? '' : ' - $category'}${company == null ? '' : ' - $company'}';

  Future<void> pdf({required bool preview, bool image = false}) async {
    // the PDF table is laid out left to right
    final cols = [for (final c in columns) if (selected.contains(c)) c].reversed.toList();
    if (cols.isEmpty) return toast(context, 'حدد أعمدة التقرير');
    await PdfService.report(reportTitle, cols, [for (var i = 0; i < rows.length; i++) [for (final c in cols) cell(c, i)]], preview: preview, image: image);
  }

  Future<void> excel() async {
    final cols = [for (final c in columns) if (selected.contains(c)) c];
    if (cols.isEmpty) return toast(context, 'حدد أعمدة التقرير');
    final bytes = xlsxBytes([cols, for (var i = 0; i < rows.length; i++) [for (final c in cols) cell(c, i).replaceAll(',', '')]]);
    await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], fileNameOverrides: ['products.xlsx']));
  }

  Future<void> chooseColumns(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
            backgroundColor: Colors.white,
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final x in columns)
                  CheckboxListTile(
                    dense: true,
                    title: Text(x, style: const TextStyle(color: Colors.black87)),
                    value: selected.contains(x),
                    onChanged: (v) => set(() => v! ? selected.add(x) : selected.remove(x)),
                  ),
              ]),
            ),
            actions: [GradBtn('حسنا', onTap: () => Navigator.pop(c))],
          ),
        ),
      );

  Future<void> options() async {
    final d = await Db.get();
    Future<List<String>> names(String t) async => [for (final r in await d.query(t, orderBy: '_id')) '${r['name']}'];
    final cats = await names('product_category'), stores = await names('product_storage'), companies = await names('product_company');
    if (!mounted) return;

    Widget pick<T>(T value, List<(T, String)> items, void Function(T) on) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DropdownButtonFormField<T>(
            value: value,
            isExpanded: true,
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87, fontSize: 13),
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            items: [for (final i in items) DropdownMenuItem<T>(value: i.$1, child: Text(i.$2))],
            onChanged: (v) => on(v as T),
          ),
        );

    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        Future<void> apply(VoidCallback change) async {
          change();
          set(() {});
          await load();
        }

        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('فرز الأصناف حسب', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              pick<int>(sort, [for (var i = 0; i < sorts.length; i++) (i, sorts[i])], (v) => apply(() => sort = v)),
              pick<String?>(category, [(null, 'جميع التصنيفات'), for (final x in cats) (x, x)], (v) => apply(() => category = v)),
              pick<String?>(store, [(null, 'جميع المخازن'), for (final x in stores) (x, x)], (v) => apply(() => store = v)),
              if (Prefs.b('prodCompany', true)) pick<String?>(company, [(null, 'جميع الشركات'), for (final x in companies) (x, x)], (v) => apply(() => company = v)),
              TextButton(
                onPressed: () async {
                  await chooseColumns(c);
                  set(() {});
                },
                child: Text('أعمدة التقرير المحدد: ${selected.length} من ${columns.length}'),
              ),
              const Text('PDF', style: TextStyle(color: Colors.black54)),
              GradBtn('فتح', width: double.infinity, onTap: () => pdf(preview: true)),
              const SizedBox(height: 6),
              GradBtn('مشاركة', width: double.infinity, onTap: () => pdf(preview: false)),
              const SizedBox(height: 6),
              GradBtn('مشاركة كصورة', width: double.infinity, onTap: () => pdf(preview: false, image: true)),
              const SizedBox(height: 8),
              const Text('إكسل', style: TextStyle(color: Colors.black54)),
              GradBtn('فتح أو مشاركة', width: double.infinity, onTap: excel),
            ]),
          ),
          actions: [GradBtn('رجوع', red: true, onTap: () => Navigator.pop(c))],
        );
      }),
    );
  }

  Widget picture(String? path) => path != null && path.isNotEmpty && File(path).existsSync()
      ? Image.file(File(path), width: 34, height: 34, fit: BoxFit.cover, cacheWidth: 100)
      : const Icon(Icons.image_outlined, color: Colors.black26);

  @override
  Widget build(BuildContext context) => AppPage(
        title: store == null ? 'الأصناف المتوفرة في جميع المخازن' : 'الأصناف المتوفرة في $store',
        actions: [
          IconButton(
              icon: const Icon(Icons.upload_file),
              tooltip: 'استيراد الأصناف من اكسل',
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportProductsScreen()));
                load();
              }),
          IconButton(icon: const Icon(Icons.picture_as_pdf_outlined), tooltip: 'طباعة تقرير للأصناف', onPressed: options),
        ],
        body: Column(children: [
          Text('الأصناف المعرّفة : ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.sort), tooltip: 'فرز الأصناف', onPressed: options),
              Expanded(
                  child: WField(
                c: searchCtl,
                hint: Prefs.b('prodBarcode', true) ? 'اسم الصنف او رقم الباركود' : 'اسم الصنف',
                fill: Colors.white,
                prefix: const Icon(Icons.search, color: Colors.black38, size: 18),
                suffix: !Prefs.b('prodBarcode', true)
                    ? null
                    : ScanButton(color: Colors.black87, onCode: (code) {
                        searchCtl.text = code;
                        q = code;
                        load();
                      }),
                onChanged: (v) {
                  q = v;
                  load();
                },
              )),
            ]),
          ),
          THead(['الصورة', 'الصنف', 'السعر', 'الكمية', if (showExpiry) 'الأيام المتبقية قبل الانتهاء']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                final dl = daysLeft(r['expairy'] as String?);
                return TRow([
                  picture(r['image'] as String?),
                  Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), color: C.field, child: Text(money(r['price'] as num))),
                  Text(money(r['quantity'] as num)),
                  if (showExpiry) Text(dl == null ? '—' : '$dl', style: TextStyle(color: dl == null ? null : dl <= 0 ? Colors.red : dl <= 30 ? Colors.orange : null)),
                ], index: i, onTap: () async {
                  if (!await guard(context, 'lockProducts') || !context.mounted) return;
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
  static const keys = ['barcode', 'name', 'notes', 'batchNum', 'buyprice', 'price', 'price_1', 'price_2', 'unit', 'unit2', 'unit3', 'quantity', 'unit2Qty', 'unit3Qty', 'expairy', 'taxValue', 'minQty', 'consumerPrice'];
  bool taxed = false, useUnits = false, serial = false, service = false, consumer = false;
  /// An older product whose 2nd and 3rd units are larger than the first.
  bool legacy = false;
  int defUnit = 1;
  String loadedQty = '';
  String? category, company, storage, currency;
  List<String> cats = [], companies = [], stores = [], units = [], currencies = [];
  String serials = '';
  String? image;

  bool get isNew => widget.product == null;
  bool get sBarcode => Prefs.b('prodBarcode', true);
  bool get sGen => Prefs.b('autoBarcode', true);
  bool get sExpiry => Prefs.b('showExpiry', true);
  bool get sUnits => Prefs.b('multiUnits', true);
  bool get sCompany => Prefs.b('prodCompany', true);
  bool get sSerial => Prefs.b('prodSerial', true);
  bool get sBatch => Prefs.b('prodBatch', true);
  String get unitName => c['unit']!.text.isEmpty ? 'حبة' : c['unit']!.text;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    for (final k in keys) {
      final v = p?[k];
      c[k] = TextEditingController(text: p == null || v == null ? '' : (v is num ? money(v).replaceAll(',', '') : '$v'));
    }
    if (isNew) c['taxValue']!.text = '${Prefs.taxPercent}';
    loadedQty = c['quantity']!.text;
    service = (p?['isServProd'] ?? 0) == 1;
    consumer = p?['consumerPrice'] != null;
    defUnit = (p?['defUnit'] as num?)?.toInt() ?? 1;
    legacy = p != null && p['unitDesc'] != 1 && '${p['unit2'] ?? ''}'.isNotEmpty;
    taxed = (p?['isTaxed'] ?? 0) == 1;
    serial = (p?['useSerial'] ?? 0) == 1;
    useUnits = sUnits && ((p?['unit2'] ?? '') as String).isNotEmpty;
    category = p?['category'] as String?;
    company = p?['company'] as String?;
    storage = p?['storageN'] as String?;
    currency = p?['currency'] as String?;
    image = p?['image'] as String?;
    loadLists();
    if (isNew && sBarcode && sGen) genBarcode();
    if (!isNew) {
      Db.get().then((d) => d.query('product_serials', where: 'prodId = ?', whereArgs: [p!['_id']])).then((r) {
        if (mounted) setState(() => serials = r.map((e) => '${e['serial']}').join('\n'));
      });
    }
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

  Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text(t, style: const TextStyle(color: Colors.black54, fontSize: 12)));

  Widget dd(String lbl, String? v, List<String> items, void Function(String?) on, {String hint = 'اختر', String? link, VoidCallback? onLink}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          if (link != null) InkWell(onTap: onLink, child: Text(link, style: const TextStyle(color: C.blue, fontSize: 11, fontWeight: FontWeight.bold))) else const SizedBox(),
          label(lbl),
        ]),
        DropdownButtonFormField<String>(
          value: items.contains(v) ? v : null,
          isDense: true,
          isExpanded: true,
          dropdownColor: Colors.white,
          style: const TextStyle(color: Colors.black87, fontSize: 14),
          hint: Text(hint, style: const TextStyle(color: Colors.black38)),
          decoration: InputDecoration(filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Colors.black26))),
          items: [for (final x in items) DropdownMenuItem(value: x, child: Text(x))],
          onChanged: on,
        ),
      ]);

  /// Offers only the units the other two slots do not use; the 2nd and 3rd can be emptied again.
  Widget unitPicker(String key) {
    const none = 'فارغ';
    final used = {for (final k in const ['unit', 'unit2', 'unit3']) if (k != key) c[k]!.text};
    final value = c[key]!.text;
    return dd('', value.isEmpty ? null : value, [if (key != 'unit') none, ...units.where((u) => !used.contains(u))], (v) {
      setState(() {
        c[key]!.text = v == null || v == none ? '' : v;
        if (c[key]!.text.isEmpty) c['${key}Qty']?.clear();
      });
      if (legacy || c[key]!.text.isEmpty) return;
      if (key == 'unit2') toast(context, 'ادخل عدد ال${c[key]!.text} في كل $unitName');
      if (key == 'unit3' && c['unit2']!.text.isNotEmpty) toast(context, 'ادخل عدد ال${c[key]!.text} في كل ${c['unit2']!.text}');
    }, hint: none);
  }

  /// The count under a unit slot; it cannot be typed before the unit is chosen.
  Widget unitCount(String key) {
    final empty = c[key]!.text.isEmpty;
    final field = WField(c: c['${key}Qty']!, number: true, center: true, readOnly: empty, hint: legacy ? 'معامل' : 'العدد');
    if (!empty) return field;
    return GestureDetector(onTap: () => toast(context, 'قم باختيار وحدة الصنف أولاً'), child: AbsorbPointer(child: field));
  }

  void nextDefaultUnit() {
    final slots = [for (var i = 0; i < 3; i++) if (c[const ['unit', 'unit2', 'unit3'][i]]!.text.isNotEmpty) i + 1];
    if (slots.isEmpty) return toast(context, 'قم باختيار وحدة الصنف أولاً');
    setState(() => defUnit = slots[(slots.indexOf(defUnit) + 1) % slots.length]);
    toast(context, 'تم تغيير الوحدة الافتراضية إلى $defaultName');
  }

  String get defaultName {
    final v = c[const ['unit', 'unit2', 'unit3'][(defUnit - 1).clamp(0, 2)]]!.text;
    return v.isEmpty ? unitName : v;
  }

  Widget lbl(String t, TextEditingController ctl, {bool number = false, bool ro = false, String? hint}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label(t), WField(c: ctl, number: number, readOnly: ro, hint: hint)]);

  Widget check(String t, bool v, ValueChanged<bool?> on) => CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(t, textAlign: TextAlign.end, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      value: v,
      onChanged: on);

  Future<void> pickDate() async {
    final init = DateTime.tryParse(c['expairy']!.text) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2000), lastDate: DateTime(2100), helpText: 'اختيار التاريخ', cancelText: 'الإلغاء', confirmText: 'حسنًا');
    if (d != null) setState(() => c['expairy']!.text = d.toIso8601String().substring(0, 10));
  }

  Future<void> quickAdd(String table, String title, String hint, void Function(String) set) async {
    final n = TextEditingController();
    if (!await appDialog(context, title, content: WField(c: n, hint: hint))) return;
    final v = n.text.trim();
    if (v.isEmpty) return;
    final d = await Db.get();
    if ((await d.query(table, where: 'name = ?', whereArgs: [v])).isNotEmpty) {
      if (mounted) toast(context, 'الاسم موجود مسبقًا!');
      return;
    }
    await d.insert(table, {'name': v, 'time': nowIso()});
    set(v);
    loadLists();
  }

  Future<void> pickImage() async {
    final src = await showDialog<ImageSource>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          GradBtn('استخدام الكاميرا', icon: Icons.photo_camera, width: double.infinity, onTap: () => Navigator.pop(c, ImageSource.camera)),
          const SizedBox(height: 8),
          GradBtn('اختيار صورة من الجهاز', icon: Icons.photo_library, width: double.infinity, onTap: () => Navigator.pop(c, ImageSource.gallery)),
          if (image != null) ...[const SizedBox(height: 8), GradBtn('إزالة الصورة', red: true, width: double.infinity, onTap: () {
            Navigator.pop(c);
            setState(() => image = null);
          })],
        ]),
      ),
    );
    if (src == null) return;
    try {
      final f = await ImagePicker().pickImage(source: src, maxWidth: 800, imageQuality: 80);
      if (f == null) return;
      final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'prod_images'));
      await dir.create(recursive: true);
      final dest = p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}${p.extension(f.path)}');
      await File(f.path).copy(dest);
      if (mounted) setState(() => image = dest);
    } catch (e) {
      if (mounted) toast(context, 'تعذر فتح الكاميرا أو المعرض، تأكد من منح الإذن للتطبيق');
    }
  }

  Future<void> printLabels() async {
    final code = c['barcode']!.text.trim();
    if (code.isEmpty) return toast(context, 'أدخل باركود الصنف أولًا');
    final n = TextEditingController(text: '1');
    if (!await appDialog(context, 'طباعة ملصقات الباركود', content: WField(c: n, number: true, center: true, label: 'عدد الملصقات'), ok: 'طباعة')) return;
    await PdfService.barcodeLabels({'barcode': code, 'name': c['name']!.text, 'price': num0(c['price']!.text)}, num0(n.text).toInt().clamp(1, 500));
  }

  Future<void> editSerials() async {
    final t = TextEditingController(text: serials);
    final ok = await appDialog(context, 'الرقم التسلسلي للصنف ${c['name']!.text}',
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('أدخل كل رقم تسلسلي في سطر مستقل', style: TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 8),
          WField(c: t, lines: 6, hint: 'الأرقام التسلسلية'),
        ]),
        ok: 'حفظ');
    if (ok) setState(() => serials = t.text);
  }

  Future<void> save() async {
    final name = c['name']!.text.trim();
    if (name.isEmpty) return toast(context, 'أدخل اسم الصنف');
    final d = await Db.get();
    final barcode = sBarcode ? c['barcode']!.text.trim() : '';
    if (barcode.isNotEmpty) {
      final dup = await d.query('products', where: 'barcode = ? AND _id != ?', whereArgs: [barcode, widget.product?['_id'] ?? -1]);
      if (dup.isNotEmpty) return toast(context, 'الباركود مسجل مسبقًا!');
    }
    final dupName = await d.query('products', where: 'name = ? AND _id != ?', whereArgs: [name, widget.product?['_id'] ?? -1]);
    if (dupName.isNotEmpty) {
      if (!mounted) return;
      if (!await appDialog(context, 'اسم الصنف موجود مسبقًا هل تريد المتابعة؟', ok: 'إضافة', cancel: 'رجوع')) return;
    }
    if (useUnits && !legacy) {
      final has2 = c['unit2']!.text.isNotEmpty, has3 = c['unit3']!.text.isNotEmpty;
      if (!mounted) return;
      if (has3 && !has2) return toast(context, 'اختر الوحدة الثانية قبل الثالثة');
      if ((has2 && num0(c['unit2Qty']!.text) <= 0) || (has3 && num0(c['unit3Qty']!.text) <= 0)) return toast(context, 'أدخل عدد الوحدة');
    }
    final price = num0(c['price']!.text);
    final data = <String, Object?>{
      'name': name,
      'barcode': barcode.isEmpty ? null : barcode,
      'notes': c['notes']!.text.trim(),
      'batchNum': c['batchNum']!.text.trim(),
      'category': category,
      'company': sCompany ? company : null,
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
      'expairy': sExpiry ? c['expairy']!.text.trim() : '',
      'isTaxed': taxed ? 1 : 0,
      'taxValue': taxed ? num0(c['taxValue']!.text) : 0,
      'useSerial': serial ? 1 : 0,
      'image': image,
      'unitDesc': legacy && useUnits ? 0 : 1,
      'defUnit': useUnits ? defUnit : 1,
      'isServProd': service ? 1 : 0,
      'minQty': c['minQty']!.text.trim().isEmpty ? null : num0(c['minQty']!.text),
      'consumerPrice': consumer ? num0(c['consumerPrice']!.text) : null,
    };
    // the field shows a rounded figure: an untouched one must not change the stock
    final q = !isNew && c['quantity']!.text == loadedQty ? (widget.product!['quantity'] as num?)?.toDouble() ?? 0 : num0(c['quantity']!.text);
    int id;
    if (isNew) {
      data['quantity'] = q;
      data['time'] = nowIso();
      id = await d.insert('products', data);
      if (storage != null) await d.insert('product_stock', {'prodId': id, 'storage': storage, 'qty': q});
      if (q > 0) {
        await d.insert('product_traffic', {
          'isArchived': 0, 'isIn': 1, 'prodId': id, 'accountName': '', 'time': nowIso(), 'process': 'رصيد افتتاحي',
          'price': data['buyprice'], 'quantity': q, 'prodUnit': data['unit'], 'total': q * (data['buyprice'] as double), 'storageName': storage,
        });
      }
    } else {
      id = widget.product!['_id'] as int;
      final old = (widget.product!['quantity'] as num?)?.toDouble() ?? 0;
      data['quantity'] = q;
      await d.update('products', data, where: '_id = ?', whereArgs: [id]);
      final oldStore = widget.product!['storageN'];
      if (oldStore != null && storage != null && oldStore != storage) {
        final from = await d.query('product_stock', where: 'prodId = ? AND storage = ?', whereArgs: [id, oldStore]);
        if (from.isNotEmpty) {
          final moved = await d.rawUpdate('UPDATE product_stock SET qty = qty + ? WHERE prodId = ? AND storage = ?', [from.first['qty'], id, storage]);
          if (moved == 0) {
            await d.insert('product_stock', {'prodId': id, 'storage': storage, 'qty': from.first['qty']});
          }
          await d.delete('product_stock', where: '_id = ?', whereArgs: [from.first['_id']]);
        }
      }
      final delta = q - old;
      if (delta != 0 && storage != null) {
        final st = await d.query('product_stock', where: 'prodId = ? AND storage = ?', whereArgs: [id, storage]);
        if (st.isEmpty) {
          await d.insert('product_stock', {'prodId': id, 'storage': storage, 'qty': q});
        } else {
          await d.rawUpdate('UPDATE product_stock SET qty = qty + ? WHERE prodId = ? AND storage = ?', [delta, id, storage]);
        }
        await d.insert('product_traffic', {
          'isArchived': 0, 'isIn': delta > 0 ? 1 : 0, 'prodId': id, 'accountName': '', 'time': nowIso(), 'process': 'تعديل رصيد',
          'price': data['buyprice'], 'quantity': delta.abs(), 'prodUnit': data['unit'], 'total': delta.abs() * (data['buyprice'] as double), 'storageName': storage,
        });
      }
    }
    if (serial) {
      await d.delete('product_serials', where: 'prodId = ?', whereArgs: [id]);
      for (final line in serials.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet()) {
        await d.insert('product_serials', {'prodId': id, 'serial': line, 'sold': 0});
      }
    }
    if (mounted) {
      toast(context, 'تم حفظ الصنف');
      Navigator.pop(context);
    }
  }

  Future<void> remove() async {
    if (!await appDialog(context, 'حذف الصنف ${c['name']!.text}؟', ok: 'حذف')) return;
    final d = await Db.get();
    final id = widget.product!['_id'];
    await d.delete('products', where: '_id = ?', whereArgs: [id]);
    await d.delete('product_stock', where: 'prodId = ?', whereArgs: [id]);
    await d.delete('product_serials', where: 'prodId = ?', whereArgs: [id]);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final u = 'لل$unitName';
    return AppPage(
      title: isNew ? 'إضافة صنف جديد' : 'تعديل صنف حالي',
      actions: [IconButton(tooltip: 'حفظ', icon: const Icon(Icons.check), onPressed: save)],
      body: ListView(padding: const EdgeInsets.all(10), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Theme(
            data: ThemeData(brightness: Brightness.light, useMaterial3: true),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: InkWell(
                  onTap: pickImage,
                  child: image != null && File(image!).existsSync()
                      ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(image!), width: 110, height: 110, fit: BoxFit.cover))
                      : const Icon(Icons.add_photo_alternate, size: 64, color: C.blue),
                ),
              ),
              check('تفعيل سعر المستهلك للصنف', consumer, (v) => setState(() => consumer = v!)),
              if (consumer) lbl('سعر المستهلك', c['consumerPrice']!, number: true),
              if (sBarcode)
                Row(children: [
                  ScanButton(color: Colors.black87, size: 32, onCode: (v) => setState(() => c['barcode']!.text = v)),
                  Expanded(child: WField(c: c['barcode']!, hint: 'باركود الصنف', center: true, suffix: sGen ? IconButton(tooltip: 'توليد باركود', icon: const Icon(Icons.autorenew, color: Colors.black54, size: 20), onPressed: genBarcode) : null)),
                ]),
              if (Prefs.taxEnabled) ...[
                check('تفعيل الضريبة على الصنف', taxed, (v) => setState(() => taxed = v!)),
                if (taxed) WField(c: c['taxValue']!, number: true, center: true, hint: 'نسبة الضريبة %'),
              ],
              lbl('اسم الصنف بالكامل', c['name']!),
              check('تعيين كصنف خدمي', service, (v) => setState(() => service = v!)),
              lbl('ملاحظات إضافية على الصنف', c['notes']!),
              if (sBatch) lbl('رقم التشغيلة الخاص بالصنف', c['batchNum']!),
              dd('عملة الصنف', currency, currencies, (v) => setState(() => currency = v)),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: lbl('سعر الشراء $u', c['buyprice']!, number: true, hint: currency)),
                const SizedBox(width: 8),
                Expanded(child: dd('التصنيف', category, cats, (v) => setState(() => category = v), hint: 'بدون تصنيف', link: 'تصنيف جديد', onLink: () => quickAdd('product_category', 'تصنيف جديد', 'اسم التصنيف', (v) => category = v))),
              ]),
              lbl('سعر البيع - تجزئة $u', c['price']!, number: true),
              lbl('سعر البيع - جملة $u', c['price_1']!, number: true),
              lbl('سعر البيع - حد أدنى للسعر $u', c['price_2']!, number: true),
              if (sUnits)
                check('تفعيل وحدة الصنف', useUnits, (v) {
                  setState(() => useUnits = v!);
                  if (v! && !legacy) toast(context, 'ادخل وحدات الصنف ${c['name']!.text.trim()} من الأكبر للأصغر، مثلاً: طن، كيلو، جرام');
                }),
              if (useUnits) ...[
                GradBtn('إضافة وحدة صنف', width: double.infinity, onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const NameListScreen(table: 'product_units', title: 'إضافة وحدة صنف جديدة', label: 'اسم وحدة الصنف', saveLabel: 'حفظ الوحدة')));
                  loadLists();
                }),
                Row(children: [
                  Expanded(child: unitPicker('unit')),
                  const SizedBox(width: 6),
                  Expanded(child: unitPicker('unit2')),
                  const SizedBox(width: 6),
                  Expanded(child: unitPicker('unit3')),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  const Expanded(child: WField(readOnly: true, hint: '1', center: true)),
                  const SizedBox(width: 6),
                  Expanded(child: unitCount('unit2')),
                  const SizedBox(width: 6),
                  Expanded(child: unitCount('unit3')),
                ]),
                const SizedBox(height: 8),
                GradBtn('الوحدة الافتراضية: $defaultName', width: double.infinity, onTap: nextDefaultUnit),
              ],
              lbl('الكمية المتوفرة في المخزن (بال$unitName)', c['quantity']!, number: true),
              if (!service) lbl('الحد الأدنى للكمية (اختياري)', c['minQty']!, number: true),
              if (sCompany) dd('اسم الشركة', company, companies, (v) => setState(() => company = v), hint: 'اختر اسم الشركة', link: 'شركة جديدة', onLink: () => quickAdd('product_company', 'شركة جديدة', 'اسم الشركة', (v) => company = v)),
              if (sExpiry) ...[
                label('تاريخ الانتهاء (سنة - شهر - يوم)'),
                InkWell(onTap: pickDate, child: IgnorePointer(child: WField(c: c['expairy']!, readOnly: true, center: true, hint: 'اختر التاريخ', suffix: const Icon(Icons.calendar_today, size: 18, color: Colors.black54)))),
              ],
              dd('اسم المخزن', storage, stores, (v) => setState(() => storage = v), link: 'إضافة مخزن', onLink: () => quickAdd('product_storage', 'إضافة مخزن', 'اسم المخزن', (v) => storage = v)),
              if (sSerial) check('ادخال رقم التسلسلي للصنف ${c['name']!.text}', serial, (v) => setState(() => serial = v!)),
              const SizedBox(height: 8),
              if (sSerial && serial) ...[GradBtn('إضافة وتعديل الرقم التسلسلي', height: 44, width: double.infinity, onTap: editSerials), const SizedBox(height: 8)],
              if (sBarcode && sGen) ...[GradBtn('طباعة ملصق الباركود', icon: Icons.print, height: 44, width: double.infinity, onTap: printLabels), const SizedBox(height: 8)],
              GradBtn('حفظ البيانات', height: 46, width: double.infinity, onTap: save),
              if (!isNew) ...[const SizedBox(height: 8), GradBtn('حذف الصنف', red: true, height: 44, width: double.infinity, onTap: remove)],
            ]),
          ),
        ),
      ]),
    );
  }
}
