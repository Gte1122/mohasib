import '../dates.dart';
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
import 'report_widgets.dart';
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
  static const columns = ['م (التسلسل)', 'اسم الصنف', 'الكمية', 'سعر الشراء', 'سعر البيع', 'إجمالي الشراء', 'إجمالي البيع', 'العملة'];

  List<Map<String, Object?>> rows = [];
  List<String> storeNames = [];
  String q = '';
  int sort = 0;
  String? category, store, company, currency;
  final selected = {...columns};
  final searchCtl = TextEditingController();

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
        'WHERE (p.name LIKE ? OR p.barcode LIKE ?)${category == null ? '' : ' AND p.category = ?'}${store == null ? '' : ' AND p.storageN = ?'}'
        '${company == null ? '' : ' AND p.company = ?'}${currency == null ? '' : ' AND p.currency = ?'}',
        [like, like, if (category != null) category, if (store != null) store, if (company != null) company, if (currency != null) currency]);
    final list = [...r]..sort(compare);
    final stores = await d.query('product_storage', orderBy: '_id');
    if (mounted) {
      setState(() {
        rows = list;
        storeNames = [for (final x in stores) '${x['name']}'];
      });
    }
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

  String cell(String column, int i) {
    final p = rows[i];
    final q = (p['quantity'] as num).toDouble();
    final buy = (p['buyprice'] as num).toDouble(), sell = (p['price'] as num).toDouble();
    return switch (column) {
      'م (التسلسل)' => '${i + 1}',
      'اسم الصنف' => '${p['name']}',
      'الكمية' => money(q),
      'سعر الشراء' => money(buy),
      'سعر البيع' => money(sell),
      'إجمالي الشراء' => money(q * buy),
      'إجمالي البيع' => money(q * sell),
      _ => '${p['currency'] ?? Prefs.currency}',
    };
  }

  String get reportTitle => 'الأصناف المتوفرة في ${store == null ? 'جميع المخازن' : store!}${category == null ? '' : ' - $category'}${company == null ? '' : ' - $company'}';

  Future<void> export(bool excel, String action) async {
    final cols = [for (final c in columns) if (selected.contains(c)) c];
    if (cols.isEmpty) return toast(context, 'حدد أعمدة التقرير');
    if (excel) {
      final bytes = xlsxBytes([cols, for (var i = 0; i < rows.length; i++) [for (final c in cols) cell(c, i).replaceAll(',', '')]]);
      await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], fileNameOverrides: ['products.xlsx']));
    } else {
      // the PDF table is laid out left to right
      final rtl = cols.reversed.toList();
      await PdfService.report(reportTitle, rtl, [for (var i = 0; i < rows.length; i++) [for (final c in rtl) cell(c, i)]], preview: action == 'open', image: action == 'image');
    }
  }

  /// "فرز الأصناف حسب": order, filters, report columns and export.
  Future<void> options() async {
    final d = await Db.get();
    Future<List<String>> names(String t) async => [for (final r in await d.query(t, orderBy: '_id')) '${r['name']}'];
    final cats = await names('product_category'), stores = await names('product_storage'), companies = await names('product_company'), currencies = await names('currencies');
    if (!mounted) return;
    var excel = false, showColumns = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        Future<void> apply(VoidCallback change) async {
          change();
          await load();
          if (c.mounted) set(() {});
        }

        Widget filter(String label, String all, String? value, List<String> items, void Function(String?) on) => Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                SizedBox(width: 118, child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                Expanded(child: PillDrop(value: value ?? all, items: [all, ...items], onChanged: (v) => apply(() => on(v == all ? null : v)))),
              ]),
            );

        Widget grid(List<Widget> buttons) => Column(children: [
              for (var i = 0; i < buttons.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Expanded(child: buttons[i]),
                    const SizedBox(width: 10),
                    Expanded(child: i + 1 < buttons.length ? buttons[i + 1] : const SizedBox()),
                  ]),
                ),
            ]);

        return Dialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          insetPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: ListView(padding: const EdgeInsets.all(14), shrinkWrap: true, children: [
            const Text('فرز الأصناف حسب :', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            grid([
              for (var i = 0; i < (Prefs.b('showExpiry') ? sorts.length : sorts.length - 2); i++)
                GradBtn(sorts[i], height: 38, outlined: true, on: sort == i, onTap: () => apply(() => sort = i)),
            ]),
            filter('فرز حسب التصنيف :', 'جميع التصنيفات', category, cats, (v) => category = v),
            if (Prefs.b('multiStore')) filter('فرز حسب المخزن :', 'جميع المخازن', store, stores, (v) => store = v),
            if (Prefs.b('prodCompany')) filter('فرز حسب الشركة :', 'جميع الشركات', company, companies, (v) => company = v),
            filter('فرز حسب العملة :', 'جميع العملات', currency, currencies, (v) => currency = v),
            const Divider(color: Colors.white24, height: 24),
            InkWell(
              onTap: () => set(() => showColumns = !showColumns),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('أعمدة التقرير', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                    Text('المحدد: ${selected.length} من ${columns.length}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                Icon(showColumns ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: Colors.white),
              ]),
            ),
            const SizedBox(height: 10),
            if (showColumns)
              grid([
                for (final x in columns)
                  GradBtn(x, height: 38, outlined: true, on: selected.contains(x), onTap: () => set(() => selected.contains(x) ? selected.remove(x) : selected.add(x))),
              ]),
            ExportChoices(excel: excel, onExcel: (v) => set(() => excel = v), label: excel ? 'تقرير إكسل' : 'تقرير PDF', onAction: (a) => export(excel, a)),
          ]),
        );
      }),
    );
  }

  Widget picture(String? path) => path != null && path.isNotEmpty && File(path).existsSync()
      ? Image.file(File(path), width: 34, height: 34, fit: BoxFit.cover, cacheWidth: 100)
      : const SizedBox(width: 34, height: 24);

  @override
  Widget build(BuildContext context) {
    final multi = Prefs.b('multiStore'), barcode = Prefs.b('prodBarcode');
    return AppPage(
      title: !multi ? 'الأصناف المتوفرة في المخزن' : 'الأصناف المتوفرة في ${store ?? 'جميع المخازن'}',
      actions: [
        if (multi)
          PopupMenuButton<String>(
            tooltip: 'المخازن',
            icon: const Icon(Icons.view_list),
            color: C.blue2,
            position: PopupMenuPosition.under,
            onSelected: (v) {
              store = v.isEmpty ? null : v;
              load();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: '', child: Text('جميع المخازن', style: TextStyle(color: Colors.white))),
              for (final n in storeNames) PopupMenuItem(value: n, child: Text(n, style: const TextStyle(color: Colors.white))),
            ],
          ),
      ],
      body: Column(children: [
        Text('الأصناف المعرّفة : ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(children: [
            if (barcode)
              ScanButton(size: 30, onCode: (code) {
                searchCtl.text = code;
                q = code;
                load();
              }),
            Expanded(
              child: TextField(
                controller: searchCtl,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                onChanged: (v) {
                  q = v;
                  load();
                },
                decoration: InputDecoration(
                  hintText: barcode ? 'اسم الصنف او رقم الباركود' : 'اسم الصنف',
                  hintStyle: const TextStyle(color: Colors.white70, fontSize: 13),
                  suffixIcon: const Icon(Icons.search, size: 18, color: Colors.white54),
                  isDense: true,
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Colors.white38)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: C.teal)),
                ),
              ),
            ),
            IconButton(icon: const Icon(Icons.category, color: Colors.white), tooltip: 'فرز الأصناف', onPressed: options),
          ]),
        ),
        const THead(['الصورة', 'الصنف', 'السعر', 'الكمية']),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final r = rows[i];
              return TRow([
                picture(r['image'] as String?),
                Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                  decoration: BoxDecoration(color: const Color(0xFFE6E9EC), borderRadius: BorderRadius.circular(8)),
                  child: Text(money(r['price'] as num)),
                ),
                Text(money(r['quantity'] as num), style: const TextStyle(fontWeight: FontWeight.bold)),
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
}

class ProductForm extends StatefulWidget {
  final Map<String, Object?>? product;
  /// Opened from the store menu: saving a new product leaves an empty form for the next one.
  final bool keepOpen;
  const ProductForm({super.key, this.product, this.keepOpen = false});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final c = <String, TextEditingController>{};
  static const keys = ['barcode', 'name', 'notes', 'batchNum', 'buyprice', 'price', 'price_1', 'price_2', 'unit', 'unit2', 'unit3', 'quantity', 'unit2Qty', 'unit3Qty', 'unit1Qty', 'expairy', 'taxValue', 'minQty', 'consumerPct'];
  bool taxed = false, buyTaxed = false, useUnits = false, serial = false, service = false, consumer = false;
  bool nameMissing = false;
  /// An older product whose 2nd and 3rd units are larger than the first.
  bool legacy = false;
  int defUnit = 1;
  String loadedQty = '';
  String? category, company, storage, currency;
  List<String> cats = [], companies = [], stores = [], units = [], currencies = [];
  String serials = '';
  String? image;

  bool get isNew => widget.product == null;

  /// The «له تاريخ انتهاء» button: null until tapped, then the choice for this product.
  bool? expiryChoice;

  /// On for a new product, and for a saved one that has a date.
  bool get hasExpiry => expiryChoice ?? (isNew || c['expairy']!.text.trim().isNotEmpty);
  bool get sBarcode => Prefs.b('prodBarcode');
  bool get sGen => Prefs.b('autoBarcode');
  bool get sExpiry => Prefs.b('showExpiry');
  bool get sUnits => Prefs.b('multiUnits');
  bool get sCompany => Prefs.b('prodCompany');
  bool get sSerial => Prefs.b('prodSerial');
  bool get sBatch => Prefs.b('prodBatch');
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
    if (isNew && Prefs.b('consumerPriceOn') && num0(Prefs.s('consumerPct')) > 0) c['consumerPct']!.text = Prefs.s('consumerPct');
    loadedQty = c['quantity']!.text;
    service = (p?['isServProd'] ?? 0) == 1;
    consumer = isNew ? c['consumerPct']!.text.isNotEmpty : p!['consumerPct'] != null;
    buyTaxed = (p?['buyTaxed'] ?? 0) == 1;
    defUnit = (p?['defUnit'] as num?)?.toInt() ?? 1;
    legacy = p != null && p['unitDesc'] != 1 && '${p['unit2'] ?? ''}'.isNotEmpty;
    taxed = (p?['isTaxed'] ?? 0) == 1;
    // new items, and items saved before the per-item switches, carry the general tax
    if (Prefs.taxEnabled && p?['buyTaxed'] == null) {
      taxed = buyTaxed = true;
      if (num0(c['taxValue']!.text) <= 0) c['taxValue']!.text = '${Prefs.taxPercent}';
    }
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
      if (!cats.contains(category) && isNew) category = null;
      units = r[3];
      currencies = r[4];
      storage ??= stores.isEmpty ? null : stores.first;
      currency ??= Prefs.currency;
      if (!currencies.contains(currency)) currencies = [currency!, ...currencies];
    });
  }

  static const _labelStyle = TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold);

  Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text(t, style: _labelStyle));

  /// A label with its small button at the other end (تصنيف جديد، شركة جديدة...).
  Widget head(String t, String? link, VoidCallback? onLink, {bool on = false}) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(t, style: _labelStyle)),
          if (link != null) GradBtn(link, height: 30, outlined: on || link == 'تعيين كصنف خدمي' || link == 'له تاريخ انتهاء', on: on, onTap: onLink),
        ]),
      );

  Widget dd(String lbl, String? v, List<String> items, void Function(String?) on, {String hint = 'اختر', String? link, VoidCallback? onLink}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head(lbl, link, onLink),
        PillDrop(value: items.contains(v) ? v : null, items: items, hint: hint, onChanged: on),
      ]);

  /// Offers only the units the other two slots do not use; the 2nd and 3rd can be emptied again.
  Widget unitPicker(String key) {
    const none = 'فارغ';
    final used = {for (final k in const ['unit', 'unit2', 'unit3']) if (k != key) c[k]!.text};
    return PillDrop(value: c[key]!.text, items: [if (key != 'unit') none, ...units.where((u) => !used.contains(u))], onChanged: (v) {
      setState(() {
        c[key]!.text = v == none ? '' : v;
        if (c[key]!.text.isEmpty) c['${key == 'unit' ? 'unit1' : key}Qty']?.clear();
      });
      if (c[key]!.text.isEmpty) return;
      if (key == 'unit') toast(context, 'ادخل كمية الصنف المتوفرة في المخزن بال${c[key]!.text} إن وجدت');
      if (legacy) return;
      if (key == 'unit2') toast(context, 'ادخل عدد ال${c[key]!.text} في كل $unitName');
      if (key == 'unit3' && c['unit2']!.text.isNotEmpty) toast(context, 'ادخل عدد ال${c[key]!.text} في كل ${c['unit2']!.text}');
    });
  }

  /// The count under a unit slot; it cannot be typed before the unit is chosen.
  Widget unitCount(String key) {
    final empty = c[key]!.text.isEmpty;
    final field = WField(c: c['${key == 'unit' ? 'unit1' : key}Qty']!, number: true, center: true, readOnly: empty, hint: empty ? 'اختر وحدة' : '0');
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

  /// Units of a saved product are shown but cannot be changed here.
  Widget locked(Widget w) => isNew
      ? w
      : GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => blockToast(context, 'لا يمكن تعديل وحدة الصنف أو كميتها من شاشة التعديل'),
          child: AbsorbPointer(child: w),
        );

  Widget lbl(String t, TextEditingController ctl, {bool number = false, bool ro = false, String? hint, Widget? suffix, VoidCallback? onTap}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [label(t), WField(c: ctl, number: number, readOnly: ro, hint: hint, center: true, suffix: suffix, onTap: onTap)]);

  /// "ر ي" for ريال يمني.
  String get symbol => (currency ?? Prefs.currency).split(' ').where((w) => w.isNotEmpty).map((w) => w[0]).join(' ');

  /// The currency mark inside a price field.
  Widget get mark => Padding(padding: const EdgeInsets.all(10), child: Text(symbol, style: const TextStyle(color: C.teal, fontWeight: FontWeight.bold)));

  Future<void> pickDate() async {
    final init = parseDay(c['expairy']!.text) ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2000), lastDate: DateTime(2100), helpText: 'اختيار التاريخ', cancelText: 'الإلغاء', confirmText: 'حسنًا');
    if (d != null) setState(() => c['expairy']!.text = d.toIso8601String().substring(0, 10));
  }

  Future<void> quickAdd(String table, String title, String hint, void Function(String) set) async {
    final n = TextEditingController();
    if (!await navyDialog(context, title, content: WField(c: n, hint: hint, center: true))) return;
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

  Future<void> openList(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    loadLists();
  }

  void toggleTax(bool sale) {
    setState(() => sale ? taxed = !taxed : buyTaxed = !buyTaxed);
    if (!(sale ? taxed : buyTaxed)) return;
    toast(context, Prefs.taxEnabled ? 'تم تفعيل ضريبة ${sale ? 'البيع' : 'الشراء'} للصنف' : 'فعّل الضريبة من إعدادات الضريبة حتى تُحسب في الفواتير');
  }

  Future<void> pickImage() async {
    final src = await showDialog<ImageSource>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('اختيار صورة للصنف', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          GradBtn('استخدام الكاميرا', icon: Icons.photo_camera, width: 260, onTap: () => Navigator.pop(c, ImageSource.camera)),
          const SizedBox(height: 10),
          GradBtn('اختيار صورة من الجهاز', icon: Icons.photo, width: 260, onTap: () => Navigator.pop(c, ImageSource.gallery)),
          if (image != null) ...[const SizedBox(height: 10), GradBtn('إزالة الصورة', red: true, width: 260, onTap: () {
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
    final t = TextEditingController();
    final list = serials.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final qty = num0(c['quantity']!.text).toInt();
    await showDialog<void>(
      context: context,
      builder: (x) => StatefulBuilder(builder: (x, set) {
        void add() {
          final v = t.text.trim();
          if (v.isEmpty) return;
          if (list.contains(v)) return fail(context, 'الرقم التسلسلي مضاف مسبقًا');
          set(() => list.add(v));
          t.clear();
        }

        return Dialog(
          backgroundColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: WField(c: t, center: true, hint: 'ادخل الرقم التسلسلي', onSubmitted: (_) => add())),
                const SizedBox(width: 8),
                IconButton.filledTonal(onPressed: add, icon: const Icon(Icons.add_circle, color: C.teal)),
              ]),
              const SizedBox(height: 10),
              if (list.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
                  child: const Column(children: [
                    Icon(Icons.info_outline, color: Colors.white54),
                    SizedBox(height: 8),
                    Text('لم يتم إضافة أي رقم تسلسلي بعد', style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ]),
                )
              else ...[
                Align(alignment: AlignmentDirectional.centerStart, child: Text('المضاف (${list.length}${qty > 0 ? '/$qty' : ''}):', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                const SizedBox(height: 6),
                Flexible(
                  child: ListView(shrinkWrap: true, children: [
                    for (var i = 0; i < list.length; i++)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          dense: true,
                          leading: CircleAvatar(radius: 11, backgroundColor: C.blue2, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11))),
                          title: Text(list[i], style: const TextStyle(color: Colors.white)),
                          trailing: IconButton(icon: const Icon(Icons.remove_circle_outline, color: C.red), onPressed: () => set(() => list.removeAt(i))),
                        ),
                      ),
                  ]),
                ),
              ],
            ]),
          ),
        );
      }),
    );
    if (mounted) setState(() => serials = list.join('\n'));
  }

  /// [another]: the quick add button keeps an empty form open for the next item.
  Future<void> save({bool another = false}) async {
    final name = c['name']!.text.trim();
    if (name.isEmpty) {
      setState(() => nameMissing = true);
      shakeRequired();
      return fail(context, 'ادخل اسم الصنف');
    }
    final d = await Db.get();
    final barcode = sBarcode ? c['barcode']!.text.trim() : '';
    if (barcode.isNotEmpty) {
      final dup = await d.query('products', where: 'barcode = ? AND _id != ?', whereArgs: [barcode, widget.product?['_id'] ?? -1]);
      if (dup.isNotEmpty) return fail(context, 'الباركود مسجل مسبقًا!');
    }
    final dupName = await d.query('products', where: 'name = ? AND _id != ?', whereArgs: [name, widget.product?['_id'] ?? -1]);
    if (dupName.isNotEmpty) {
      if (!mounted) return;
      if (!await navyDialog(context, 'اسم الصنف موجود مسبقًا هل تريد المتابعة؟', ok: 'إضافة')) return;
    }
    if (useUnits && !legacy) {
      if (c['unit']!.text.isEmpty && (c['unit2']!.text.isNotEmpty || c['unit3']!.text.isNotEmpty)) return toast(context, 'قم باختيار وحدة الصنف أولاً');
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
      'unit': c['unit']!.text.trim().isEmpty && units.isNotEmpty ? units.first : c['unit']!.text.trim(),
      'unit2': useUnits ? c['unit2']!.text.trim() : '',
      'unit3': useUnits ? c['unit3']!.text.trim() : '',
      'unit1Qty': useUnits && c['unit1Qty']!.text.trim().isNotEmpty ? num0(c['unit1Qty']!.text) : null,
      'unit2Qty': num0(c['unit2Qty']!.text),
      'unit3Qty': num0(c['unit3Qty']!.text),
      'expairy': sExpiry && hasExpiry ? c['expairy']!.text.trim() : '',
      'isTaxed': taxed ? 1 : 0,
      'taxValue': taxed || buyTaxed ? num0(c['taxValue']!.text) : 0,
      'useSerial': serial ? 1 : 0,
      'image': image,
      'unitDesc': legacy && useUnits ? 0 : 1,
      'defUnit': useUnits ? defUnit : 1,
      'isServProd': service ? 1 : 0,
      'minQty': c['minQty']!.text.trim().isEmpty ? null : num0(c['minQty']!.text),
      'consumerPct': consumer ? num0(c['consumerPct']!.text) : null,
      'buyTaxed': buyTaxed ? 1 : 0,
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
    if (!mounted) return;
    toast(context, isNew ? 'تم إضافة الصنف' : 'تم حفظ الصنف');
    if (isNew && (widget.keepOpen || another)) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ProductForm(keepOpen: true)));
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> remove() async {
    if (!await allowed(context, 'حذف الأصناف') || !mounted) return;
    if (!await guard(context, 'lockItemDelete') || !mounted) return;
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
    final first = c['unit']!.text;
    final named = useUnits && first.isNotEmpty;
    final u = named ? ' لل$first' : '';
    const gap = SizedBox(height: 8);
    return AppPage(
      title: isNew ? 'إضافة صنف جديد' : 'تعديل صنف حالي',
      actions: [IconButton(tooltip: 'حفظ', icon: const Icon(Icons.save), onPressed: () => save())],
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Center(child: Text('صورة الصنف', style: _labelStyle)),
            Center(
              child: InkWell(
                onTap: pickImage,
                child: image != null && File(image!).existsSync()
                    ? ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(image!), width: 100, height: 100, fit: BoxFit.cover))
                    : const Icon(Icons.collections, size: 72, color: C.teal),
              ),
            ),
            gap,
            Row(children: [
              Expanded(child: GradBtn('تفعيل ضريبة البيع', outlined: true, on: taxed, onTap: () => toggleTax(true))),
              const SizedBox(width: 10),
              Expanded(child: GradBtn('تفعيل ضريبة الشراء', outlined: true, on: buyTaxed, onTap: () => toggleTax(false))),
            ]),
            if (taxed || buyTaxed) lbl('نسبة الضريبة', c['taxValue']!, number: true),
            if (Prefs.b('consumerPriceOn')) ...[
              gap,
              GradBtn('تفعيل سعر المستهلك للصنف', outlined: true, on: consumer, onTap: () => setState(() => consumer = !consumer)),
              if (consumer) lbl('نسبة سعر المستهلك (%)', c['consumerPct']!, number: true, hint: 'نسبة سعر المستهلك 0%'),
            ],
            if (sBarcode) ...[
              const SizedBox(height: 10),
              Row(children: [
                const Text('الباركود', style: _labelStyle),
                const SizedBox(width: 8),
                Expanded(child: WField(c: c['barcode']!, hint: 'باركود الصنف', center: true, onChanged: (_) => setState(() {}), suffix: c['barcode']!.text.isEmpty
                    ? (sGen ? IconButton(tooltip: 'توليد باركود', icon: const Icon(Icons.autorenew, color: C.green, size: 20), onPressed: genBarcode) : null)
                    : const Icon(Icons.check, color: C.green, size: 18))),
                if (sGen) IconButton(tooltip: 'طباعة ملصق الباركود', icon: const Icon(Icons.print, color: Colors.white), onPressed: printLabels),
                ScanButton(size: 30, onCode: (v) => setState(() => c['barcode']!.text = v)),
              ]),
            ],
            label('اسم الصنف بالكامل'),
            Row(children: [
              Expanded(child: WField(c: c['name']!, center: true, hint: 'ادخل اسم الصنف', error: nameMissing, suffix: c['name']!.text.isEmpty ? null : const Icon(Icons.check, color: C.green, size: 18), onChanged: (_) => setState(() => nameMissing = false))),
              IconButton(tooltip: 'إضافة سريعة للصنف', icon: const Icon(Icons.add_box, color: C.teal, size: 28), onPressed: () => save(another: true)),
            ]),
            head('ملاحظات إضافية', 'تعيين كصنف خدمي', () {
              setState(() => service = !service);
              if (service) toast(context, 'الصنف الخدمي لا يُحتسب له مخزون، ويُستخدم لخدمات مثل الصيانة والتركيب، أو لخصم على الفاتورة بإدخال المبلغ بالسالب');
            }, on: service),
            WField(c: c['notes']!, center: true, hint: 'ادخل ملاحظات الصنف ان وجدت'),
            if (sBatch) lbl('رقم التشغيلة الخاص بالصنف', c['batchNum']!, hint: 'ادخل رقم تشغيلة الصنف'),
            label('اختر عملة الصنف'),
            PillDrop(value: currency, items: currencies, hint: 'اختر العملة', onChanged: (v) => setState(() => currency = v)),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: dd('التصنيف', category ?? 'بدون تصنيف', ['بدون تصنيف', ...cats], (v) => setState(() => category = v == 'بدون تصنيف' ? null : v), hint: 'بدون تصنيف', link: 'تصنيف جديد', onLink: () => openList(const NameListScreen(table: 'product_category', title: 'إضافة تصنيف جديد', label: 'اسم التصنيف', saveLabel: 'حفظ التصنيف', column: 'category')))),
              const SizedBox(width: 8),
              Expanded(child: lbl('سعر الشراء$u', c['buyprice']!, number: true, hint: currency, suffix: mark)),
            ]),
            lbl('سعر البيع - تجزئة$u', c['price']!, number: true, hint: 'ادخل سعر البيع الأول', suffix: mark),
            lbl('سعر البيع - جملة$u', c['price_1']!, number: true, hint: 'ادخل سعر البيع الثاني', suffix: mark),
            lbl('سعر البيع - حد أدنى للسعر$u', c['price_2']!, number: true, hint: 'ادخل سعر البيع الثالث', suffix: mark),
            if (sUnits) ...[
              for (final w in <Widget>[
              const SizedBox(height: 10),
              // one row: the switch, and beside it "add a unit" until a first unit is chosen
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                GradBtn('تفعيل وحدة الصنف', outlined: true, on: useUnits, height: 38, onTap: () {
                  setState(() => useUnits = !useUnits);
                  if (useUnits && !legacy) toast(context, 'ادخل وحدات الصنف ${c['name']!.text.trim()} من الأكبر للأصغر، مثلاً: طن، كيلو، جرام');
                }),
                if (useUnits) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: named
                        ? GradBtn('الوحدة الافتراضية: $defaultName', height: 38, onTap: nextDefaultUnit)
                        : GradBtn('إضافة وحدة صنف', height: 38, onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const NameListScreen(table: 'product_units', title: 'إضافة وحدة صنف جديدة', label: 'اسم وحدة الصنف', saveLabel: 'حفظ الوحدة')));
                            loadLists();
                          }),
                  ),
                ],
              ]),
              if (useUnits) ...[
                gap,
                Row(children: [
                  Expanded(child: unitPicker('unit')),
                  const SizedBox(width: 6),
                  Expanded(child: unitPicker('unit2')),
                  const SizedBox(width: 6),
                  Expanded(child: unitPicker('unit3')),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: unitCount('unit')),
                  const SizedBox(width: 6),
                  Expanded(child: unitCount('unit2')),
                  const SizedBox(width: 6),
                  Expanded(child: unitCount('unit3')),
                ]),
              ],
            ]) locked(w),
            ],
            lbl('الكمية المتوفرة في المخزن${named ? ' (بال$first)' : ''}', c['quantity']!, number: true, hint: 'ادخل الكمية كرصيد افتتاحي ان وجدت',
                ro: !isNew, onTap: isNew ? null : () => blockToast(context, 'لتعديل الكمية استخدم فاتورة مشتريات، أو «توريد مخزني» من شاشة المخزن ← العمليات المخزنية')),
            // not on the original's new-item form; kept for editing the per-product alert limit
            if (!service && !isNew) lbl('الحد الأدنى للكمية (اختياري)', c['minQty']!, number: true),
            if (sCompany) dd('اسم الشركة', company, companies, (v) => setState(() => company = v), hint: 'اختر اسم الشركة', link: 'شركة جديدة', onLink: () => quickAdd('product_company', 'شركة جديدة', 'اسم الشركة', (v) => company = v)),
            if (sExpiry) ...[
              head('تاريخ الانتهاء (سنة - شهر - يوم)', 'له تاريخ انتهاء', () => setState(() => expiryChoice = !hasExpiry), on: hasExpiry),
              // a product that does not expire has no date field
              if (hasExpiry) InkWell(
                onTap: pickDate,
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: C.field, borderRadius: BorderRadius.circular(22)),
                  child: Row(children: [
                    const SizedBox(width: 18),
                    Expanded(child: Text(dayOf(c['expairy']!.text.isEmpty ? DateTime.now().toIso8601String() : c['expairy']!.text), textAlign: TextAlign.center, style: TextStyle(color: c['expairy']!.text.isEmpty ? Colors.black38 : Colors.black87, fontSize: 14))),
                    const Icon(Icons.calendar_today, size: 18, color: Colors.black54),
                  ]),
                ),
              ),
            ],
            if (Prefs.b('multiStore'))
              dd('اسم المخزن', storage, stores, (v) => setState(() => storage = v), hint: 'بدون مخزن', link: 'إضافة مخزن', onLink: () => openList(const NameListScreen(table: 'product_storage', title: 'إضافة مخزن جديد', label: 'اسم المخزن', saveLabel: 'حفظ المخزن', protectFirst: true))),
            const SizedBox(height: 12),
            if (sSerial) ...[
              GradBtn('ادخال رقم تسلسلي للصنف ${c['name']!.text}', outlined: true, on: serial, onTap: () => setState(() => serial = !serial)),
              gap,
              if (serial) ...[GradBtn('إضافة وتعديل الرقم التسلسلي', onTap: editSerials), gap],
            ],
            GradBtn('حفظ البيانات', green: true, height: 46, onTap: () => save()),
            if (!isNew) ...[gap, GradBtn('حذف الصنف', red: true, onTap: remove)],
          ]),
        ),
      ]),
    );
  }
}
