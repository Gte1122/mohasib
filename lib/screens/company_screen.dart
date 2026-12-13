import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// حركة الشركة: overall performance for a period.
class CompanyScreen extends StatefulWidget {
  const CompanyScreen({super.key});
  @override
  State<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends State<CompanyScreen> {
  Map<String, double> s = {};
  List<Map<String, Object?>> boxes = [];
  int? boxId; // null = all boxes
  DateTimeRange? range;

  static const _all = <(String, String, IconData, Color)>[
    ('إجمالي المبيعات', 'sales', Icons.point_of_sale, Color(0xFF2E8B57)),
    ('تكلفة المبيعات', 'salesCost', Icons.sell, Color(0xFF8D6E63)),
    ('إجمالي المشتريات', 'buys', Icons.shopping_cart, Color(0xFF1E88E5)),
    ('إجمالي الإيرادات', 'grossProfit', Icons.trending_up, Color(0xFF43A047)),
    ('إجمالي المصروفات', 'expenses', Icons.money_off, Color(0xFFE53935)),
    ('إجمالي إيرادات الصيانة', 'maintenance', Icons.build, Color(0xFF00838F)),
    ('صافي الأرباح', 'netProfit', Icons.account_balance_wallet, Color(0xFF6A1B9A)),
    ('الديون علينا', 'forSuppliers', Icons.north_east, Color(0xFFEF6C00)),
    ('الديون لنا', 'onClients', Icons.south_west, Color(0xFF00897B)),
    ('مردود المبيعات', 'saleReturns', Icons.assignment_return, Color(0xFFC62828)),
    ('مردود المشتريات', 'buyReturns', Icons.keyboard_return, Color(0xFF455A64)),
    ('رأس المال بسعر الشراء', 'capitalCost', Icons.inventory_2, Color(0xFF5D4037)),
    ('رأس المال بسعر البيع', 'capitalSale', Icons.storefront, Color(0xFF283593)),
  ];

  List<(String, String, IconData, Color)> get items => [for (final i in _all) if (i.$2 != 'maintenance' || Prefs.b('sec_maintenance')) i];

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) => mounted ? setState(() => boxes = b) : null);
    load();
  }

  Future<void> load() async {
    final r = await Svc.summary(range?.start ?? DateTime(2000), range?.end ?? DateTime(2100), boxId: boxId);
    if (mounted) setState(() => s = r);
  }

  String get title {
    final box = boxes.where((b) => b['_id'] == boxId).toList();
    return box.isEmpty ? 'حركة الشركة' : 'حركة ${box.first['name']}';
  }

  void printDialog() {
    Future<void> make({required bool preview, bool image = false}) => PdfService.report(title, ['المبلغ', 'البند'], [
          for (final i in items) [moneyC(s[i.$2]), i.$1]
        ], preview: preview, image: image);
    menuDialog(context, 'طباعة التقرير', [
      ('عرض التقرير PDF', () => make(preview: true)),
      ('مشاركة التقرير PDF', () => make(preview: false)),
      ('مشاركة التقرير كصورة', () => make(preview: false, image: true)),
    ]);
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: title,
        actions: [
          PopupMenuButton<int>(
            tooltip: 'الصندوق',
            icon: const Icon(Icons.filter_alt),
            onSelected: (v) {
              setState(() => boxId = v == 0 ? null : v);
              load();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 0, child: Text('كل الصناديق')),
              for (final b in boxes) PopupMenuItem(value: b['_id'] as int, child: Text('${b['name']}')),
            ],
          ),
          IconButton(tooltip: 'طباعة', icon: const Icon(Icons.picture_as_pdf), onPressed: printDialog),
        ],
        body: Column(children: [
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(8), children: [
              for (final i in items)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  child: ListTile(
                    leading: Icon(i.$3, color: i.$4),
                    title: Text(i.$1, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                    trailing: Text(moneyC(s[i.$2]), style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
          ),
        ]),
      );
}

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
