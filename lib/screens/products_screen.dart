import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../widgets.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  List<Map<String, Object?>> items = [];
  String q = '';
  bool lowOnly = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final like = '%$q%';
    final rows = await d.query('products',
        where: '(name LIKE ? OR barcode LIKE ? OR category LIKE ?)${lowOnly ? ' AND quantity <= COALESCE(minQty,0)' : ''}',
        whereArgs: [like, like, like],
        orderBy: 'name COLLATE NOCASE');
    if (mounted) setState(() => items = rows);
  }

  Future<void> edit([Map<String, Object?>? p]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => ProductDialog(product: p));
    if (saved == true) load();
  }

  @override
  Widget build(BuildContext context) {
    final capital = items.fold<double>(0, (a, e) => a + (((e['buyprice'] as num) * (e['quantity'] as num))).toDouble());
    return Scaffold(
      appBar: AppBar(title: const Text('الأصناف والمخزون'), actions: [
        IconButton(
          tooltip: 'أصناف تنفذ قريبًا',
          icon: Icon(lowOnly ? Icons.warning_amber : Icons.warning_amber_outlined),
          onPressed: () {
            lowOnly = !lowOnly;
            load();
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: () => edit(), child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'اسم الصنف أو الباركود', border: OutlineInputBorder(), isDense: true),
            onChanged: (v) {
              q = v;
              load();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Text('${items.length} صنف'),
            const Spacer(),
            Text('رأس المال بسعر الشراء: ${moneyC(capital)}'),
          ]),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = items[i];
              final low = (p['quantity'] as num) <= ((p['minQty'] as num?) ?? 0);
              return ListTile(
                title: Text('${p['name']}'),
                subtitle: Text('${p['category'] ?? ''}  •  شراء ${money(p['buyprice'] as num)}  •  بيع ${money(p['price'] as num)}'),
                trailing: Text(
                  '${money(p['quantity'] as num)} ${p['unit'] ?? ''}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: low ? Colors.red : null),
                ),
                onTap: () => edit(p),
                onLongPress: () async {
                  if (await confirm(context, 'حذف الصنف ${p['name']}؟')) {
                    final d = await Db.get();
                    await d.delete('products', where: '_id = ?', whereArgs: [p['_id']]);
                    load();
                  }
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}

class ProductDialog extends StatefulWidget {
  final Map<String, Object?>? product;
  const ProductDialog({super.key, this.product});
  @override
  State<ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<ProductDialog> {
  late final Map<String, TextEditingController> c;
  bool service = false;
  static const keys = ['name', 'barcode', 'category', 'unit', 'buyprice', 'price', 'price_1', 'price_2', 'quantity', 'minQty', 'expairy', 'notes'];

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    c = {for (final k in keys) k: TextEditingController(text: p == null ? '' : (p[k] ?? '').toString())};
    service = (p?['isServProd'] ?? 0) == 1;
  }

  Future<void> save() async {
    if (c['name']!.text.trim().isEmpty) return toast(context, 'أدخل اسم الصنف');
    final d = await Db.get();
    final barcode = c['barcode']!.text.trim();
    if (barcode.isNotEmpty) {
      final dup = await d.query('products', where: 'barcode = ? AND _id != ?', whereArgs: [barcode, widget.product?['_id'] ?? -1]);
      if (dup.isNotEmpty) return toast(context, 'الباركود مسجل مسبقًا!');
    }
    final price = num0(c['price']!.text);
    final data = <String, Object?>{
      'name': c['name']!.text.trim(),
      'barcode': barcode.isEmpty ? null : barcode,
      'category': c['category']!.text.trim(),
      'unit': c['unit']!.text.trim(),
      'buyprice': num0(c['buyprice']!.text),
      'price': price,
      'price_1': c['price_1']!.text.isEmpty ? price : num0(c['price_1']!.text),
      'price_2': c['price_2']!.text.isEmpty ? price : num0(c['price_2']!.text),
      'price_3': price,
      'quantity': num0(c['quantity']!.text),
      'minQty': num0(c['minQty']!.text),
      'expairy': c['expairy']!.text.trim(),
      'notes': c['notes']!.text.trim(),
      'isServProd': service ? 1 : 0,
    };
    if (widget.product == null) {
      data['time'] = nowIso();
      final id = await d.insert('products', data);
      final q = data['quantity'] as double;
      if (q > 0) {
        await d.insert('product_traffic', {
          'isArchived': 0, 'isIn': 1, 'prodId': id, 'accountName': '', 'time': nowIso(),
          'process': 'رصيد افتتاحي', 'price': data['buyprice'], 'quantity': q,
          'prodUnit': data['unit'], 'total': q * (data['buyprice'] as double),
        });
      }
    } else {
      await d.update('products', data, where: '_id = ?', whereArgs: [widget.product!['_id']]);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.product == null ? 'إضافة صنف' : 'تعديل صنف'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            field(c['name']!, 'اسم الصنف'),
            field(c['barcode']!, 'الباركود'),
            field(c['category']!, 'التصنيف'),
            field(c['unit']!, 'الوحدة (قطعة، كرتون...)'),
            field(c['buyprice']!, 'سعر الشراء', number: true),
            field(c['price']!, 'سعر البيع', number: true),
            Row(children: [
              Expanded(child: field(c['price_1']!, 'سعر 2', number: true)),
              const SizedBox(width: 8),
              Expanded(child: field(c['price_2']!, 'سعر 3', number: true)),
            ]),
            Row(children: [
              Expanded(child: field(c['quantity']!, 'الكمية', number: true, readOnly: widget.product != null)),
              const SizedBox(width: 8),
              Expanded(child: field(c['minQty']!, 'حد التنبيه', number: true)),
            ]),
            field(c['expairy']!, 'تاريخ انتهاء الصلاحية (اختياري)'),
            field(c['notes']!, 'ملاحظات', lines: 2),
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('خدمة (بدون مخزون)'),
              value: service,
              onChanged: (v) => setState(() => service = v),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: save, child: const Text('حفظ')),
        ],
      );
}
