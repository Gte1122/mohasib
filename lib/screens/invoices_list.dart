import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../pdf_service.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// Saved invoices of one side (sales or purchases).
class InvoicesList extends StatefulWidget {
  final Kind kind;
  final bool returnsOnly;
  const InvoicesList({super.key, required this.kind, this.returnsOnly = false});
  @override
  State<InvoicesList> createState() => _InvoicesListState();
}

class _InvoicesListState extends State<InvoicesList> {
  List<Map<String, Object?>> rows = [];
  List<Map<String, Object?>> boxes = [];
  DateTimeRange? range;
  int? boxId; // null = all boxes
  String q = '';

  bool get sale => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) {
      if (mounted) setState(() => boxes = b);
    });
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final where = ['(isArchived IS NULL OR isArchived = 0)'];
    final args = <Object?>[];
    if (widget.returnsOnly) where.add('returnedinvoice = 1');
    if (range != null) {
      where.add('time >= ? AND time < ?');
      args.addAll([range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()]);
    }
    if (boxId != null) {
      where.add('boxId = ?');
      args.add(boxId);
    }
    if (q.isNotEmpty) {
      where.add('(CAST(invoiceNum AS TEXT) = ? OR _id IN (SELECT invoice_id FROM ${widget.kind.transTable} WHERE brandname LIKE ?))');
      args.addAll([q, '%$q%']);
    }
    final r = await d.query(widget.kind.invTable, where: where.join(' AND '), whereArgs: args, orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  String get title {
    if (widget.returnsOnly) return 'مردود فواتير ${sale ? 'البيع' : 'الشراء'}';
    final box = boxes.where((b) => b['_id'] == boxId).firstOrNull;
    return 'فواتير ${box == null ? widget.kind.title : box['name']}';
  }

  double net(Iterable<Map<String, Object?>> list) =>
      list.fold<double>(0, (a, e) => a + (e['returnedinvoice'] == 1 ? -1 : 1) * (e['total'] as num).toDouble());

  String day(Object? iso) {
    final d = DateTime.tryParse('$iso');
    return d == null ? '' : '${d.day}-${d.month}-${d.year}';
  }

  void pdfMenu() {
    Future<void> make({required bool preview, bool image = false}) => PdfService.report(
          'تقرير $title',
          ['الإجمالي', sale ? 'تاريخ البيع' : 'تاريخ الشراء', 'رقم الفاتورة', 'اسم ${widget.kind.partyLabel}'],
          [for (final r in rows) [money(r['total'] as num), day(r['time']), '${r['invoiceNum']}', '${r['name'] ?? ''}']],
          preview: preview,
          image: image,
        );
    menuDialog(context, 'طباعة تقرير بالفواتير', [
      ('استعراض التقرير PDF', () => make(preview: true)),
      ('مشاركة التقرير PDF', () => make(preview: false)),
      ('مشاركة التقرير كصورة', () => make(preview: false, image: true)),
    ]);
  }

  void pickBox() => menuDialog(context, 'اختر الصندوق', [
        for (final (id, name) in [(null, 'جميع الصناديق'), for (final b in boxes) (b['_id'] as int?, '${b['name']}')])
          (name, () {
            boxId = id;
            load();
          }),
      ]);

  void stats() {
    int? type; // null = all, 1 = cash, 0 = credit
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (c, set) {
        final list = rows.where((r) => type == null || r['type'] == type).toList();
        Widget radio(String label, int? v) => InkWell(
              onTap: () => set(() => type = v),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(type == v ? Icons.radio_button_checked : Icons.radio_button_off, color: type == v ? C.blue2 : Colors.black45, size: 20),
                const SizedBox(width: 4),
                Text(label),
              ]),
            );
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text('احصائيات فواتير ${widget.kind.title}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 15)),
          content: DefaultTextStyle(
            style: const TextStyle(color: Colors.black87, fontSize: 13),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [radio('الكل', null), radio('نقدًا', 1), radio('آجل', 0)]),
              const SizedBox(height: 14),
              Text('عدد الفواتير : ${list.length}'),
              const SizedBox(height: 8),
              Text('الإجمالي: ${moneyC(net(list))}'),
            ]),
          ),
        );
      }),
    );
  }

  Widget badge(String t, {Color color = Colors.black87}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        decoration: BoxDecoration(color: C.hl, borderRadius: BorderRadius.circular(10)),
        child: Text(t, style: TextStyle(color: color, fontSize: 11)),
      );

  Widget card(Map<String, Object?> r) {
    final ret = r['returnedinvoice'] == 1;
    final today = day(r['time']) == day(DateTime.now().toIso8601String());
    Widget cell(String t) => Expanded(child: Text(t, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 12)));
    return InkWell(
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: widget.kind, invoice: r)));
        load();
      },
      child: Container(
        margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.hl, borderRadius: BorderRadius.circular(8)),
        child: Column(children: [
          if (today) Align(alignment: AlignmentDirectional.centerStart, child: badge('اليوم')),
          Row(children: [cell(money(r['total'] as num)), cell(day(r['time'])), cell('${r['invoiceNum']}'), cell('${r['name'] ?? ''}')]),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            badge('${ret ? 'مردود ' : ''}${r['type'] == 1 ? 'نقدا' : 'آجل'}', color: ret ? Colors.deepOrange : Colors.black87),
            if (sale && !ret) badge(money((r['profit'] as num?) ?? 0), color: Colors.green.shade800),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: title,
        actions: [
          IconButton(icon: const Icon(Icons.filter_alt), onPressed: pickBox),
          IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: pdfMenu),
        ],
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: WField(hint: 'اسم الصنف أو رقم الفاتورة', center: true, onChanged: (v) {
              q = v.trim();
              load();
            }),
          ),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          THead(['الإجمالي', sale ? 'تاريخ البيع' : 'تاريخ الشراء', 'رقم الفاتورة', 'اسم ${sale ? 'العميل' : 'المورد'}']),
          Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => card(rows[i]))),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Align(alignment: AlignmentDirectional.centerEnd, child: GradBtn('احصائيات', onTap: stats)),
          ),
        ]),
      );
}

class InvoiceDetail extends StatelessWidget {
  final Kind kind;
  final Map<String, Object?> invoice;
  const InvoiceDetail({super.key, required this.kind, required this.invoice});

  @override
  Widget build(BuildContext context) {
    final id = invoice['_id'] as int;
    return Scaffold(
      appBar: AppBar(title: Text('فاتورة ${invoice['invoiceNum']}'), actions: [
        IconButton(icon: const Icon(Icons.share), onPressed: () => PdfService.share(kind, id)),
        IconButton(icon: const Icon(Icons.print), onPressed: () => PdfService.print(kind, id)),
        IconButton(icon: const Icon(Icons.delete), onPressed: () async {
          if (!await guard(context, kind == Kind.sale ? 'lockSaleDelete' : 'lockBuyDelete') || !context.mounted) return;
          if (!await confirm(context, 'حذف الفاتورة؟ ستعود الكميات ورصيد الصندوق والحساب كما كانت.')) return;
          try {
            await Svc.deleteInvoice(kind, id);
            if (context.mounted) Navigator.pop(context);
          } catch (e) {
            if (context.mounted) toast(context, '$e');
          }
        }),
      ]),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: Db.get().then((d) => d.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [id])),
        builder: (_, s) {
          final items = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(12), children: [
            Text('${kind.partyLabel}: ${invoice['name'] ?? '—'}'),
            Text('التاريخ: ${fmtDate('${invoice['time']}')}'),
            const Divider(),
            for (final l in items)
              ListTile(
                dense: true,
                title: Text('${l['brandname']}'),
                subtitle: Text('${money(l['quantity'] as num)} ${l['unitName'] ?? ''} × ${money(l['price'] as num)}${((l['bonus'] as num?) ?? 0) > 0 ? '  + بونص ${money(l['bonus'] as num)}' : ''}'),
                trailing: Text(money(l['total'] as num)),
              ),
            const Divider(),
            if (((invoice['discount'] as num?) ?? 0) > 0) Text('الخصم: ${moneyC(invoice['discount'] as num)}'),
            if (((invoice['tax'] as num?) ?? 0) > 0) Text('الضريبة: ${moneyC(invoice['tax'] as num)}'),
            Text('الإجمالي: ${moneyC(invoice['total'] as num)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('المدفوع: ${moneyC(invoice['prepayment'] as num)}'),
          ]);
        },
      ),
    );
  }
}
