import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// Imports products from an .xlsx / .csv file; the checked columns define the column order.
class ImportProductsScreen extends StatefulWidget {
  const ImportProductsScreen({super.key});
  @override
  State<ImportProductsScreen> createState() => _ImportProductsScreenState();
}

class _ImportProductsScreenState extends State<ImportProductsScreen> {
  static const cols = [
    ('barcode', 'الباركود'), ('name', 'اسم الصنف'), ('buyprice', 'سعر الشراء'), ('price', 'سعر البيع'), ('quantity', 'الكمية'),
    ('category', 'التصنيف'), ('unit', 'الوحدة الأولى'), ('unit2', 'الوحدة الثانية'), ('unit2Qty', 'معامل الوحدة الثانية'),
    ('unit3', 'الوحدة الثالثة'), ('unit3Qty', 'معامل الوحدة الثالثة'), ('defUnit', 'رقم الوحدة الافتراضية'),
    ('currency', 'عملة الصنف'), ('storageN', 'المخزن'), ('expairy', 'تاريخ انتهاء الصنف'),
  ];
  final sel = <String>{'name', 'buyprice', 'price'};
  bool busy = false;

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
    final f = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'csv'], withData: true);
    final bytes = f?.files.single.bytes;
    if (bytes == null) return;
    setState(() => busy = true);
    try {
      final isCsv = (f!.files.single.name).toLowerCase().endsWith('.csv');
      final rows = isCsv ? readCsv(utf8.decode(bytes, allowMalformed: true)) : readXlsx(bytes);
      final order = [for (final c in cols) if (sel.contains(c.$1)) c.$1];
      final d = await Db.get();
      var added = 0, skipped = 0;
      final stores = [for (final r in await d.query('product_storage')) '${r['name']}'];
      final defStore = stores.isEmpty ? 'المخزن الرئيسي' : stores.first;
      await d.transaction((t) async {
        for (var i = 1; i < rows.length; i++) {
          final r = rows[i];
          final m = <String, String>{for (var k = 0; k < order.length; k++) order[k]: k < r.length ? r[k] : ''};
          final name = m['name'] ?? '';
          if (name.isEmpty || (await t.query('products', where: 'name = ?', whereArgs: [name])).isNotEmpty) {
            skipped++;
            continue;
          }
          final bc = m['barcode'] ?? '';
          if (bc.isNotEmpty && (await t.query('products', where: 'barcode = ?', whereArgs: [bc])).isNotEmpty) {
            skipped++;
            continue;
          }
          final store = (m['storageN'] ?? '').isEmpty ? defStore : m['storageN']!;
          for (final x in [('product_storage', store), ('product_category', m['category'] ?? ''), ('product_units', m['unit'] ?? ''), ('product_units', m['unit2'] ?? ''), ('product_units', m['unit3'] ?? '')]) {
            if (x.$2.isNotEmpty && (await t.query(x.$1, where: 'name = ?', whereArgs: [x.$2])).isEmpty) await t.insert(x.$1, {'name': x.$2, 'time': nowIso()});
          }
          final q = num0(m['quantity'] ?? '');
          final price = num0(m['price'] ?? '');
          final id = await t.insert('products', {
            'name': name, 'barcode': bc.isEmpty ? null : bc, 'buyprice': num0(m['buyprice'] ?? ''), 'price': price, 'price_1': price, 'price_2': price, 'price_3': price,
            'quantity': q, 'category': (m['category'] ?? '').isEmpty ? null : m['category'], 'unit': (m['unit'] ?? '').isEmpty ? 'حبة' : m['unit'],
            'unit2': m['unit2'] ?? '', 'unit3': m['unit3'] ?? '', 'unit2Qty': num0(m['unit2Qty'] ?? ''), 'unit3Qty': num0(m['unit3Qty'] ?? ''),
            'currency': (m['currency'] ?? '').isEmpty ? null : m['currency'], 'storageN': store, 'expairy': m['expairy'] ?? '', 'time': nowIso(),
          });
          await t.insert('product_stock', {'prodId': id, 'storage': store, 'qty': q});
          added++;
        }
      });
      if (mounted) info(context, 'تم استيراد $added صنف${skipped > 0 ? ' وتخطي $skipped (مكرر أو بدون اسم)' : ''}.');
    } catch (e) {
      if (mounted) info(context, 'تعذر قراءة الملف. تأكد أنه بصيغة XLSX وأن الأعمدة بنفس الترتيب.');
    }
    if (mounted) setState(() => busy = false);
  }

  void example() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('مثال لملف الاكسل', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const THead(['سعر البيع', 'سعر الشراء', 'اسم الصنف']),
            for (var i = 0; i < 3; i++) TRow(const [Text('250'), Text('150'), Text('بناول')], index: i),
          ]),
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
                  controlAffinity: ListTileControlAffinity.trailing,
                  title: Text(c.$2, style: const TextStyle(color: Colors.black87, fontSize: 12)),
                  value: sel.contains(c.$1),
                  onChanged: (v) => setState(() => v! ? sel.add(c.$1) : sel.remove(c.$1)),
                ),
            ]),
          ),
          Padding(padding: const EdgeInsets.only(top: 8), child: GradBtn('مثال لملف الاكسل', width: double.infinity, onTap: example)),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(children: [
              const Text('ترتيب أعمدة الملف المطلوب:', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              THead([for (final c in cols.reversed) if (sel.contains(c.$1)) c.$2]),
              TRow([for (final c in cols.reversed) if (sel.contains(c.$1)) const Text('...')]),
            ]),
          ),
        ]),
      );
}
