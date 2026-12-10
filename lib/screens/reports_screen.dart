import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTimeRange range = DateTimeRange(start: DateTime(DateTime.now().year, DateTime.now().month, 1), end: DateTime.now());
  Map<String, double> s = {};
  List<Map<String, Object?>> low = [];
  List<Map<String, Object?>> topProducts = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await Svc.summary(range.start, range.end);
    final l = await d.query('products', where: 'isServProd IS NOT 1 AND quantity <= COALESCE(minQty,0)', orderBy: 'quantity');
    final top = await d.rawQuery('''
      SELECT t.brandname AS name, SUM(t.quantity) AS qty, SUM(t.total) AS total, SUM(t.profit) AS profit
      FROM saleinvoicestrans t WHERE t.returnedinvoice = 0 AND (t.isArchived IS NULL OR t.isArchived = 0)
        AND t.time >= ? AND t.time < ?
      GROUP BY t.brandname ORDER BY total DESC LIMIT 10''',
        [range.start.toIso8601String(), range.end.add(const Duration(days: 1)).toIso8601String()]);
    if (mounted) setState(() { s = r; low = l; topProducts = top; });
  }

  Widget grid(List<Widget> kids) => GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 2.3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 4,
        children: kids,
      );

  @override
  Widget build(BuildContext context) {
    String f(String k) => moneyC(s[k]);
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير'), actions: [
        IconButton(
          icon: const Icon(Icons.date_range),
          onPressed: () async {
            final r = await pickRange(context, range);
            if (r != null) {
              range = r;
              load();
            }
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('الفترة: ${fmtDate(range.start.toIso8601String()).substring(0, 10)} → ${fmtDate(range.end.toIso8601String()).substring(0, 10)}'),
        const SizedBox(height: 8),
        grid([
          StatCard('إجمالي المبيعات (صافي)', f('sales')),
          StatCard('إجمالي المشتريات (صافي)', f('buys')),
          StatCard('إجمالي أرباح المبيعات', f('grossProfit')),
          StatCard('إجمالي المصروفات', f('expenses')),
          StatCard('صافي الربح', f('netProfit'), color: (s['netProfit'] ?? 0) >= 0 ? Colors.green : Colors.red),
        ]),
        const Divider(),
        const Text('الإقرار الضريبي', style: TextStyle(fontWeight: FontWeight.bold)),
        grid([
          StatCard('ضريبة المبيعات', f('saleTax')),
          StatCard('ضريبة المشتريات', f('buyTax')),
          StatCard('الضريبة المستحقة', f('taxDue')),
        ]),
        const Divider(),
        const Text('الأرصدة الحالية', style: TextStyle(fontWeight: FontWeight.bold)),
        grid([
          StatCard('المتبقي عند العملاء', f('onClients')),
          StatCard('المتبقي للموردين', f('forSuppliers')),
          StatCard('رأس المال بسعر الشراء', f('capitalCost')),
          StatCard('رأس المال بسعر البيع', f('capitalSale')),
        ]),
        const Divider(),
        const Text('الأصناف الأكثر مبيعًا', style: TextStyle(fontWeight: FontWeight.bold)),
        for (final p in topProducts)
          ListTile(
            dense: true,
            title: Text('${p['name']}'),
            subtitle: Text('الكمية ${money(p['qty'] as num?)}  •  الربح ${money(p['profit'] as num?)}'),
            trailing: Text(money(p['total'] as num?)),
          ),
        const Divider(),
        const Text('أصناف تنفذ قريبًا من المخزن', style: TextStyle(fontWeight: FontWeight.bold)),
        if (low.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Text('لا توجد أصناف')),
        for (final p in low)
          ListTile(dense: true, title: Text('${p['name']}'), trailing: Text(money(p['quantity'] as num), style: const TextStyle(color: Colors.red))),
      ]),
    );
  }
}
