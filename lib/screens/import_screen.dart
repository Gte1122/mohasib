import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../db.dart';
import '../import_logic.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'duplicates_screen.dart';

/// Imports products from an .xlsx / .csv file; the checked columns define the column order.
class ImportProductsScreen extends StatefulWidget {
  const ImportProductsScreen({super.key});
  @override
  State<ImportProductsScreen> createState() => _ImportProductsScreenState();
}

class _ImportProductsScreenState extends State<ImportProductsScreen> {
  static const cols = [
    ('barcode', 'الباركود'), ('name', 'اسم الصنف'), ('buyprice', 'سعر الشراء'), ('price', 'سعر البيع'), ('quantity', 'الكمية'),
    ('category', 'التصنيف'), ('unit', 'الوحدة الأولى'), ('unit2', 'الوحدة الثانية'), ('unit2Qty', 'عدد الثانية في الأولى'),
    ('unit3', 'الوحدة الثالثة'), ('unit3Qty', 'عدد الثالثة في الثانية'), ('defUnit', 'رقم الوحدة الافتراضية'),
    ('currency', 'عملة الصنف'), ('storageN', 'المخزن'), ('expairy', 'تاريخ انتهاء الصنف'),
  ];
  final sel = <String>{'name', 'buyprice', 'price'};
  bool busy = false;
  final previewScroll = ScrollController(), exampleScroll = ScrollController();

  static String _unesc(String s) => s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&amp;', '&');

  /// Minimal xlsx reader (first sheet, shared strings, inline strings, numbers).
  static List<List<String>> readXlsx(Uint8List bytes) {
    final z = ZipDecoder().decodeBytes(bytes);
    String text(String name) {
      for (final f in z.files) {
        if (f.name == name) return utf8.decode(f.content as List<int>, allowMalformed: true);
      }
      return '';
    }
    final shared = <String>[
      for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(text('xl/sharedStrings.xml')))
        _unesc([for (final t in RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).allMatches(m.group(1)!)) t.group(1)!].join())
    ];
    var sheet = text('xl/worksheets/sheet1.xml');
    if (sheet.isEmpty) {
      final f = z.files.where((f) => f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml')).toList();
      if (f.isNotEmpty) sheet = utf8.decode(f.first.content as List<int>, allowMalformed: true);
    }
    final rows = <List<String>>[];
    for (final r in RegExp(r'<row[^>]*>(.*?)</row>', dotAll: true).allMatches(sheet)) {
      final row = <String>[];
      for (final c in RegExp(r'<c ([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(r.group(1)!)) {
        final attrs = c.group(1)!;
        final ref = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1) ?? 'A';
        var idx = 0;
        for (final ch in ref.codeUnits) {
          idx = idx * 26 + (ch - 64);
        }
        idx -= 1;
        final body = c.group(2) ?? '';
        final type = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1);
        String v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1) ?? '';
        if (type == 's') {
          v = shared[int.tryParse(v) ?? 0];
        } else if (type == 'inlineStr') {
          v = _unesc([for (final t in RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).allMatches(body)) t.group(1)!].join());
        } else {
          v = _unesc(v);
        }
        while (row.length <= idx) {
          row.add('');
        }
        row[idx] = v.trim();
      }
      rows.add(row);
    }
    return rows;
  }

  static List<List<String>> readCsv(String s) => [for (final l in const LineSplitter().convert(s)) l.split(',').map((e) => e.trim().replaceAll('"', '')).toList()];

  Future<void> run() async {
    if (sel.isEmpty) return toast(context, 'حدد الأعمدة المراد استيرادها');
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['xlsx', 'csv']);
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() => busy = true);
    try {
      final isCsv = f.name.toLowerCase().endsWith('.csv');
      final rows = isCsv ? readCsv(utf8.decode(bytes, allowMalformed: true)) : readXlsx(bytes);
      final order = [for (final c in cols) if (sel.contains(c.$1)) c.$1];
      // Excel stores dates as a day count since 1899-12-30
      String date(String v) {
        final n = double.tryParse(v);
        return n == null ? v : DateTime(1899, 12, 30 + n.floor()).toIso8601String().substring(0, 10);
      }
      // the first row is a header only if a numeric column in it holds text
      final numAt = order.indexWhere((k) => const ['buyprice', 'price', 'quantity'].contains(k));
      final first = numAt >= 0 && rows.isNotEmpty && numAt < rows[0].length && double.tryParse(rows[0][numAt].replaceAll(',', '')) != null ? 0 : 1;
      final d = await Db.get();
      final items = [
        for (var i = first; i < rows.length; i++)
          ImportItem({for (var k = 0; k < order.length; k++) order[k]: k < rows[i].length ? rows[i][k] : ''})
      ].where((i) => i.name.isNotEmpty).toList();
      final saved = await d.query('products', columns: ['_id', 'name', 'barcode']);
      markDuplicates(items, saved);
      if (items.any((i) => i.found.isNotEmpty)) {
        if (!mounted) return;
        final go = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => DuplicatesScreen(items: items, saved: saved)));
        if (go != true) {
          if (mounted) setState(() => busy = false);
          return;
        }
      }
      var added = 0, updated = 0, skipped = 0;
      final stores = [for (final r in await d.query('product_storage')) '${r['name']}'];
      final defStore = stores.isEmpty ? 'المخزن الرئيسي' : stores.first;
      await d.transaction((t) async {
        Future<void> addName(String table, String name) async {
          if (name.isNotEmpty && (await t.query(table, where: 'name = ?', whereArgs: [name])).isEmpty) await t.insert(table, {'name': name, 'time': nowIso()});
        }

        for (final item in items) {
          if (item.action == 'skip') {
            skipped++;
            continue;
          }
          final m = item.data;
          for (final x in [('product_category', m['category']), ('product_units', m['unit']), ('product_units', m['unit2']), ('product_units', m['unit3'])]) {
            await addName(x.$1, x.$2 ?? '');
          }
          final q = num0(m['quantity'] ?? '');
          if (item.action == 'replace' || item.action == 'merge') {
            final id = item.found.first['_id'] as int;
            final old = (await t.query('products', where: '_id = ?', whereArgs: [id])).first;
            final oldQty = (old['quantity'] as num?)?.toDouble() ?? 0;
            // only filled cells of chosen columns overwrite; the product keeps its store
            final data = <String, Object?>{
              for (final k in const ['barcode', 'category', 'unit', 'unit2', 'unit3', 'currency'])
                if ((m[k] ?? '').isNotEmpty) k: m[k],
              for (final k in const ['buyprice', 'price', 'unit2Qty', 'unit3Qty'])
                if ((m[k] ?? '').isNotEmpty) k: num0(m[k]!),
              if ((m['expairy'] ?? '').isNotEmpty) 'expairy': date(m['expairy']!),
            };
            // a product still on the old unit order keeps its units
            if (old['unitDesc'] != 1 && '${old['unit2'] ?? ''}'.isNotEmpty) {
              data.removeWhere((k, _) => k.startsWith('unit'));
            } else if (data.containsKey('unit2')) {
              data['unitDesc'] = 1;
            }
            if ((m['defUnit'] ?? '').isNotEmpty) data['defUnit'] = num0(m['defUnit']!).toInt().clamp(1, 3);
            var delta = 0.0;
            if ((m['quantity'] ?? '').isNotEmpty) {
              final total = item.action == 'merge' ? oldQty + q : q.toDouble();
              delta = total - oldQty;
              data['quantity'] = total;
            }
            if (data.isNotEmpty) await t.update('products', data, where: '_id = ?', whereArgs: [id]);
            if (delta != 0) {
              final store = (old['storageN'] as String?) ?? defStore;
              final n = await t.rawUpdate('UPDATE product_stock SET qty = qty + ? WHERE prodId = ? AND storage = ?', [delta, id, store]);
              if (n == 0) await t.insert('product_stock', {'prodId': id, 'storage': store, 'qty': delta});
              final buy = (data['buyprice'] ?? old['buyprice']) as num;
              await t.insert('product_traffic', {
                'isArchived': 0, 'isIn': delta > 0 ? 1 : 0, 'prodId': id, 'accountName': '', 'time': nowIso(), 'process': 'استيراد اكسل',
                'price': buy, 'quantity': delta.abs(), 'prodUnit': old['unit'], 'total': delta.abs() * buy, 'storageName': store,
              });
            }
            updated++;
            continue;
          }
          final store = (m['storageN'] ?? '').isEmpty ? defStore : m['storageN']!;
          await addName('product_storage', store);
          final price = num0(m['price'] ?? '');
          final id = await t.insert('products', {
            'name': item.name, 'barcode': item.barcode.isEmpty ? null : item.barcode, 'buyprice': num0(m['buyprice'] ?? ''), 'price': price, 'price_1': price, 'price_2': price, 'price_3': price,
            'quantity': q, 'category': (m['category'] ?? '').isEmpty ? null : m['category'], 'unit': (m['unit'] ?? '').isEmpty ? 'حبة' : m['unit'],
            'unit2': m['unit2'] == (m['unit'] ?? '') ? '' : m['unit2'] ?? '',
            'unit3': m['unit3'] == (m['unit'] ?? '') || m['unit3'] == (m['unit2'] ?? '') ? '' : m['unit3'] ?? '', 'unit2Qty': num0(m['unit2Qty'] ?? ''), 'unit3Qty': num0(m['unit3Qty'] ?? ''),
            'unitDesc': 1, 'defUnit': num0(m['defUnit'] ?? '1').toInt().clamp(1, 3),
            'currency': (m['currency'] ?? '').isEmpty ? null : m['currency'], 'storageN': store, 'expairy': date(m['expairy'] ?? ''), 'time': nowIso(),
          });
          await t.insert('product_stock', {'prodId': id, 'storage': store, 'qty': q});
          added++;
        }
      });
      if (mounted) info(context, 'تمت إضافة $added صنف، وتحديث $updated، وتخطي $skipped.');
    } catch (e) {
      if (mounted) info(context, 'تعذر قراءة الملف. تأكد أنه بصيغة XLSX وأن الأعمدة بنفس الترتيب.\n$e');
    }
    if (mounted) setState(() => busy = false);
  }

  /// The chosen columns side by side with sample rows; the first one is rightmost, like column A in an Arabic sheet.
  Widget preview([ScrollController? scroll]) {
    const samples = {
      'barcode': '10001', 'name': 'بنادول', 'buyprice': '150', 'price': '250', 'quantity': '20', 'category': 'أدوية',
      'unit': 'كرتون', 'unit2': 'شريط', 'unit2Qty': '10', 'unit3': 'حبة', 'unit3Qty': '10', 'defUnit': '1',
      'currency': 'ريال يمني', 'storageN': 'الرئيسي', 'expairy': '2027-01-31',
    };
    final shown = [for (final c in cols) if (sel.contains(c.$1)) c];
    if (shown.isEmpty) return const SizedBox();
    Widget cell(String t, {bool head = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(t, textAlign: TextAlign.center, softWrap: false, style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: head ? FontWeight.bold : FontWeight.normal)));
    return Container(
      color: const Color(0xFFE0E0E0),
      child: Scrollbar(
        controller: scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 12),
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.all(color: Colors.black26),
          children: [
            TableRow(children: [for (final c in shown) cell(c.$2, head: true)]),
            for (var i = 0; i < 3; i++) TableRow(children: [for (final c in shown) cell(samples[c.$1]!)]),
          ],
        ),
      ),
      ),
    );
  }

  void example() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('مثال لملف الاكسل', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
          content: SizedBox(width: double.maxFinite, child: preview(exampleScroll)),
        ),
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'استيراد الأصناف من ملف اكسل',
        actions: [IconButton(tooltip: 'اختيار الملف والاستيراد', icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add), onPressed: busy ? null : run)],
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: const Text(
              '- للتمكن من استيراد الأصناف بشكل صحيح يجب أن يكون ملف الاكسل بصيغة XLSX\n'
              '- يمكن اختيار الأعمدة المراد استيرادها بالضغط على اسم العمود الظاهر على الشاشة مثل وحدات الأصناف والباركود وغيرها (يرجى اختيار الأعمدة المطابقة لملف الاكسل الخاص بك)\n'
              '- بعد تحديد الأعمدة يظهر النموذج الخاص بالملف أسفل الشاشة والذي يجب اتباعه بنفس الترتيب لاستيراد الأصناف بشكل صحيح',
              style: TextStyle(color: Colors.black87, fontSize: 12, height: 1.5),
            ),
          ),
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: const Center(child: Text('قم بتحديد الأعمدة المراد استيرادها', style: TextStyle(color: Colors.black87, fontSize: 12))),
          ),
          Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: Column(children: [
              for (final c in cols)
                CheckboxListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(c.$2, style: const TextStyle(color: Colors.black87, fontSize: 12)),
                  value: sel.contains(c.$1),
                  onChanged: (v) => setState(() => v! ? sel.add(c.$1) : sel.remove(c.$1)),
                ),
            ]),
          ),
          Padding(padding: const EdgeInsets.only(top: 8), child: GradBtn('مثال لملف الاكسل', width: double.infinity, onTap: example)),
          Padding(padding: const EdgeInsets.only(top: 8), child: preview(previewScroll)),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: GradBtn('اختيار ملف الاكسل واستيراد الأصناف', icon: Icons.upload_file, width: double.infinity, height: 44, onTap: busy ? null : run),
          ),
        ]),
      );
}
