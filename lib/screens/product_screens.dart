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
import '../ui.dart';
import '../widgets.dart';
import 'import_screen.dart';

class AvailableProducts extends StatefulWidget {
  const AvailableProducts({super.key});
  @override
  State<AvailableProducts> createState() => _AvailableProductsState();
}

class _AvailableProductsState extends State<AvailableProducts> {
  List<Map<String, Object?>> rows = [];
  String q = '';
  String? category;
  String? store;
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
        where: '(name LIKE ? OR barcode LIKE ?)${category == null ? '' : ' AND category = ?'}${store == null ? '' : ' AND storageN = ?'}',
        whereArgs: [like, like, if (category != null) category, if (store != null) store],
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

  Future<void> reportDialog() async {
    final d = await Db.get();
    final stores = [for (final r in await d.query('product_storage', orderBy: '_id')) '${r['name']}'];
    final cats = [for (final r in await d.query('product_category', orderBy: 'name')) '${r['name']}'];
    String? st = store, ct = category;
    if (!mounted) return;
    Future<void> run(bool preview, bool image) async {
      final r = await d.query('products',
          where: '1=1${ct == null ? '' : ' AND category = ?'}${st == null ? '' : ' AND storageN = ?'}',
          whereArgs: [if (ct != null) ct, if (st != null) st],
          orderBy: 'name COLLATE NOCASE');
      final showExp = Prefs.b('showExpiry', true);
      await PdfService.report(
        'الأصناف المتوفرة في المخزن${st == null ? '' : ' - $st'}${ct == null ? '' : ' - $ct'}',
        ['الكمية', 'السعر', 'الصنف', if (showExp) 'الأيام المتبقية'],
        [for (final p in r) [money(p['quantity'] as num), money(p['price'] as num), '${p['name']}', if (showExp) '${daysLeft(p['expairy'] as String?) ?? '—'}']],
        preview: preview,
        image: image,
      );
    }
    Widget chip(String t, String? v, List<String> items, String all, void Function(String?) on) => PopupMenuButton<String?>(
          onSelected: on,
          itemBuilder: (_) => [PopupMenuItem(value: null, child: Text(all)), for (final x in items) PopupMenuItem(value: x, child: Text(x))],
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(border: Border.all(color: C.blue), borderRadius: BorderRadius.circular(8)),
            child: Text(v ?? t, style: const TextStyle(color: Colors.black87, fontSize: 13)),
          ),
        );
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('طباعة تقرير للأصناف', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            GradBtn('الأصناف المتوفرة في المخزن', width: double.infinity, onTap: () => run(true, false)),
            const SizedBox(height: 8),
            GradBtn('مشاركة تقرير الأصناف', width: double.infinity, onTap: () => run(false, false)),
            const SizedBox(height: 8),
            GradBtn('حفظ ومشاركة كصورة', width: double.infinity, onTap: () => run(false, true)),
            chip('اختر مخزن', st, stores, 'جميع المخازن', (v) => set(() => st = v)),
            chip('جميع التصنيفات', ct, cats, 'جميع التصنيفات', (v) => set(() => ct = v)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الأصناف المتوفرة في المخزن',
        actions: [
          IconButton(
              icon: const Icon(Icons.upload_file),
              tooltip: 'استيراد الأصناف من اكسل',
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportProductsScreen()));
                load();
              }),
          IconButton(icon: const Icon(Icons.picture_as_pdf_outlined), tooltip: 'طباعة تقرير للأصناف', onPressed: reportDialog),
        ],
        body: Column(children: [
          Text('الأصناف المعرّفة : ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.category), tooltip: 'فرز حسب التصنيف', onPressed: filter),
              Expanded(child: WField(
              c: searchCtl,
              hint: Prefs.b('prodBarcode', true) ? 'اسم الصنف او رقم الباركود' : 'اسم الصنف',
              fill: Colors.white,
              prefix: const Icon(Icons.search, color: Colors.black38, size: 18),
              suffix: !Prefs.b('prodBarcode', true) ? null : ScanButton(color: Colors.black87, onCode: (code) {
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
  static const keys = ['barcode', 'name', 'notes', 'batchNum', 'buyprice', 'price', 'price_1', 'price_2', 'unit', 'unit2', 'unit3', 'quantity', 'unit2Qty', 'unit3Qty', 'expairy', 'taxValue'];
  bool taxed = false, useUnits = false, serial = false;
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
    return dd('', value.isEmpty ? null : value, [if (key != 'unit') none, ...units.where((u) => !used.contains(u))], (v) => setState(() {
          c[key]!.text = v == null || v == none ? '' : v;
          if (c[key]!.text.isEmpty) c['${key}Qty']?.clear();
        }), hint: none);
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
    if (dupName.isNotEmpty) return toast(context, 'اسم الصنف مسجل مسبقًا!');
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
    };
    final q = num0(c['quantity']!.text);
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
              if (sUnits) check('إدخال وحدة الصنف', useUnits, (v) => setState(() => useUnits = v!)),
              if (useUnits) ...[
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('الوحدة الافتراضية: $unitName', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                  InkWell(
                    onTap: () => quickAdd('product_units', 'إضافة وحدة جديدة', 'اسم الوحدة', (v) {
                      // goes into the first empty slot of the three units
                      final slot = ['unit', 'unit2', 'unit3'].where((k) => c[k]!.text.isEmpty).firstOrNull;
                      if (slot != null) c[slot]!.text = v;
                    }),
                    child: const Text('إضافة وحدة جديدة', style: TextStyle(color: C.blue, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ]),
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
                  Expanded(child: WField(c: c['unit2Qty']!, number: true, center: true, hint: 'معامل وحدة 2')),
                  const SizedBox(width: 6),
                  Expanded(child: WField(c: c['unit3Qty']!, number: true, center: true, hint: 'معامل وحدة 3')),
                ]),
              ],
              lbl('الكمية المتوفرة في المخزن (بال$unitName)', c['quantity']!, number: true),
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

class MinStockScreen extends StatefulWidget {
  const MinStockScreen({super.key});
  @override
  State<MinStockScreen> createState() => _MinStockScreenState();
}

class _MinStockScreenState extends State<MinStockScreen> {
  List<Map<String, Object?>> rows = [];
  double? threshold;
  int unitNo = 1;

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('products',
        where: threshold == null ? 'isServProd IS NOT 1 AND quantity <= COALESCE(minQty,0)' : 'isServProd IS NOT 1 AND quantity / CASE ? WHEN 2 THEN COALESCE(NULLIF(unit2Qty,0),1) WHEN 3 THEN COALESCE(NULLIF(unit3Qty,0),1) ELSE 1 END <= ?',
        whereArgs: threshold == null ? null : [unitNo, threshold],
        orderBy: 'quantity');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> pickUnit() async {
    final u = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('فرز كمية الأصناف حسب :', style: TextStyle(color: Colors.black87, fontSize: 13)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in const [(1, 'وحدة الصنف الأولى'), (2, 'وحدة الصنف الثانية'), (3, 'وحدة الصنف الثالثة')])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: GradBtn('${e.$2}${e.$1 == unitNo ? '  ✓' : ''}', width: double.infinity, onTap: () => Navigator.pop(c, e.$1))),
        ]),
      ),
    );
    if (u == null || !mounted) return;
    unitNo = u;
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'أصناف تنفذ قريبًا من المخزن',
        actions: [IconButton(icon: const Icon(Icons.filter_list), onPressed: pickUnit)],
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: GradBtn(threshold == null ? 'إضغط لتحديد الكمية' : 'الكمية أقل من أو تساوي ${money(threshold)}', onTap: () async {
              final q = TextEditingController();
              if (!await appDialog(context, 'الكمية', content: WField(c: q, hint: 'أدخل الكمية', number: true))) return;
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
