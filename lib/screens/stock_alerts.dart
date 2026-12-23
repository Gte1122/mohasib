import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'report_widgets.dart';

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
  int tab = 0;
  /// Base units of each product sold in the last 30 days.
  Map<int, double> sold = {};
  Set<String> ordered = {};

  @override
  void initState() {
    super.initState();
    tab = widget.tab == 0 && Prefs.b('showExpiry') ? 0 : 1;
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('products', where: 'isServProd IS NOT 1', orderBy: 'name COLLATE NOCASE');
    final since = DateTime.now().subtract(const Duration(days: 30)).toIso8601String();
    final sales = await d.rawQuery("SELECT prodId, SUM(quantity) q FROM product_traffic WHERE process = 'المبيعات' AND isArchived = 0 AND time >= ? GROUP BY prodId", [since]);
    final orders = await d.query('purchase_orders', columns: ['productName']);
    if (!mounted) return;
    setState(() {
      products = r;
      sold = {for (final x in sales) if (x['prodId'] != null) x['prodId'] as int: (x['q'] as num?)?.toDouble() ?? 0};
      ordered = {for (final x in orders) '${x['productName']}'};
    });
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

  Widget counter(String label, int n, Color bg, Color color) => Expanded(
        child: Container(
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Text('$n', style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
          ]),
        ),
      );

  /// Search box with the number field of the tab next to it.
  Widget filters(TextEditingController number, String prefKey, {Widget? sort}) => Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          Expanded(child: WField(hint: 'بحث باسم الصنف', center: true, onChanged: (v) => setState(() => q = v))),
          const SizedBox(width: 8),
          SizedBox(
              width: 80,
              child: WField(c: number, number: true, center: true, onChanged: (v) {
                setState(() {});
                if (int.tryParse(v) != null) Prefs.setI(prefKey, int.parse(v));
              })),
          if (sort != null) sort,
        ]),
      );

  Widget card(Map<String, Object?> p, String status, Color color, {double? level, Widget? action}) => Container(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['name']}', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
              Text(status, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold)),
              if (level != null) ...[
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: level.clamp(0, 1).toDouble(), minHeight: 5, color: color, backgroundColor: Colors.white12)),
              ],
            ]),
          ),
          if (action != null) ...[const SizedBox(width: 10), action],
        ]),
      );

  Future<void> order(Map<String, Object?> p) async {
    if (ordered.contains('${p['name']}')) return toast(context, 'الصنف موجود في طلبات الشراء');
    final n = TextEditingController();
    if (!await navyDialog(context, 'طلب شراء ${p['name']}', content: WField(c: n, number: true, center: true, hint: 'الكمية'), ok: 'حفظ')) return;
    final d = await Db.get();
    await d.insert('purchase_orders', {'productName': '${p['name']}', 'quantity': n.text.trim(), 'clientName': '', 'notes': '', 'time': nowIso()});
    await load();
    if (mounted) toast(context, 'تمت إضافة طلب الشراء');
  }

  Future<void> pickUnit() async {
    final u = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text('فرز كمية الأصناف حسب :', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 14)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in const [(1, 'وحدة الصنف الأولى'), (2, 'وحدة الصنف الثانية'), (3, 'وحدة الصنف الثالثة')])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: GradBtn(e.$2, outlined: true, on: e.$1 == unitNo, width: 240, onTap: () => Navigator.pop(c, e.$1))),
        ]),
      ),
    );
    if (u != null && mounted) setState(() => unitNo = u);
  }

  void help() => navyDialog(context, 'تنبيهات المخزون',
      ok: null,
      content: const Text(
        'تظهر هنا الأصناف التي بلغت الحد الأدنى أو نفدت. الرقم في الحقل هو الحد المستخدم للصنف الذي ليس له حد خاص.\n\n'
        '«يكفي N يوم» تقدير من مبيعات آخر 30 يومًا، و«بلا بيع» تعني أنه لم يُبع منه شيء خلالها.\n\n'
        'زر «طلب شراء» يضيف الصنف إلى طلبات الشراء، ويصير «في الطلبات» إن كان مضافًا.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontSize: 13, height: 1.7),
      ));

  String cover(Map<String, Object?> p) {
    final perDay = (sold[p['_id']] ?? 0) / 30;
    if (perDay <= 0) return 'بلا بيع';
    return 'يكفي ${((p['quantity'] as num) / perDay).ceil()} يوم';
  }

  @override
  Widget build(BuildContext context) {
    final expiry = Prefs.b('showExpiry');
    final dated = [for (final p in products) if (daysLeft(p) != null && (p['quantity'] as num) > 0) p];
    final expiring = [for (final p in dated) if (daysLeft(p)! <= num0(days.text) && matches(p)) p]..sort((a, b) => daysLeft(a)!.compareTo(daysLeft(b)!));
    final low = [for (final p in products) if (qtyOf(p) <= limitOf(p)) p]..sort((a, b) => qtyOf(a).compareTo(qtyOf(b)));
    int within(int n) => dated.where((p) => daysLeft(p)! > 0 && daysLeft(p)! <= n).length;
    const darkRed = Color(0xFF3B2129), darkOrange = Color(0xFF3A2D1B);
    final shown = [for (final p in low) if (matches(p)) p];

    return AppPage(
      title: 'تنبيهات المخزون',
      actions: [IconButton(tooltip: 'شرح', icon: const Icon(Icons.help_outline), onPressed: help)],
      body: Column(children: [
        if (expiry) Segments(['قريبة الانتهاء', 'عند الحد الأدنى (${low.length})'], tab, (i) => setState(() => tab = i)),
        if (tab == 0) ...[
          Row(children: [
            counter('منتهية', dated.where((p) => daysLeft(p)! <= 0).length, darkRed, C.red),
            counter('خلال 7 أيام', within(7), darkOrange, Colors.orange),
            counter('خلال 30 يوماً', within(30), C.card, C.teal),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
                'قيمة معرضة للتلف (بتكلفة الشراء): ${{
                  for (final x in expiring) '${x['currency'] ?? ''}'
                }.map((cur) => '${money(expiring.where((x) => '${x['currency'] ?? ''}' == cur).fold<double>(0, (t, x) => t + ((x['buyprice'] as num?) ?? 0) * ((x['quantity'] as num?) ?? 0)))} ${cur.isEmpty ? Prefs.currency : cur}').join(' · ')}',
                style: const TextStyle(color: Colors.orange, fontSize: 12)),
          ),
          filters(days, 'expiryDays'),
          Expanded(
            child: expiring.isEmpty
                ? const Center(child: Text('لا توجد أصناف تنتهي خلال الفترة', style: TextStyle(color: Colors.white70)))
                : ListView(children: [
                    for (final p in expiring)
                      card(p, daysLeft(p)! <= 0 ? 'منتهي - ${p['expairy']}' : 'باقي ${daysLeft(p)} يوم - ${p['expairy']}', daysLeft(p)! <= 0 ? C.red : Colors.orange),
                  ]),
          ),
        ] else ...[
          Row(children: [
            counter('نفدت تماماً', low.where((p) => qtyOf(p) <= 0).length, darkRed, C.red),
            counter('عند الحد أو تحته', low.where((p) => qtyOf(p) > 0).length, darkOrange, Colors.orange),
          ]),
          filters(limit, 'minLimit', sort: Prefs.b('multiUnits') ? IconButton(icon: const Icon(Icons.filter_list), onPressed: pickUnit) : null),
          Expanded(
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final p = shown[i];
                final out = qtyOf(p) <= 0;
                final max = limitOf(p);
                return card(p, out ? 'نفد' : 'المتوفر: ${money(qtyOf(p))} · ${cover(p)}', out ? C.red : Colors.orange,
                    level: max <= 0 ? 0 : qtyOf(p) / max,
                    action: GradBtn(ordered.contains('${p['name']}') ? 'في الطلبات ✓' : 'طلب شراء', height: 34, outlined: ordered.contains('${p['name']}'), onTap: () => order(p)));
              },
            ),
          ),
        ],
      ]),
    );
  }
}
