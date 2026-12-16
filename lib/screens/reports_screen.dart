import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'expenses_screen.dart';
import 'invoices_list.dart';
import 'product_screens.dart';
import 'report_widgets.dart';
import 'service_screens.dart';
import 'store_moves.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    Future<void> goLocked(String key, Widget w) async {
      if (await guard(context, key) && context.mounted) go(w);
    }

    /// Stock value per currency of the items: [buy] at the purchase price, otherwise the sale price.
    Future<void> capital(bool buy) async {
      final label = 'إجمالي رأس المال بسعر ${buy ? 'الشراء' : 'البيع'}';
      Future<List<Map<String, Object?>>> totals() async => (await Db.get()).rawQuery(
          "SELECT COALESCE(NULLIF(currency, ''), ?) AS c, SUM(${buy ? 'buyprice' : 'price'} * quantity) AS v FROM products WHERE isServProd IS NOT 1 GROUP BY 1 ORDER BY 1",
          [Prefs.currency]);
      var rows = await totals();
      // value of one unit in the main currency; 1 means no rate was entered
      final rates = {for (final r in await (await Db.get()).query('currencies')) '${r['name']}': (r['rate'] as num).toDouble()};
      double? rateOf(Object? c) => c == Prefs.currency ? 1.0 : (rates['$c'] == 1 ? null : rates['$c']);
      Widget converted() {
        final used = [for (final r in rows) if (((r['v'] as num?) ?? 0) != 0) r];
        if (used.every((r) => r['c'] == Prefs.currency)) return const SizedBox.shrink();
        final missing = [for (final r in used) if (rateOf(r['c']) == null) '${r['c']}'];
        if (missing.isNotEmpty) {
          return Text('أدخل سعر صرف ${missing.join('، ')} لعرض الإجمالي الموحد', textAlign: TextAlign.center, style: const TextStyle(color: Colors.orangeAccent, fontSize: 12));
        }
        final sum = used.fold<double>(0, (t, r) => t + (r['v'] as num) * rateOf(r['c'])!);
        return Text('الإجمالي بما يعادل ${Prefs.currency}: ${money(sum)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold));
      }
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
            backgroundColor: C.bg,
            surfaceTintColor: C.bg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (buy)
                    GradBtn('إصلاح إجمالي رأس المال', width: double.infinity, onTap: () async {
                      if (!await navyDialog(c,
                          'سيُعاد حساب إجمالي رأس المال بسعر الشراء لكل صنف من متوسط تكلفته × كميته المتوفرة، فيُصحَّح أي فرق قديم دون التأثير على بقية البيانات.\nهل تريد المتابعة؟',
                          ok: 'إصلاح')) {
                        return;
                      }
                      final again = await totals();
                      set(() => rows = again);
                      if (c.mounted) toast(c, 'تم إصلاح إجمالي رأس المال');
                    }),
                  const SizedBox(height: 10),
                  Container(
                    width: 74,
                    height: 74,
                    decoration: BoxDecoration(color: const Color(0xFFF3E6C4), borderRadius: BorderRadius.circular(22)),
                    child: const Icon(Icons.home_rounded, size: 52, color: Color(0xFF43A047)),
                  ),
                  const SizedBox(height: 12),
                  const Text('الأسعار لا تشمل قيمة الضريبة', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  if (rows.every((r) => ((r['v'] as num?) ?? 0) == 0)) const Text('لا توجد أصناف في المخزن', style: TextStyle(color: Colors.white60, fontSize: 13)),
                  for (final r in rows.where((r) => ((r['v'] as num?) ?? 0) != 0)) ...[
                    Text('للأصناف المدخلة بال${r['c']}', style: const TextStyle(color: Colors.white, fontSize: 13)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(14)),
                      child: Text('${money(r['v'] as num)} ${r['c']}', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 8),
                  ],
                  converted(),
                ]),
              ),
            ),
            actionsAlignment: MainAxisAlignment.spaceEvenly,
            actions: [
              GradBtn('رجوع', red: true, width: 100, onTap: () => Navigator.pop(c)),
              GradBtn('حسنًا', width: 100, onTap: () => Navigator.pop(c)),
            ],
          ),
        ),
      );
    }

    Future<void> cashBox() async {
      final boxes = await listBoxes();
      if (!context.mounted) return;
      go(boxes.length == 1 ? BoxMovements(box: boxes.first) : const BoxesScreen());
    }

    final items = <(String, IconData, VoidCallback)>[
      ('تقرير بكافة المصروفات', Icons.payments, () => go(const ExpensesReport())),
      ('تقرير بكآفة الفواتير', Icons.receipt_long, () => go(const InvoicesReport())),
      ('تقرير بمبيعات الأصناف', Icons.sell, () => go(const ItemSalesReport())),
      ('تقرير بحركة العملاء', Icons.groups, () => go(const RankReport(client: true))),
      ('تقرير بحركة الموردين', Icons.local_shipping, () => go(const RankReport(client: false))),
      ('تقرير بحركة الصنف', Icons.swap_vert, () => go(const ItemMoveReport())),
      ('تقرير بـأرباح العميل', Icons.trending_up, () => go(const PartyStatReport(client: true))),
      ('تقرير بمشتريات المورد', Icons.shopping_cart, () => go(const PartyStatReport(client: false))),
      ('تقرير بحركة الموظفين', Icons.badge, () => go(const EmployeeRankReport())),
      ('تقرير بكآفة السندات', Icons.description, () => go(const VouchersReport())),
      ('تقرير بالأقساط المتبقية', Icons.event_note, () => go(const LateInstallments())),
      ('عرض فواتير المبيعات', Icons.point_of_sale, () => goLocked('lockSaleView', const InvoicesList(kind: Kind.sale))),
      ('عرض فواتير المشتريات', Icons.shopping_basket, () => goLocked('lockBuyView', const InvoicesList(kind: Kind.buy))),
      ('تقرير بالإقرار الضريبي', Icons.account_balance, () => go(const TaxReturn())),
      ('تقرير بتعاملات الصندوق', Icons.inbox, cashBox),
      ('تقرير بالمبالغ المتبقية عند العملاء', Icons.south_west, () => go(const BalancesReport(kind: Kind.sale))),
      ('تقرير بالمبالغ المتبقية للموردين', Icons.north_east, () => go(const BalancesReport(kind: Kind.buy))),
      if (Prefs.b('sec_maintenance')) ('تقرير بالصيانات الغير مكتملة', Icons.build, () => go(const OpenOrdersReport(kind: 'maintenance', title: 'الصيانة'))),
      ('جرد البضاعة في المخزن', Icons.inventory, () => go(const AvailableProducts())),
      ('إجمالي رأس المال بسعر الشراء', Icons.savings, () => capital(true)),
      ('إجمالي رأس المال بسعر البيع', Icons.storefront, () => capital(false)),
    ];
    return AppPage(
      title: 'التقارير',
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 16), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
          decoration: BoxDecoration(color: C.card.withValues(alpha: .6), borderRadius: BorderRadius.circular(24), border: Border.all(color: Colors.white12)),
          child: Column(children: [
            const Text('جميع تقاريرك في مكان واحد', style: TextStyle(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 10),
            for (final i in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: i.$3,
                    child: Ink(
                      height: 42,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(colors: [C.blue, C.blue2])),
                      child: Row(children: [
                        const SizedBox(width: 12),
                        Expanded(child: Text(i.$1, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700))),
                        Container(
                          width: 36,
                          height: 30,
                          margin: const EdgeInsetsDirectional.only(end: 6),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)),
                          child: Icon(i.$2, size: 18, color: Colors.white),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

const _noBox = 'كل الصناديق';
const _activeSql = '(isArchived IS NULL OR isArchived = 0)';

/// Invoices of one side matching [where] on the invoice columns, newest first.
Future<List<Map<String, Object?>>> _invoices(Kind k, List<String> where, List<Object?> args) async =>
    (await Db.get()).query(k.invTable, where: [_activeSql, ...where].join(' AND '), whereArgs: args, orderBy: 'time DESC');

/// The lines of those same invoices.
Future<List<Map<String, Object?>>> _lines(Kind k, List<String> where, List<Object?> args) async => (await Db.get()).rawQuery(
    'SELECT t.*, i.time AS itime FROM ${k.transTable} t JOIN (SELECT _id, time FROM ${k.invTable} WHERE ${[_activeSql, ...where].join(' AND ')}) i ON i._id = t.invoice_id ORDER BY i.time DESC',
    args);

bool _isReturn(Map<String, Object?> r) => r['returnedinvoice'] == 1;
double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
double _sum(Iterable<Map<String, Object?>> rows, String col) => rows.fold(0.0, (a, r) => a + _num(r[col]));

String _typeName(Kind k, Map<String, Object?> r) =>
    '${_isReturn(r) ? 'مردود ' : 'فاتورة '}${k.title} ${r['type'] == 1 ? 'نقدًا' : 'آجل'}';

/// Cash / credit totals and counts; returns are listed apart.
List<(String, String)> invoiceStats(List<Map<String, Object?>> sales, List<Map<String, Object?>> buys, {bool sale = true, bool buy = true}) {
  Iterable<Map<String, Object?>> pick(List<Map<String, Object?>> l, int type) => l.where((r) => !_isReturn(r) && r['type'] == type);
  final sold = sales.where((r) => !_isReturn(r)), returned = sales.where(_isReturn), buyRet = buys.where(_isReturn);
  return [
    if (sale) ...[
      ('المبيعات نقدًا', orNone(_sum(pick(sales, 1), 'total'))),
      ('المبيعات بالآجل', orNone(_sum(pick(sales, 0), 'total'))),
      ('إجمالي الأرباح', orNone(_sum(sold, 'profit') - _sum(returned, 'profit'))),
      ('الخصومات الممنوحة', orNone(_sum(sold, 'discount'))),
      ('عدد فواتير المبيعات النقدية', orNone(pick(sales, 1).length)),
      ('عدد فواتير المبيعات الآجلة', orNone(pick(sales, 0).length)),
      if (returned.isNotEmpty) ('مردود المبيعات', orNone(_sum(returned, 'total'))),
    ],
    if (buy) ...[
      ('إجمالي المشتريات', orNone(_sum(buys.where((r) => !_isReturn(r)), 'total'))),
      ('عدد فواتير المشتريات النقدية', orNone(pick(buys, 1).length)),
      ('عدد فواتير المشتريات الآجلة', orNone(pick(buys, 0).length)),
      if (buyRet.isNotEmpty) ('مردود المشتريات', orNone(_sum(buyRet, 'total'))),
    ],
  ];
}

const _invoiceHead = ['التاريخ', 'النوع', 'الإجمالي'];
const _lineHead = ['التاريخ', 'الصنف', 'السعر', 'الكمية', 'الإجمالي'];

List<String> _lineRow(Map<String, Object?> l) =>
    [dayOf(l['itime']), '${l['brandname']}', money(l['price'] as num), '${money(l['quantity'] as num)} ${l['unitName'] ?? ''}', money(l['total'] as num)];

List<ReportSection> _invoiceSections(Kind k, List<Map<String, Object?>> invoices, List<Map<String, Object?>> lines) => [
      for (final r in invoices)
        ReportSection(
          const ['الصنف', 'السعر', 'الكمية', 'الإجمالي'],
          [for (final l in lines.where((l) => l['invoice_id'] == r['_id'])) _lineRow(l).sublist(1)],
          title: '${_typeName(k, r)} رقم ${r['invoiceNum']}  •  ${dayOf(r['time'])}  •  ${r['name'] ?? ''}  •  الإجمالي: ${money(r['total'] as num)}',
        ),
    ];

/// الفواتير | الأصناف المباعة for one side.
class InvoiceTabs extends StatefulWidget {
  final Kind kind;
  final List<Map<String, Object?>> invoices, lines;
  final VoidCallback onChanged;
  const InvoiceTabs({super.key, required this.kind, required this.invoices, required this.lines, required this.onChanged});
  @override
  State<InvoiceTabs> createState() => _InvoiceTabsState();
}

class _InvoiceTabsState extends State<InvoiceTabs> {
  int tab = 0;

  Future<void> open(Object? id) async {
    final found = widget.invoices.where((r) => r['_id'] == id).toList();
    if (found.isEmpty) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: widget.kind, invoice: found.first)));
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final inv = widget.invoices, lines = widget.lines;
    return Column(children: [
      Segments(['الفواتير', widget.kind == Kind.sale ? 'الأصناف المباعة' : 'الأصناف المشتراة'], tab, (i) => setState(() => tab = i)),
      Expanded(
        child: tab == 0
            ? ReportTable(
                head: _invoiceHead,
                flex: const [2, 3, 2],
                count: inv.length,
                empty: 'لا توجد فواتير',
                cells: (i) => [
                  Text('${dayOf(inv[i]['time'])}\n${ago('${inv[i]['time']}')}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                  chip(_typeName(widget.kind, inv[i]), _isReturn(inv[i]) || (widget.kind == Kind.sale && inv[i]['type'] == 0) ? chipRed : chipGreen),
                  Text(money(inv[i]['total'] as num)),
                ],
                onTap: (i) => open(inv[i]['_id']),
              )
            : ReportTable(
                head: _lineHead,
                flex: const [2, 3, 2, 2, 2],
                count: lines.length,
                empty: 'لا توجد فواتير',
                cells: (i) => [for (final c in _lineRow(lines[i])) Text(c, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))],
                onTap: (i) => open(lines[i]['invoice_id']),
              ),
      ),
    ]);
  }
}

/// تقرير بكآفة الفواتير. With [cashier] set it shows one employee ('' = without employee).
class InvoicesReport extends StatefulWidget {
  final String? cashier;
  const InvoicesReport({super.key, this.cashier});
  @override
  State<InvoicesReport> createState() => _InvoicesReportState();
}

class _InvoicesReportState extends State<InvoicesReport> {
  List<Map<String, Object?>> boxes = [], sales = [], buys = [], saleLines = [], buyLines = [];
  int? boxId;
  DateTimeRange? range;
  int tab = 0;

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) {
      boxes = b;
      boxId = b.isEmpty ? null : b.first['_id'] as int;
      load();
    });
  }

  Future<void> load() async {
    final where = <String>[];
    final args = <Object?>[];
    inPeriod(where, args, range);
    if (boxId != null) {
      where.add('boxId = ?');
      args.add(boxId);
    }
    if (widget.cashier != null) {
      where.add("COALESCE(cashier, '') = ?");
      args.add(widget.cashier);
    }
    final r = await Future.wait([_invoices(Kind.sale, where, args), _invoices(Kind.buy, where, args), _lines(Kind.sale, where, args), _lines(Kind.buy, where, args)]);
    if (mounted) setState(() { sales = r[0]; buys = r[1]; saleLines = r[2]; buyLines = r[3]; });
  }

  Map<String, Object?>? get box => boxes.where((b) => b['_id'] == boxId).firstOrNull;

  String get title {
    final who = widget.cashier == null ? 'تقرير فواتير' : 'فواتير ${widget.cashier!.isEmpty ? 'بدون موظف' : widget.cashier}';
    return '$who - ${box == null ? _noBox : box!['name']}';
  }

  ReportDoc doc() => ReportDoc(
        '$title\nعملة التقرير: ${box == null ? Prefs.currency : boxCurrency(box!)}',
        stats: invoiceStats(sales, buys),
        sections: [
          if (sales.isNotEmpty) ReportSection(const ['فواتير المبيعات'], [['${sales.length}']]),
          ..._invoiceSections(Kind.sale, sales, saleLines),
          if (buys.isNotEmpty) ReportSection(const ['فواتير المشتريات'], [['${buys.length}']]),
          ..._invoiceSections(Kind.buy, buys, buyLines),
        ],
      );

  @override
  Widget build(BuildContext context) => ReportPage(
        title: title,
        help: widget.cashier == null
            ? 'يعرض إحصائيات وتفاصيل فواتير المبيعات وفواتير المشتريات لجميع الموظفين والفواتير المسجلة بدون موظف.'
            : (widget.cashier!.isEmpty ? 'يعرض إحصائيات وتفاصيل فواتير المبيعات وفواتير المشتريات المسجلة بدون موظف.' : 'يعرض إحصائيات وتفاصيل فواتير المبيعات وفواتير المشتريات المسجلة باسم هذا الموظف.'),
        doc: doc,
        actions: [
          PopupMenuButton<int>(
            tooltip: 'الصندوق',
            icon: const Icon(Icons.currency_exchange),
            onSelected: (v) {
              boxId = v == 0 ? null : v;
              load();
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(value: 0, checked: boxId == null, child: const Text(_noBox)),
              for (final b in boxes) CheckedPopupMenuItem(value: b['_id'] as int, checked: boxId == b['_id'], child: Text('${b['name']}  (${boxCurrency(b)})')),
            ],
          ),
        ],
        body: Column(children: [
          Segments(const ['الإحصائيات', 'فواتير المبيعات', 'فواتير المشتريات'], tab, (i) => setState(() => tab = i)),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          Expanded(
            child: tab == 0
                ? StatGrid(invoiceStats(sales, buys))
                : InvoiceTabs(key: ValueKey(tab), kind: tab == 1 ? Kind.sale : Kind.buy, invoices: tab == 1 ? sales : buys, lines: tab == 1 ? saleLines : buyLines, onChanged: load),
          ),
        ]),
      );
}

/// Quantities sold per item, in base units, returns left out.
Future<List<Map<String, Object?>>> _soldItems(Kind k, List<String> where, List<Object?> args, bool most) async => (await Db.get()).rawQuery(
    'SELECT t.brandname AS name, MAX(t.product_id) AS pid, SUM((t.quantity + COALESCE(t.bonus, 0)) * COALESCE(t.unitQty, 1)) AS v FROM ${k.transTable} t JOIN ${k.invTable} i ON i._id = t.invoice_id '
    'WHERE (i.isArchived IS NULL OR i.isArchived = 0) AND i.returnedinvoice = 0 ${where.map((w) => 'AND $w').join(' ')} GROUP BY t.brandname ORDER BY v ${most ? 'DESC' : 'ASC'}',
    args);

Future<List<String>> _stores() async => ['كل المخازن', for (final r in await (await Db.get()).query('product_storage', orderBy: '_id')) '${r['name']}'];

class ItemSalesReport extends StatefulWidget {
  const ItemSalesReport({super.key});
  @override
  State<ItemSalesReport> createState() => _ItemSalesReportState();
}

class _ItemSalesReportState extends State<ItemSalesReport> {
  int tab = 0;
  DateTimeRange? range;
  String q = '';
  List<String> stores = ['كل المخازن'];
  String store = 'كل المخازن';
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    _stores().then((s) => mounted ? setState(() => stores = s) : null);
    load();
  }

  Future<void> load() async {
    final where = <String>[];
    final args = <Object?>[];
    inPeriod(where, args, range, 'i.time');
    if (q.isNotEmpty) {
      where.add('t.brandname LIKE ?');
      args.add('%$q%');
    }
    if (store != stores.first) {
      where.add('t.storageName = ?');
      args.add(store);
    }
    final List<Map<String, Object?>> r;
    if (tab == 2) {
      r = await (await Db.get()).rawQuery(
          'SELECT t.*, i.time AS itime, i.invoiceNum AS num FROM saleinvoicestrans t JOIN saleinvoices i ON i._id = t.invoice_id WHERE (i.isArchived IS NULL OR i.isArchived = 0) AND i.returnedinvoice = 0 ${where.map((w) => 'AND $w').join(' ')} ORDER BY i.time DESC',
          args);
    } else {
      r = await _soldItems(Kind.sale, where, args, tab == 0);
    }
    if (mounted) setState(() => rows = r);
  }

  static const _detailHead = ['التاريخ', 'الفاتورة', 'الصنف', 'السعر', 'الكمية', 'الإجمالي'];
  List<String> detail(Map<String, Object?> r) =>
      [dayOf(r['itime']), '${r['num']}', '${r['brandname']}', money(r['price'] as num), '${money(r['quantity'] as num)} ${r['unitName'] ?? ''}', money(r['total'] as num)];

  Future<void> open(int i) async {
    if (tab == 2) {
      final r = await (await Db.get()).query('saleinvoices', where: '_id = ?', whereArgs: [rows[i]['invoice_id']]);
      if (r.isEmpty || !mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: Kind.sale, invoice: r.first)));
      load();
    } else if (rows[i]['pid'] != null) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ItemMoveReport(productId: rows[i]['pid'] as int)));
    }
  }

  @override
  Widget build(BuildContext context) => ReportPage(
        title: 'مبيعات الأصناف',
        help: 'هذا التقرير يعرض كمية الأصناف التي تم بيعها في فواتير المبيعات وعند الضغط على صنف يتم الانتقال لتقرير بحركة الصنف',
        doc: () => ReportDoc('تقرير مبيعات الأصناف', sections: [
          tab == 2
              ? ReportSection(_detailHead, [for (final r in rows) detail(r)])
              : ReportSection(const ['اسم الصنف', 'الكمية المباعة'], [for (final r in rows) ['${r['name']}', money(r['v'] as num)]], title: tab == 0 ? 'الأكثر مبيعًا' : 'الأقل مبيعًا'),
        ]),
        body: Column(children: [
          Segments(const ['الأكثر مبيعًا', 'الأقل مبيعًا', 'تقرير تفصيلي'], tab, (i) {
            setState(() { tab = i; rows = []; });
            load();
          }),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          searchField('البحث بواسطة الصنف', (v) {
            q = v.trim();
            load();
          }),
          pickList(store, stores, (v) {
            setState(() => store = v);
            load();
          }),
          Expanded(
            child: tab == 2
                ? ReportTable(head: _detailHead, flex: const [2, 2, 3, 2, 2, 2], count: rows.length, cells: (i) => [for (final c in detail(rows[i])) Text(c, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10))], onTap: open)
                : ReportTable(head: const ['اسم الصنف', 'الكمية المباعة'], flex: const [3, 2], count: rows.length, cells: (i) => [Text('${rows[i]['name']}'), Text(money(rows[i]['v'] as num))], onTap: open),
          ),
        ]),
      );
}

class ItemMoveReport extends StatefulWidget {
  final int? productId;
  const ItemMoveReport({super.key, this.productId});
  @override
  State<ItemMoveReport> createState() => _ItemMoveReportState();
}

class _ItemMoveReportState extends State<ItemMoveReport> {
  int tab = 0;
  Map<String, Object?>? prod;
  DateTimeRange? range;
  List<String> stores = ['كل المخازن'];
  String store = 'كل المخازن';
  List<Map<String, Object?>> rows = [];
  double sales = 0, buys = 0, profit = 0, bought = 0, sold = 0;

  @override
  void initState() {
    super.initState();
    _stores().then((s) => mounted ? setState(() => stores = s) : null);
    if (widget.productId != null) {
      Db.get().then((d) async {
        final p = await d.query('products', where: '_id = ?', whereArgs: [widget.productId]);
        if (p.isNotEmpty) prod = p.first;
        load();
      });
    }
  }

  Future<void> load() async {
    if (prod == null) return;
    final d = await Db.get();
    final where = ['prodId = ?', _activeSql];
    final args = <Object?>[prod!['_id']];
    inPeriod(where, args, range);
    if (store != stores.first) {
      where.add('storageName = ?');
      args.add(store);
    }
    final r = await d.query('product_traffic', where: where.join(' AND '), whereArgs: args, orderBy: '_id DESC');
    double net(String col, String process) =>
        _sum(r.where((e) => e['process'] == process), col) - _sum(r.where((e) => e['process'] == 'مردود $process'), col);

    final pw = ['t.product_id = ?', '(i.isArchived IS NULL OR i.isArchived = 0)'];
    final pa = <Object?>[prod!['_id']];
    inPeriod(pw, pa, range, 'i.time');
    if (store != stores.first) {
      pw.add('t.storageName = ?');
      pa.add(store);
    }
    final gain = await d.rawQuery('SELECT SUM(CASE WHEN i.returnedinvoice = 1 THEN -t.profit ELSE t.profit END) x FROM saleinvoicestrans t JOIN saleinvoices i ON i._id = t.invoice_id WHERE ${pw.join(' AND ')}', pa);
    final cur = await d.query('products', where: '_id = ?', whereArgs: [prod!['_id']]);
    if (mounted) {
      setState(() {
        rows = r;
        prod = cur.firstOrNull ?? prod;
        sales = net('total', 'المبيعات');
        buys = net('total', 'المشتريات');
        sold = net('quantity', 'المبيعات');
        bought = net('quantity', 'المشتريات');
        profit = _num(gain.first['x']);
      });
    }
  }

  List<(String, String)> get stats {
    String v(double? x) => prod == null ? 'لا يوجد' : orNone(x);
    return [
      ('إجمالي المبيعات', v(sales)),
      ('إجمالي المشتريات', v(buys)),
      ('إجمالي أرباح المبيعات', v(profit)),
      ('الكمية المشتراة', v(bought)),
      ('الكمية المباعة', v(sold)),
      ('الكمية الحالية بالمخزن', v(_num(prod?['quantity']))),
    ];
  }

  static const _head = ['التاريخ', 'النوع الحساب', 'السعر', 'الكمية', 'الإجمالي'];
  String kindName(Map<String, Object?> r) {
    final p = '${r['process']}'.replaceAll('مردود المبيعات', 'مردود بيع').replaceAll('مردود المشتريات', 'مردود شراء');
    final short = p == 'المبيعات' ? 'بيع' : (p == 'المشتريات' ? 'شراء' : p);
    return [short, '${r['accountName'] ?? ''}', '${r['invoiceNum'] ?? ''}'].where((x) => x.isNotEmpty).join(' ');
  }

  List<String> row(Map<String, Object?> r) => [dayOf(r['time']), kindName(r), money(r['price'] as num?), money(r['quantity'] as num), money(r['total'] as num?)];

  Future<void> pick() async {
    final d = await Db.get();
    final all = await d.query('products', orderBy: 'name COLLATE NOCASE');
    if (!mounted) return;
    final p = await pickProduct(context, all);
    if (p != null) {
      setState(() => prod = p);
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = 'تقرير بحركة الصنف${prod == null ? '' : ' ${prod!['name']}'}';
    return ReportPage(
      title: title,
      help: 'هذا التقرير يعرض حركة الصنف المحدد، بناء على عمليات البيع والشراء. والتقرير التفصيلي لحركة الصنف يعرض حركة الصنف بشكل مفصّل عند أي عملية تمت على الصنف ويتم عرض نوع العملية مثلا بيع أو شراء والحساب الذي تمت العملية عليه متبوعًا برقم الفاتورة',
      doc: () => ReportDoc(title, stats: stats, sections: [ReportSection(_head, [for (final r in rows) row(r)])]),
      body: Column(children: [
        Segments(const ['تقرير بالأرباح', 'تقرير تفصيلي للصنف'], tab, (i) => setState(() => tab = i)),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: GradBtn(prod == null ? 'ابحث عن صنف' : '${prod!['name']}', icon: Icons.search, width: double.infinity, onTap: pick),
        ),
        pickList(store, stores, (v) {
          setState(() => store = v);
          load();
        }),
        Expanded(
          child: tab == 0
              ? StatGrid(stats)
              : ReportTable(
                  head: _head,
                  flex: const [2, 3, 2, 2, 2],
                  count: rows.length,
                  cells: (i) {
                    final c = row(rows[i]);
                    return [
                      Text(c[0], style: const TextStyle(fontSize: 10)),
                      Text(c[1], textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                      chip(c[2], rows[i]['isIn'] == 1 ? chipGreen : chipRed),
                      Text(c[3]),
                      Text(c[4]),
                    ];
                  },
                ),
        ),
      ]),
    );
  }
}

/// العملاء / الموردين الأكثر والأقل حركة.
class RankReport extends StatefulWidget {
  final bool client;
  const RankReport({super.key, required this.client});
  @override
  State<RankReport> createState() => _RankReportState();
}

class _RankReportState extends State<RankReport> {
  int tab = 0;
  DateTimeRange? range;
  String q = '';
  List<Map<String, Object?>> rows = [];

  Kind get kind => widget.client ? Kind.sale : Kind.buy;
  String get none => widget.client ? 'بدون عميل' : 'بدون مورد';
  String name(Map<String, Object?> r) => '${r['name']}'.isEmpty ? none : '${r['name']}';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final where = [_activeSql, 'returnedinvoice = 0', "COALESCE(name, '') LIKE ?"];
    final args = <Object?>['%$q%'];
    inPeriod(where, args, range);
    final r = await (await Db.get()).rawQuery(
        "SELECT COALESCE(name, '') AS name, COUNT(*) AS v FROM ${kind.invTable} WHERE ${where.join(' AND ')} GROUP BY 1 ORDER BY v ${tab == 0 ? 'DESC' : 'ASC'}", args);
    if (mounted) setState(() => rows = r);
  }

  @override
  Widget build(BuildContext context) {
    final many = widget.client ? 'العملاء' : 'الموردين';
    final head = [widget.client ? 'اسم العميل' : 'اسم المورد', 'عدد الفواتير'];
    final title = 'تقرير بحركة $many';
    return ReportPage(
      title: title,
      help: widget.client
          ? 'هذا التقرير يعرض العملاء الذين تم البيع لهم في فواتير المبيعات، وعدد الفواتير يمثّل عدد الفواتير لكل عميل وعند الضغط على عميل يتم الانتقال لتقرير تفصيلي بحركة العميل'
          : 'هذا التقرير يعرض الموردين الذين تم الشراء منهم في فواتير المشتريات، وعدد الفواتير يمثّل عدد الفواتير لكل مورد وعند الضغط على مورد يتم الانتقال لتقرير تفصيلي بحركة المورد',
      doc: () => ReportDoc(title, sections: [ReportSection(head, [for (final r in rows) [name(r), '${r['v']}']])]),
      body: Column(children: [
        Segments(['$many الأكثر حركة', '$many الأقل حركة'], tab, (i) {
          setState(() => tab = i);
          load();
        }),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        searchField('البحث بواسطة الاسم', (v) {
          q = v.trim();
          load();
        }),
        Expanded(
          child: ReportTable(
            head: head,
            flex: const [3, 2],
            count: rows.length,
            cells: (i) => [Text(name(rows[i])), chip('${rows[i]['v']}', chipGreen)],
            onTap: (i) => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyStatReport(client: widget.client, party: '${rows[i]['name']}'))),
          ),
        ),
      ]),
    );
  }
}

/// أرباح العميل / مشتريات المورد.
class PartyStatReport extends StatefulWidget {
  final bool client;
  /// '' means invoices without a customer / supplier.
  final String? party;
  const PartyStatReport({super.key, required this.client, this.party});
  @override
  State<PartyStatReport> createState() => _PartyStatReportState();
}

class _PartyStatReportState extends State<PartyStatReport> {
  String? party;
  List<String> names = [];
  DateTimeRange? range;
  int tab = 0;
  int order = 0;
  List<Map<String, Object?>> invoices = [], lines = [], items = [];

  Kind get kind => widget.client ? Kind.sale : Kind.buy;
  String get one => widget.client ? 'العميل' : 'المورد';
  String get partyName => party!.isEmpty ? 'بدون ${widget.client ? 'عميل' : 'مورد'}' : party!;

  @override
  void initState() {
    super.initState();
    party = widget.party;
    Db.get().then((d) async {
      final r = await d.query(kind.partyTable, orderBy: 'name');
      if (mounted) setState(() => names = [for (final x in r) '${x['name']}']);
    });
    load();
  }

  Future<void> load() async {
    if (party == null) return;
    final where = ["COALESCE(name, '') = ?"];
    final args = <Object?>[party];
    inPeriod(where, args, range);
    final a = await _invoices(kind, where, args);
    final b = await _lines(kind, where, args);
    final itemWhere = ["COALESCE(i.name, '') = ?"];
    final itemArgs = <Object?>[party];
    inPeriod(itemWhere, itemArgs, range, 'i.time');
    final c = await _soldItems(kind, itemWhere, itemArgs, order == 0);
    if (mounted) setState(() { invoices = a; lines = b; items = c; });
  }

  List<(String, String)> get stats {
    final all = invoiceStats(widget.client ? invoices : const [], widget.client ? const [] : invoices, sale: widget.client, buy: !widget.client);
    if (party == null) return [for (final s in all) (s.$1, 'لا يوجد')];
    if (widget.client) {
      const names = ['المبيعات نقدًا', 'المبيعات بالآجل', 'الأرباح من العميل', 'عدد الفواتير النقدية', 'عدد الفواتير الآجلة'];
      String v(String k) => all.firstWhere((s) => s.$1 == k).$2;
      final back = all.where((s) => s.$1 == 'مردود المبيعات');
      return [
        (names[0], v('المبيعات نقدًا')), (names[1], v('المبيعات بالآجل')), (names[2], v('إجمالي الأرباح')),
        (names[3], v('عدد فواتير المبيعات النقدية')), (names[4], v('عدد فواتير المبيعات الآجلة')), ...back,
      ];
    }
    double total(int type) => _sum(invoices.where((r) => !_isReturn(r) && r['type'] == type), 'total');
    int count(int type) => invoices.where((r) => !_isReturn(r) && r['type'] == type).length;
    return [
      ('المشتريات نقدًا', orNone(total(1))), ('المشتريات بالآجل', orNone(total(0))),
      ('عدد الفواتير النقدية', orNone(count(1))), ('عدد الفواتير الآجلة', orNone(count(0))),
      ...all.where((s) => s.$1 == 'مردود المشتريات'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final what = widget.client ? 'مبيعات' : 'مشتريات';
    final base = widget.client ? 'تقرير بأرباح العميل' : 'تقرير بالمشتريات من المورد';
    final title = party == null ? base : '${widget.client && tab > 0 ? 'تقرير بمبيعات العميل' : base} $partyName';
    final qty = widget.client ? 'الكمية المباعة' : 'الكمية المشتراة';
    return ReportPage(
      title: title,
      help: widget.client
          ? 'يعرض التقرير إحصائيات الأرباح والمبيعات للعميل المحدد، وفواتير المبيعات مع أصناف كل فاتورة، بالإضافة إلى ترتيب الأصناف من الأكثر مبيعًا أو الأقل مبيعًا خلال الفترة المحددة.'
          : 'يعرض التقرير إحصائيات المشتريات من المورد المحدد، وفواتير المشتريات مع أصناف كل فاتورة، بالإضافة إلى ترتيب الأصناف من الأكثر شراءً أو الأقل شراءً خلال الفترة المحددة.',
      doc: party == null
          ? null
          : () => ReportDoc(title, stats: stats, sections: [
                ReportSection(['اسم الصنف', qty], [for (final r in items) ['${r['name']}', money(r['v'] as num)]], title: 'أصناف ال$what'),
                ..._invoiceSections(kind, invoices, lines),
              ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Autocomplete<String>(
            initialValue: TextEditingValue(text: party == null ? '' : partyName),
            optionsBuilder: (v) => names.where((n) => n.contains(v.text.trim())),
            onSelected: (n) {
              setState(() => party = n);
              load();
            },
            fieldViewBuilder: (_, ctl, focus, __) => WField(c: ctl, focus: focus, hint: 'ابحث عن ${widget.client ? 'عميل' : 'مورد'}', fill: Colors.white, prefix: const Icon(Icons.search, color: Colors.black38, size: 18)),
            optionsViewBuilder: (_, choose, options) => Align(
              alignment: AlignmentDirectional.topStart,
              child: Material(
                color: Colors.white,
                elevation: 4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220, maxWidth: 320),
                  child: ListView(shrinkWrap: true, children: [for (final n in options) ListTile(dense: true, title: Text(n, style: const TextStyle(color: Colors.black87)), onTap: () => choose(n))]),
                ),
              ),
            ),
          ),
        ),
        Segments([widget.client ? 'تقرير بالأرباح' : 'تقرير بالمشتريات', 'فواتير ال$what', '$what الأصناف'], tab, (i) => setState(() => tab = i)),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Expanded(
          child: switch (tab) {
            0 => StatGrid(stats),
            1 => InvoiceTabs(kind: kind, invoices: invoices, lines: lines, onChanged: load),
            _ => Column(children: [
                Segments(widget.client ? const ['الأكثر مبيعًا', 'الأقل مبيعًا'] : const ['الأكثر شراءً', 'الأقل شراءً'], order, (i) {
                  setState(() => order = i);
                  load();
                }),
                Expanded(child: ReportTable(head: ['اسم الصنف', qty], flex: const [3, 2], count: items.length, cells: (i) => [Text('${items[i]['name']}'), Text(money(items[i]['v'] as num))])),
              ]),
          },
        ),
      ]),
    );
  }
}

class EmployeeRankReport extends StatefulWidget {
  const EmployeeRankReport({super.key});
  @override
  State<EmployeeRankReport> createState() => _EmployeeRankReportState();
}

class _EmployeeRankReportState extends State<EmployeeRankReport> {
  int tab = 0;
  DateTimeRange? range;
  String q = '';
  /// name, sales, sale returns, purchases, purchase returns
  List<(String, int, int, int, int)> rows = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final counts = <String, List<int>>{};
    for (final (n, k) in [Kind.sale, Kind.buy].indexed) {
      final where = [_activeSql];
      final args = <Object?>[];
      inPeriod(where, args, range);
      for (final r in await d.rawQuery("SELECT COALESCE(cashier, '') c, returnedinvoice ret, COUNT(*) v FROM ${k.invTable} WHERE ${where.join(' AND ')} GROUP BY 1, 2", args)) {
        final list = counts.putIfAbsent('${r['c']}', () => [0, 0, 0, 0]);
        list[n * 2 + (r['ret'] == 1 ? 1 : 0)] += r['v'] as int;
      }
    }
    final out = [
      for (final e in counts.entries)
        if ((e.key.isEmpty ? 'بدون موظف' : e.key).contains(q)) (e.key, e.value[0], e.value[1], e.value[2], e.value[3])
    ];
    int all((String, int, int, int, int) r) => r.$2 + r.$4;
    out.sort((a, b) => tab == 0 ? all(b).compareTo(all(a)) : all(a).compareTo(all(b)));
    if (mounted) setState(() => rows = out);
  }

  static const _head = ['اسم الموظف', 'فواتير المبيعات (المردود)', 'فواتير المشتريات (المردود)'];
  String name(String n) => n.isEmpty ? 'بدون موظف' : n;

  Widget counts(int n, int ret) => Wrap(spacing: 4, alignment: WrapAlignment.center, children: [chip('$n', chipGreen), if (ret > 0) chip('$ret', chipRed)]);

  @override
  Widget build(BuildContext context) => ReportPage(
        title: 'تقرير بحركة الموظفين',
        help: 'يعرض الموظفين وعدد فواتير المبيعات والمشتريات المسجلة لكل منهم، وعند الضغط على موظف تظهر إحصائياته وفواتيره.',
        doc: () => ReportDoc('تقرير بحركة الموظفين', sections: [
          ReportSection(_head, [for (final r in rows) [name(r.$1), '${r.$2} (${r.$3})', '${r.$4} (${r.$5})']])
        ]),
        body: Column(children: [
          Segments(const ['الموظفين الأكثر حركة', 'الموظفين الأقل حركة'], tab, (i) {
            setState(() => tab = i);
            load();
          }),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          searchField('البحث بواسطة الاسم', (v) {
            q = v.trim();
            load();
          }),
          Expanded(
            child: ReportTable(
              head: _head,
              flex: const [3, 2, 2],
              count: rows.length,
              cells: (i) => [Text(name(rows[i].$1)), counts(rows[i].$2, rows[i].$3), counts(rows[i].$4, rows[i].$5)],
              onTap: (i) => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicesReport(cashier: rows[i].$1))),
            ),
          ),
        ]),
      );
}

/// One voucher: party group 0 customers, 1 suppliers, 2 employees.
class _Voucher {
  final int group;
  final bool receipt;
  final String time, name, notes, currency;
  final Object? number;
  final double amount;
  /// خصم مكتسب: listed with the payments, left out of their totals.
  final bool discount;
  _Voucher(this.group, this.receipt, this.time, this.name, this.notes, this.currency, this.number, this.amount, {this.discount = false});
}

class VouchersReport extends StatefulWidget {
  const VouchersReport({super.key});
  @override
  State<VouchersReport> createState() => _VouchersReportState();
}

class _VouchersReportState extends State<VouchersReport> {
  int tab = 0;
  int side = 0; // 0 receipts, 1 payments
  DateTimeRange? range;
  String q = '';
  String currency = 'كل العملات';
  List<_Voucher> all = [];

  static const groups = ['العملاء', 'الموردين', 'الموظفين'];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final out = <_Voucher>[];
    for (final (g, k) in [Kind.sale, Kind.buy].indexed) {
      final where = ["t.process IN ('سند قبض', 'سند صرف', 'خصم مكتسب')", '(t.isArchived IS NULL OR t.isArchived = 0)'];
      final args = <Object?>[];
      inPeriod(where, args, range, 't.time');
      final r = await d.rawQuery(
          'SELECT t.*, p.name AS pname FROM ${k.ledgerTable} t LEFT JOIN ${k.partyTable} p ON p._id = t.${k.partyFk} WHERE ${where.join(' AND ')} ORDER BY t.time DESC', args);
      for (final e in r) {
        final c = '${e['currency'] ?? ''}';
        out.add(_Voucher(g, e['process'] == 'سند قبض', '${e['time']}', '${e['pname'] ?? ''}', '${e['notes'] ?? ''}', c.isEmpty ? Prefs.currency : c, e['billnum'], _num(e['onHim']) + _num(e['forHim']), discount: e['process'] == 'خصم مكتسب'));
      }
    }
    final where = ['(t.isArchived IS NULL OR t.isArchived = 0)', 't.money > 0'];
    final args = <Object?>[];
    inPeriod(where, args, range, 't.time');
    final r = await d.rawQuery('SELECT t.*, p.name AS pname FROM employeeTrans t LEFT JOIN employee p ON p._id = t.employeeId WHERE ${where.join(' AND ')} ORDER BY t.time DESC', args);
    for (final e in r) {
      out.add(_Voucher(2, false, '${e['time']}', '${e['pname'] ?? ''}', '${e['notes'] ?? ''}', Prefs.currency, null, _num(e['money'])));
    }
    if (mounted) setState(() => all = out);
  }

  /// Totals are kept apart per currency.
  String total(Iterable<_Voucher> list) {
    final by = <String, double>{};
    for (final v in list.where((v) => !v.discount)) {
      by[v.currency] = (by[v.currency] ?? 0) + v.amount;
    }
    return by.isEmpty ? 'لا يوجد' : by.entries.map((e) => '${money(e.value)} ${e.key}').join('\n');
  }

  List<(String, String)> get stats => [
        for (final (g, name) in groups.indexed)
          for (final receipt in [true, false]) ...[
            ('سند ${receipt ? 'قبض' : 'صرف'} $name', total(all.where((v) => v.group == g && v.receipt == receipt))),
            ('عدد سند ${receipt ? 'قبض' : 'صرف'} $name', orNone(all.where((v) => v.group == g && v.receipt == receipt && !v.discount).length)),
          ],
        ('الخصم المكتسب من الموردين', total([for (final v in all.where((v) => v.discount)) _Voucher(1, false, v.time, v.name, v.notes, v.currency, null, v.amount)])),
        ('عدد سندات الخصم المكتسب', orNone(all.where((v) => v.discount).length)),
      ];

  List<_Voucher> get rows => all
      .where((v) =>
          v.group == tab - 1 &&
          v.receipt == (side == 0) &&
          (currency == 'كل العملات' || v.currency == currency) &&
          '${v.name} ${v.number ?? ''} ${v.notes}'.contains(q))
      .toList();

  List<String> row(_Voucher v) => [dayOf(v.time), v.name, v.discount ? 'خصم مكتسب ${v.notes}' : v.notes, '${money(v.amount)} ${v.currency}'];
  List<String> get head => ['التاريخ', const ['العميل', 'المورد', 'الموظف'][tab == 0 ? 0 : tab - 1], 'البيان', 'المبلغ'];

  @override
  Widget build(BuildContext context) {
    final list = tab == 0 ? const <_Voucher>[] : rows;
    return ReportPage(
      title: 'تقرير السندات',
      help: 'يعرض التقرير إحصائيات سندات القبض والصرف للعملاء والموردين والموظفين خلال الفترة المحددة، وقائمة بسندات كل منهم. الخصم المكتسب من الموردين يظهر ضمن قائمة سندات الصرف ولا يدخل في إجماليها.',
      doc: () => tab == 0
          ? ReportDoc('تقرير السندات', stats: stats)
          : ReportDoc('سندات ${side == 0 ? 'قبض' : 'صرف'} ${groups[tab - 1]}', sections: [ReportSection(head, [for (final v in list) row(v)])], stats: [('الإجمالي', total(list))]),
      body: Column(children: [
        Segments(const ['الإحصائيات', 'العملاء', 'الموردين', 'الموظفين'], tab, (i) => setState(() => tab = i)),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        if (tab == 0)
          Expanded(child: StatGrid(stats))
        else ...[
          searchField('ابحث بالاسم/رقم السند/البيان', (v) => setState(() => q = v.trim())),
          pickList(currency, ['كل العملات', ...{for (final v in all) v.currency}], (v) => setState(() => currency = v)),
          Segments(const ['سند قبض', 'سند صرف'], side, (i) => setState(() => side = i)),
          Expanded(child: ReportTable(head: head, flex: const [2, 2, 3, 2], count: list.length, empty: 'لا توجد سندات', cells: (i) => [for (final c in row(list[i])) Text(c, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))])),
          Container(width: double.infinity, color: C.card, padding: const EdgeInsets.all(10), child: Text('الإجمالي : ${total(list)}', textAlign: TextAlign.center)),
        ],
      ]),
    );
  }
}

/// المبالغ المتبقية عند العملاء / للموردين.
class BalancesReport extends StatefulWidget {
  final Kind kind;
  const BalancesReport({super.key, required this.kind});
  @override
  State<BalancesReport> createState() => _BalancesReportState();
}

class _BalancesReportState extends State<BalancesReport> {
  String q = '';
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await (await Db.get()).query(widget.kind.partyTable,
        where: '$_activeSql AND ABS(COALESCE(totalremainOne, 0)) > 0.000001 AND name LIKE ?', whereArgs: ['%$q%'], orderBy: 'totalremainOne DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.kind == Kind.sale ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين';
    final head = [widget.kind == Kind.sale ? 'اسم العميل' : 'اسم المورد', 'الهاتف', 'المبلغ المتبقي'];
    final total = moneyC(_sum(rows, 'totalremainOne'));
    List<String> row(Map<String, Object?> r) => ['${r['name']}', '${r['phone'] ?? ''}', money(r['totalremainOne'] as num)];
    return ReportPage(
      title: title,
      doc: () => ReportDoc(title, stats: [('الإجمالي', total)], sections: [ReportSection(head, [for (final r in rows) row(r)])]),
      body: Column(children: [
        searchField('البحث بواسطة الاسم', (v) {
          q = v.trim();
          load();
        }),
        Expanded(child: ReportTable(head: head, flex: const [3, 2, 2], count: rows.length, cells: (i) => [for (final c in row(rows[i])) Text(c)])),
        Container(width: double.infinity, color: C.card, padding: const EdgeInsets.all(10), child: Text('الإجمالي : $total', textAlign: TextAlign.center)),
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
  String q = '';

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

  static const _head = ['التاريخ', 'الرقم', 'البيان', 'له', 'عليه'];
  List<String> row(Map<String, Object?> r) => [dayOf(r['dueDate']), '${r['num'] ?? ''}', '${r['cname'] ?? ''}', money(r['paid'] as num?), money(r['amount'] as num)];

  Future<void> pay(Map<String, Object?> r) async {
    final box = await defaultBoxId();
    if (box == null || r['client_id'] == null || !mounted) return;
    if (!await appDialog(context, 'تسديد القسط ${money(r['amount'] as num)}؟')) return;
    final d = await Db.get();
    await Svc.settle(Kind.sale, r['client_id'] as int, (r['amount'] as num).toDouble(), box, notes: 'تسديد قسط فاتورة ${r['num']}');
    await d.update('installments', {'isPaid': 1, 'paid': r['amount']}, where: '_id = ?', whereArgs: [r['_id']]);
    load();
  }

  @override
  Widget build(BuildContext context) {
    final list = rows.where((r) => '${r['cname'] ?? ''} ${r['num'] ?? ''}'.contains(q)).toList();
    final total = moneyC(_sum(list, 'amount'));
    return ReportPage(
      title: 'تقرير بالأقساط المتبقية عند العملاء',
      doc: () => ReportDoc('تقرير بالأقساط المتبقية عند العملاء', stats: [('إجمالي الأقساط المتبقية', total)], sections: [ReportSection(_head, [for (final r in list) row(r)])]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(8), child: Text('إجمالي الأقساط المتبقية: $total', style: const TextStyle(fontWeight: FontWeight.bold))),
        searchField('البحث بواسطة البيان-الاسم', (v) => setState(() => q = v.trim())),
        Expanded(
          child: ReportTable(
            head: _head,
            flex: const [2, 1, 3, 1, 1],
            count: list.length,
            empty: 'لا توجد أقساط متبقية',
            cells: (i) {
              final late = DateTime.parse('${list[i]['dueDate']}').isBefore(DateTime.now());
              return [for (final (n, c) in row(list[i]).indexed) Text(c, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: late && n == 4 ? Colors.red : null))];
            },
            onTap: (i) => pay(list[i]),
          ),
        ),
      ]),
    );
  }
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
