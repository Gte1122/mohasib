import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// "تنبيهات المخزون": products close to expiry, and products at their minimum quantity.
class StockAlertsScreen extends StatefulWidget {
  final int tab;
  const StockAlertsScreen({super.key, this.tab = 0});
  @override
  State<StockAlertsScreen> createState() => _StockAlertsScreenState();
}

class _StockAlertsScreenState extends State<StockAlertsScreen> {
  List<Map<String, Object?>> products = [];
  String q = '';
  final days = TextEditingController(text: '${Prefs.i('expiryDays', 30)}');
  final limit = TextEditingController(text: '${Prefs.i('minLimit', 5)}');
  int unitNo = 1;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('products', where: 'isServProd IS NOT 1', orderBy: 'name COLLATE NOCASE');
    if (mounted) setState(() => products = r);
  }

  int? daysLeft(Map<String, Object?> p) {
    final end = DateTime.tryParse('${p['expairy'] ?? ''}');
    final now = DateTime.now();
    return end?.difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  /// The quantity counted in the chosen unit slot.
  double qtyOf(Map<String, Object?> p) {
    final name = unitNo == 1 ? null : p['unit$unitNo'];
    final unit = unitsOf(p).where((u) => u.$1 == name);
    return (p['quantity'] as num).toDouble() / (unit.isEmpty ? 1 : unit.first.$2);
  }

  double limitOf(Map<String, Object?> p) {
    final own = (p['minQty'] as num?)?.toDouble() ?? 0;
    return own > 0 ? own : num0(limit.text);
  }

  bool matches(Map<String, Object?> p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(q.toLowerCase());

  Widget counter(String label, int n, Color color) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: Column(children: [
            Text('$n', style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.bold)),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 11)),
          ]),
        ),
      );

  /// Search box with the number field of the tab next to it.
  Widget filters(TextEditingController number, String prefKey, {Widget? sort}) => Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Expanded(child: WField(hint: 'بحث', fill: Colors.white, onChanged: (v) => setState(() => q = v))),
          const SizedBox(width: 6),
          SizedBox(
              width: 70,
              child: WField(c: number, number: true, center: true, fill: Colors.white, onChanged: (v) {
                setState(() {});
                if (int.tryParse(v) != null) Prefs.setI(prefKey, int.parse(v));
              })),
          if (sort != null) sort,
        ]),
      );

  Widget card(Map<String, Object?> p, String status, Color color, {Widget? action}) => Container(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: ListTile(
          dense: true,
          title: Text('${p['name']}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          subtitle: Text(status, style: TextStyle(color: color)),
          trailing: action,
        ),
      );

  Future<void> order(Map<String, Object?> p) async {
    final n = TextEditingController();
    if (!await appDialog(context, 'طلب شراء ${p['name']}', content: WField(c: n, number: true, center: true, hint: 'الكمية'), ok: 'حفظ')) return;
    final d = await Db.get();
    await d.insert('purchase_orders', {'productName': '${p['name']}', 'quantity': n.text.trim(), 'clientName': '', 'notes': '', 'time': nowIso()});
    if (mounted) toast(context, 'تمت إضافة طلب الشراء');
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
    if (u != null && mounted) setState(() => unitNo = u);
  }

  @override
  Widget build(BuildContext context) {
    final dated = [for (final p in products) if (daysLeft(p) != null && (p['quantity'] as num) > 0) p];
    final expiring = [for (final p in dated) if (daysLeft(p)! <= num0(days.text) && matches(p)) p]..sort((a, b) => daysLeft(a)!.compareTo(daysLeft(b)!));
    final low = [for (final p in products) if (qtyOf(p) <= limitOf(p)) p]..sort((a, b) => qtyOf(a).compareTo(qtyOf(b)));
    int within(int n) => dated.where((p) => daysLeft(p)! > 0 && daysLeft(p)! <= n).length;

    return DefaultTabController(
      length: 2,
      initialIndex: widget.tab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('تنبيهات المخزون'),
          bottom: TabBar(tabs: [const Tab(text: 'قريبة الانتهاء'), Tab(text: 'عند الحد الأدنى (${low.length})')]),
        ),
        body: TabBarView(children: [
          Column(children: [
            Row(children: [
              counter('منتهية', dated.where((p) => daysLeft(p)! <= 0).length, Colors.red),
              counter('خلال 7 أيام', within(7), Colors.orange),
              counter('خلال 30 يوماً', within(30), C.blue),
            ]),
            filters(days, 'expiryDays'),
            Expanded(
              child: expiring.isEmpty
                  ? const Center(child: Text('لا توجد أصناف تنتهي خلال الفترة'))
                  : ListView(children: [
                      for (final p in expiring)
                        card(p, daysLeft(p)! <= 0 ? 'منتهي - ${p['expairy']}' : 'باقي ${daysLeft(p)} يوم - ${p['expairy']}', daysLeft(p)! <= 0 ? Colors.red : Colors.orange),
                    ]),
            ),
          ]),
          Column(children: [
            Row(children: [
              counter('نفدت تماماً', low.where((p) => qtyOf(p) <= 0).length, Colors.red),
              counter('عند الحد أو تحته', low.where((p) => qtyOf(p) > 0).length, Colors.orange),
            ]),
            filters(limit, 'minLimit', sort: IconButton(icon: const Icon(Icons.filter_list), onPressed: pickUnit)),
            Expanded(
              child: ListView(children: [
                for (final p in low.where(matches))
                  card(p, qtyOf(p) <= 0 ? 'نفد' : 'المتوفر: ${money(qtyOf(p))}', qtyOf(p) <= 0 ? Colors.red : Colors.orange,
                      action: GradBtn('طلب شراء', height: 32, onTap: () => order(p))),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}
