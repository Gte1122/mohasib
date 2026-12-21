import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

class PurchaseOrdersScreen extends StatefulWidget {
  const PurchaseOrdersScreen({super.key});
  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  List<Map<String, Object?>> rows = [];

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('purchase_orders', orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> add() async {
    final n = TextEditingController(), q = TextEditingController(), c = TextEditingController(), no = TextEditingController();
    final ok = await appDialog(context, 'طلب شراء جديد',
        content: Column(mainAxisSize: MainAxisSize.min, children: [WField(c: n, hint: 'اسم الصنف'), const SizedBox(height: 6), WField(c: q, hint: 'الكمية'), const SizedBox(height: 6), WField(c: c, hint: 'اسم العميل / المورد'), const SizedBox(height: 6), WField(c: no, hint: 'ملاحظات')]),
        ok: 'حفظ');
    if (!ok || n.text.trim().isEmpty) return;
    final d = await Db.get();
    await d.insert('purchase_orders', {'productName': n.text.trim(), 'quantity': q.text, 'clientName': c.text, 'notes': no.text, 'time': nowIso()});
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'طلبات الشراء',
        fab: FloatingActionButton.small(backgroundColor: C.blue, onPressed: add, child: const Icon(Icons.add, color: Colors.white)),
        body: Column(children: [
          const THead(['الصنف', 'الكمية', 'العميل', 'التاريخ']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => Dismissible(
                key: ObjectKey(rows[i]['_id']),
                onDismissed: (_) async => (await Db.get()).delete('purchase_orders', where: '_id = ?', whereArgs: [rows[i]['_id']]),
                background: Container(color: Colors.red),
                child: TRow([Text('${rows[i]['productName']}'), Text('${rows[i]['quantity'] ?? ''}'), Text('${rows[i]['clientName'] ?? ''}'), Text(fmtDate('${rows[i]['time']}').substring(0, 10))], index: i),
              ),
            ),
          ),
        ]),
      );
}
