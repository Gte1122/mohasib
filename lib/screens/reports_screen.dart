import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'stock_alerts.dart';
import 'store_moves.dart';
import 'service_screens.dart';
import '../prefs.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final items = <(String, Widget)>[
      ('تقرير بحركة الصندوق', const BoxesScreen()),
      ('تقرير بالفواتير', const InvoicesReport()),
      ('تقرير بحركة الصنف', const ItemMoveReport()),
      ('تقرير بحركة العملاء', const RankReport(client: true, items: false)),
      ('تقرير بحركة الموردين', const RankReport(client: false, items: false)),
      ('مبيعات الأصناف', const RankReport(client: true, items: true)),
      ('تقرير بأرباح العميل', const PartyStatReport(client: true)),
      ('تقرير بمشتريات المورد', const PartyStatReport(client: false)),
      ('أصناف تنفذ قريبًا من المخزن', const StockAlertsScreen(tab: 1)),
      ('الأقساط المتأخرة', const LateInstallments()),
      ('الإقرار الضريبي', const TaxReturn()),
      if (Prefs.b('sec_maintenance')) ('الصيانة', const ServiceScreen(kind: 'maintenance', title: 'الصيانة')),
      if (Prefs.b('sec_maintenance')) ('تقرير بالصيانات الغير مكتملة', const OpenOrdersReport(kind: 'maintenance', title: 'الصيانة')),
      if (Prefs.b('sec_rental')) ('التأجير', const ServiceScreen(kind: 'rental', title: 'التأجير')),
      if (Prefs.b('sec_tailoring')) ('الخياطة', const ServiceScreen(kind: 'tailoring', title: 'الخياطة')),
    ];
    return AppPage(
      title: 'الاستعلامات والتقارير',
      body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [for (final i in items) SettingNav(i.$1, () => go(i.$2))]),
    );
  }
}

String _end(DateTimeRange r) => r.end.add(const Duration(days: 1)).toIso8601String();

/// Most / least active customers or suppliers, or most / least sold items.
class RankReport extends StatefulWidget {
  final bool client;
  final bool items;
  const RankReport({super.key, required this.client, required this.items});
  @override
  State<RankReport> createState() => _RankReportState();
}

class _RankReportState extends State<RankReport> {
  bool most = true;
  DateTimeRange? range;
  List<Map<String, Object?>> rows = [];

  Future<void> load() async {
    final d = await Db.get();
    final args = <Object?>[];
    var cond = "(i.isArchived IS NULL OR i.isArchived = 0) AND i.returnedinvoice = 0";
    if (range != null) {
      cond += ' AND i.time >= ? AND i.time < ?';
      args.addAll([range!.start.toIso8601String(), _end(range!)]);
    }
    final order = most ? 'DESC' : 'ASC';
    List<Map<String, Object?>> r;
    if (widget.items) {
      r = await d.rawQuery('SELECT t.brandname AS name, SUM((t.quantity + COALESCE(t.bonus, 0)) * COALESCE(t.unitQty, 1)) AS v FROM saleinvoicestrans t JOIN saleinvoices i ON i._id = t.invoice_id WHERE $cond GROUP BY t.brandname ORDER BY v $order LIMIT 100', args);
    } else {
      final inv = widget.client ? 'saleinvoices' : 'buyinvoices';
      r = await d.rawQuery("SELECT i.name AS name, COUNT(*) AS v FROM $inv i WHERE $cond AND i.name IS NOT NULL AND i.name != '' GROUP BY i.name ORDER BY v $order LIMIT 100", args);
    }
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.items ? 'مبيعات الأصناف' : (widget.client ? 'تقرير بحركة العملاء' : 'تقرير بحركة الموردين');
    final a = widget.items ? 'الأصناف الأكثر مبيعًا' : (widget.client ? 'العملاء الأكثر حركة' : 'الموردين الأكثر حركة');
    final b = widget.items ? 'الأصناف الأقل مبيعًا' : (widget.client ? 'العملاء الأقل حركة' : 'الموردين الأقل حركة');
    final msg = widget.items ? 'هذا التقرير يعرض كمية الأصناف التي بيعت بفواتير المبيعات' : 'هذا التقرير يعرض ${widget.client ? 'العملاء' : 'الموردين'} المدرجين بفواتير ${widget.client ? 'المبيعات' : 'المشتريات'}، وعدد الفواتير يمثل عدد الفواتير لكل ${widget.client ? 'عميل' : 'مورد'}';
    return AppPage(
      title: t,
      actions: [IconButton(icon: const Icon(Icons.info_outline), onPressed: () => info(context, msg))],
      body: Column(children: [
        Row(children: [
          chipToggle(b, !most, () {
            most = false;
            setState(() {});
            load();
          }),
          chipToggle(a, most, () {
            most = true;
            setState(() {});
            load();
          }),
        ]),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        THead([widget.items ? 'الكمية المباعة' : 'عدد الفواتير', widget.items ? 'اسم الصنف' : (widget.client ? 'اسم العميل' : 'اسم المورد')]),
        Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => TRow([Text(money(rows[i]['v'] as num)), Text('${rows[i]['name']}')], index: i))),
      ]),
    );
  }
}

/// Profit / purchases for one customer or supplier.
class PartyStatReport extends StatefulWidget {
  final bool client;
  const PartyStatReport({super.key, required this.client});
  @override
  State<PartyStatReport> createState() => _PartyStatReportState();
}

class _PartyStatReportState extends State<PartyStatReport> {
  String? party;
  List<String> names = [];
  DateTimeRange? range;
  Map<String, double> v = {};

  @override
  void initState() {
    super.initState();
    Db.get().then((d) async {
      final r = await d.query(widget.client ? 'clients' : 'suppliers', orderBy: 'name');
      if (mounted) setState(() => names = [for (final x in r) '${x['name']}']);
    });
  }

  Future<void> load() async {
    if (party == null) return;
    final d = await Db.get();
    final inv = widget.client ? 'saleinvoices' : 'buyinvoices';
    final args = <Object?>[party];
    var cond = "name = ? AND (isArchived IS NULL OR isArchived = 0)";
    if (range != null) {
      cond += ' AND time >= ? AND time < ?';
      args.addAll([range!.start.toIso8601String(), _end(range!)]);
    }
    Future<double> s(String col, String extra) async => ((await d.rawQuery('SELECT SUM($col) x FROM $inv WHERE $cond $extra', args)).first['x'] as num?)?.toDouble() ?? 0;
    Future<double> c(String extra) async => ((await d.rawQuery('SELECT COUNT(*) x FROM $inv WHERE $cond $extra', args)).first['x'] as num?)?.toDouble() ?? 0;
    final r = {
      'cash': await s('total', 'AND type = 1 AND returnedinvoice = 0'),
      'credit': await s('total', 'AND type = 0 AND returnedinvoice = 0'),
      'returns': await s('total', 'AND returnedinvoice = 1'),
      'profit': await s('profit', 'AND returnedinvoice = 0'),
      'nCash': await c('AND type = 1 AND returnedinvoice = 0'),
      'nCredit': await c('AND type = 0 AND returnedinvoice = 0'),
    };
    if (mounted) setState(() => v = r);
  }

  @override
  Widget build(BuildContext context) {
    final cards = <(String, String)>[
      (widget.client ? 'المبيعات نقدًا' : 'المشتريات نقدًا', money(v['cash'])),
      (widget.client ? 'المبيعات بالآجل' : 'المشتريات بالآجل', money(v['credit'])),
      ('المردودات', money(v['returns'])),
      if (widget.client) ('إجمالي الأرباح', money(v['profit'])),
      ('عدد الفواتير النقدية', money(v['nCash'])),
      ('عدد الفواتير الآجلة', money(v['nCredit'])),
    ];
    return AppPage(
      title: widget.client ? 'تقرير بأرباح العميل' : 'تقرير بمشتريات المورد',
      body: Column(children: [
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Padding(
          padding: const EdgeInsets.all(8),
          child: DropdownButtonFormField<String>(
            value: party,
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87),
            hint: Text('ابحث عن ${widget.client ? 'عميل' : 'مورد'}', style: const TextStyle(color: Colors.black38)),
            decoration: const InputDecoration(filled: true, fillColor: C.field, isDense: true, border: InputBorder.none),
            items: [for (final n in names) DropdownMenuItem(value: n, child: Text(n))],
            onChanged: (x) {
              party = x;
              load();
            },
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.symmetric(horizontal: 8), children: [
            for (final c in cards)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(color: const Color(0xFFE8E8E8), borderRadius: BorderRadius.circular(6)),
                child: ListTile(title: Text(c.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)), subtitle: Text(party == null ? 'لا يوجد' : c.$2, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))),
              ),
          ]),
        ),
      ]),
    );
  }
}

class ItemMoveReport extends StatefulWidget {
  const ItemMoveReport({super.key});
  @override
  State<ItemMoveReport> createState() => _ItemMoveReportState();
}

class _ItemMoveReportState extends State<ItemMoveReport> {
  Map<String, Object?>? prod;
  DateTimeRange? range;
  List<Map<String, Object?>> rows = [];
  Map<String, double> v = {};

  Future<void> load() async {
    if (prod == null) return;
    final d = await Db.get();
    final args = <Object?>[prod!['_id']];
    var cond = 'prodId = ? AND (isArchived IS NULL OR isArchived = 0)';
    if (range != null) {
      cond += ' AND time >= ? AND time < ?';
      args.addAll([range!.start.toIso8601String(), _end(range!)]);
    }
    final r = await d.query('product_traffic', where: cond, whereArgs: args, orderBy: '_id DESC');
    double sum(bool inn, String proc) => r.where((e) => (e['isIn'] == 1) == inn && '${e['process']}'.contains(proc)).fold(0.0, (a, e) => a + (e['quantity'] as num).toDouble());
    final cur = await d.query('products', where: '_id = ?', whereArgs: [prod!['_id']]);
    if (mounted) {
      setState(() {
        rows = r;
        v = {'buy': sum(true, 'المشتريات') - sum(false, 'مردود المشتريات'), 'sale': sum(false, 'المبيعات') - sum(true, 'مردود المبيعات'), 'now': (cur.first['quantity'] as num).toDouble()};
      });
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تقرير بحركة الصنف',
        actions: [IconButton(icon: const Icon(Icons.info_outline), onPressed: () => info(context, 'هذا التقرير يعرض حركة الصنف المحدد، بناء على عمليات البيع والشراء، والتقرير التفصيلي لحركة الصنف يعرض حركة الصنف بشكل مفصل عند أي عملية تمت على الصنف.'))],
        body: Column(children: [
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          Padding(
            padding: const EdgeInsets.all(8),
            child: GradBtn(prod == null ? 'ابحث عن صنف' : '${prod!['name']}', width: double.infinity, onTap: () async {
              final d = await Db.get();
              final p = await pickProduct(context, await d.query('products', orderBy: 'name COLLATE NOCASE'));
              if (p != null) {
                prod = p;
                load();
              }
            }),
          ),
          Row(children: [
            for (final c in [('إجمالي المشتريات', v['buy']), ('إجمالي المبيعات', v['sale']), ('الكمية الحالية بالمخزن', v['now'])])
              Expanded(child: Container(margin: const EdgeInsets.all(3), padding: const EdgeInsets.all(6), decoration: BoxDecoration(color: const Color(0xFFE8E8E8), borderRadius: BorderRadius.circular(6)), child: Column(children: [Text(c.$1, style: const TextStyle(color: Colors.black87, fontSize: 11, fontWeight: FontWeight.bold)), Text(prod == null ? 'لا يوجد' : money(c.$2), style: const TextStyle(color: Colors.black54, fontSize: 11))]))),
          ]),
          const THead(['الكمية', 'السعر', 'العملية', 'التاريخ']),
          Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => TRow([Text(money(rows[i]['quantity'] as num)), Text(money(rows[i]['price'] as num?)), Text('${rows[i]['process']} ${rows[i]['invoiceNum'] ?? ''}', style: const TextStyle(fontSize: 11)), Text(fmtDate('${rows[i]['time']}').substring(0, 10), style: const TextStyle(fontSize: 10))], index: i))),
        ]),
      );
}

class InvoicesReport extends StatefulWidget {
  const InvoicesReport({super.key});
  @override
  State<InvoicesReport> createState() => _InvoicesReportState();
}

class _InvoicesReportState extends State<InvoicesReport> {
  DateTimeRange? range;
  String filter = 'all';
  String q = '';
  int? boxId; // null = all boxes
  List<Map<String, Object?>> boxes = [];
  List<Map<String, Object?>> rows = [];
  static const filters = {
    'all': 'جميع العمليات', 'saleCash': 'فواتير المبيعات نقدا', 'saleCredit': 'فواتير المبيعات آجل', 'buyCash': 'فواتير المشتريات نقدا',
    'buyCredit': 'فواتير المشتريات آجل', 'saleRet': 'مردود فواتير البيع', 'buyRet': 'مردود فواتير الشراء',
  };

  Future<void> load() async {
    final d = await Db.get();
    final out = <Map<String, Object?>>[];
    for (final k in [Kind.sale, Kind.buy]) {
      final args = <Object?>[];
      var cond = '(isArchived IS NULL OR isArchived = 0)';
      if (range != null) {
        cond += ' AND time >= ? AND time < ?';
        args.addAll([range!.start.toIso8601String(), _end(range!)]);
      }
      if (boxId != null) {
        cond += ' AND boxId = ?';
        args.add(boxId);
      }
      if (q.isNotEmpty) {
        cond += ' AND (CAST(invoiceNum AS TEXT) = ? OR _id IN (SELECT invoice_id FROM ${k.transTable} WHERE brandname LIKE ?))';
        args.addAll([q, '%$q%']);
      }
      final r = await d.query(k.invTable, where: cond, whereArgs: args, orderBy: 'time DESC');
      for (final e in r) {
        final ret = e['returnedinvoice'] == 1, cash = e['type'] == 1;
        final tag = k == Kind.sale ? (ret ? 'saleRet' : (cash ? 'saleCash' : 'saleCredit')) : (ret ? 'buyRet' : (cash ? 'buyCash' : 'buyCredit'));
        if (filter == 'all' || filter == tag) out.add({...e, 'tag': tag, 'kind': k == Kind.sale ? 'بيع' : 'شراء'});
      }
    }
    out.sort((a, b) => '${b['time']}'.compareTo('${a['time']}'));
    if (mounted) setState(() => rows = out);
  }

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) => mounted ? setState(() => boxes = b) : null);
    load();
  }

  String get title {
    final box = boxes.where((b) => b['_id'] == boxId).toList();
    return box.isEmpty ? 'تقرير بالفواتير' : 'فواتير ${box.first['name']}';
  }

  /// "احصائيات": count and total of the listed invoices, split by cash and credit.
  void stats() {
    var type = -1; // -1 all, 1 cash, 0 credit
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final list = rows.where((r) => type == -1 || r['type'] == type).toList();
        final sum = list.fold<double>(0, (a, e) => a + (e['total'] as num).toDouble());
        return AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('احصائيات الفواتير', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final o in const [(-1, 'الكل'), (1, 'نقدًا'), (0, 'آجل')])
              RadioListTile<int>(dense: true, value: o.$1, groupValue: type, title: Text(o.$2, style: const TextStyle(color: Colors.black87)), onChanged: (v) => set(() => type = v!)),
            Text('عدد الفواتير : ${list.length}', style: const TextStyle(color: Colors.black87)),
            const SizedBox(height: 6),
            Text('الإجمالي: ${moneyC(sum)}', style: const TextStyle(color: Colors.black87)),
          ]),
        );
      }),
    );
  }

  Future<void> make({required bool preview, bool image = false}) => PdfService.report('$title - ${filters[filter]}', [
        'رقم الفاتورة',
        'النوع',
        'العميل/المورد',
        'الإجمالي',
        'المدفوع',
        'التاريخ'
      ], [
        for (final r in rows) ['${r['invoiceNum']}', '${r['kind']}', '${r['name'] ?? ''}', money(r['total'] as num), money(r['prepayment'] as num), fmtDate('${r['time']}')]
      ], preview: preview, image: image);

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (a, e) => a + (e['total'] as num).toDouble());
    return AppPage(
      title: title,
      actions: [
        PopupMenuButton<int>(
          tooltip: 'الصندوق',
          icon: const Icon(Icons.account_balance_wallet_outlined),
          onSelected: (v) {
            setState(() => boxId = v == 0 ? null : v);
            load();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 0, child: Text('كل الصناديق')),
            for (final b in boxes) PopupMenuItem(value: b['_id'] as int, child: Text('${b['name']}')),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.filter_alt_outlined),
          onPressed: () async {
            String sel = filter;
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => StatefulBuilder(
                builder: (c, set) => AlertDialog(
                  backgroundColor: Colors.white,
                  title: const Text('فرز حسب', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87)),
                  content: SingleChildScrollView(child: Column(children: [for (final e in filters.entries) RadioListTile<String>(dense: true, title: Text(e.value, style: const TextStyle(color: Colors.black87, fontSize: 13)), value: e.key, groupValue: sel, onChanged: (v) => set(() => sel = v!))])),
                  actionsAlignment: MainAxisAlignment.spaceEvenly,
                  actions: [GradBtn('إلغاء', red: true, onTap: () => Navigator.pop(c, false)), GradBtn('بحث', onTap: () => Navigator.pop(c, true))],
                ),
              ),
            );
            if (ok == true) {
              filter = sel;
              load();
            }
          },
        ),
        IconButton(
          icon: const Icon(Icons.print_outlined),
          onPressed: () => menuDialog(context, 'طباعة تقرير بالفواتير', [
            ('استعراض التقرير PDF', () => make(preview: true)),
            ('مشاركة التقرير PDF', () => make(preview: false)),
            ('مشاركة التقرير كصورة', () => make(preview: false, image: true)),
          ]),
        ),
      ],
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: WField(hint: 'اسم الصنف أو رقم الفاتورة', center: true, onChanged: (v) {
            q = v.trim();
            load();
          }),
        ),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Text('${filters[filter]}  •  ${rows.length} فاتورة  •  ${moneyC(total)}', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        const THead(['الإجمالي', 'التاريخ', 'رقم الفاتورة', 'العميل/المورد']),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) => TRow([
              Text(money(rows[i]['total'] as num)),
              Text(fmtDate('${rows[i]['time']}').substring(0, 10), style: const TextStyle(fontSize: 11)),
              Text('${rows[i]['invoiceNum']}\n${rows[i]['kind']}${rows[i]['returnedinvoice'] == 1 ? ' (مردود)' : ''}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
              Text('${rows[i]['name'] ?? ''}'),
            ], index: i),
          ),
        ),
        Padding(padding: const EdgeInsets.all(8), child: GradBtn('احصائيات', onTap: stats)),
      ]),
    );
  }
}

class LateInstallments extends StatefulWidget {
  const LateInstallments({super.key});
  @override
  State<LateInstallments> createState() => _LateInstallmentsState();
}

class _LateInstallmentsState extends State<LateInstallments> {
  List<Map<String, Object?>> rows = [];

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.rawQuery('SELECT i.*, c.name AS cname, v.invoiceNum AS num FROM installments i LEFT JOIN clients c ON c._id = i.client_id LEFT JOIN saleinvoices v ON v._id = i.inv_id WHERE i.isPaid = 0 ORDER BY i.dueDate');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الأقساط',
        body: Column(children: [
          const THead(['القسط', 'تاريخ الاستحقاق', 'العميل', 'الفاتورة']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final late = DateTime.parse('${rows[i]['dueDate']}').isBefore(DateTime.now());
                return TRow([
                  Text(money(rows[i]['amount'] as num), style: TextStyle(color: late ? Colors.red : null, fontWeight: FontWeight.bold)),
                  Text('${rows[i]['dueDate']}'.substring(0, 10)),
                  Text('${rows[i]['cname'] ?? ''}'),
                  Text('${rows[i]['num'] ?? ''}'),
                ], index: i, onTap: () async {
                  final box = await defaultBoxId();
                  if (box == null || rows[i]['client_id'] == null) return;
                  if (!await appDialog(context, 'تسديد القسط ${money(rows[i]['amount'] as num)}؟')) return;
                  final d = await Db.get();
                  await Svc.settle(Kind.sale, rows[i]['client_id'] as int, (rows[i]['amount'] as num).toDouble(), box, notes: 'تسديد قسط فاتورة ${rows[i]['num']}');
                  await d.update('installments', {'isPaid': 1, 'paid': rows[i]['amount']}, where: '_id = ?', whereArgs: [rows[i]['_id']]);
                  load();
                });
              },
            ),
          ),
        ]),
      );
}

class TaxReturn extends StatefulWidget {
  const TaxReturn({super.key});
  @override
  State<TaxReturn> createState() => _TaxReturnState();
}

class _TaxReturnState extends State<TaxReturn> {
  Map<String, double> s = {};
  int year = DateTime.now().year;
  int quarter = (DateTime.now().month - 1) ~/ 3;

  DateTime get from => DateTime(year, quarter * 3 + 1, 1);
  DateTime get to => DateTime(year, quarter * 3 + 4, 0);

  Future<void> load() async {
    final r = await Svc.summary(from, to);
    if (mounted) setState(() => s = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  String day(DateTime d) => fmtDate(d.toIso8601String()).substring(0, 10);

  static const cards = [
    [('ضريبة القيمة المضافة المستحقة', 'taxDue')],
    [('إجمالي المبيعات', 'sales'), ('إجمالي ضريبة المبيعات', 'saleTax')],
    [('إجمالي المشتريات', 'buys'), ('إجمالي ضريبة المشتريات', 'buyTax')],
  ];

  void printDialog() {
    Future<void> make({required bool preview, bool image = false}) => PdfService.report('الإقرار الضريبي من ${day(from)} إلى ${day(to)}', [
          'المبلغ',
          'البند'
        ], [
          for (final card in cards)
            for (final c in card) [moneyC(s[c.$2]), c.$1]
        ], preview: preview, image: image);
    menuDialog(context, 'طباعة التقرير', [
      ('عرض التقرير PDF', () => make(preview: true)),
      ('مشاركة التقرير PDF', () => make(preview: false)),
      ('مشاركة التقرير كصورة', () => make(preview: false, image: true)),
    ]);
  }

  void pick({int? q, int step = 0}) {
    setState(() {
      quarter = q ?? quarter;
      year += step;
    });
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الإقرار الضريبي للعملة ${Prefs.currency}',
        actions: [IconButton(tooltip: 'طباعة', icon: const Icon(Icons.picture_as_pdf), onPressed: printDialog)],
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Row(children: [
            for (final (i, name) in const ['الربع الأول', 'الربع الثاني', 'الربع الثالث', 'الربع الرابع'].indexed) chipToggle(name, quarter == i, () => pick(q: i)),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(tooltip: 'السنة السابقة', icon: const Icon(Icons.remove), onPressed: () => pick(step: -1)),
            Text('من ${day(from)}  إلى ${day(to)}'),
            IconButton(tooltip: 'السنة التالية', icon: const Icon(Icons.add), onPressed: () => pick(step: 1)),
          ]),
          for (final card in cards)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFF8E62F7), borderRadius: BorderRadius.circular(12)),
              child: Column(children: [
                for (final c in card) ...[
                  Text(c.$1, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(money(s[c.$2]), style: const TextStyle(fontSize: 26)),
                ],
              ]),
            ),
        ]),
      );
}
