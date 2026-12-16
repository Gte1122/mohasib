import 'package:share_plus/share_plus.dart';
import 'package:printing/printing.dart';
import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../open_file.dart';
import '../pdf_service.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import '../xlsx.dart';
import 'invoice_screen.dart';
import 'report_widgets.dart';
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
        Widget chip(String label, int? v) => Expanded(
              child: GestureDetector(
                onTap: () => set(() => type = v),
                child: Container(
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: type == v ? C.blue2 : Colors.transparent, border: Border.all(color: type == v ? Colors.white : C.blue2, width: type == v ? 2 : 1), borderRadius: BorderRadius.circular(22)),
                  child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 14)),
                ),
              ),
            );
        final what = type == null ? 'جميع الفواتير' : (type == 1 ? 'الفواتير النقدية' : 'الفواتير الآجلة');
        return AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text('احصائيات فواتير ${widget.kind.title}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
          content: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontSize: 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(what, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Row(children: [chip('الكل', null), chip('نقدا', 1), chip('آجل', 0)]),
              const SizedBox(height: 18),
              Text('عدد الفواتير : ${list.length}'),
              const SizedBox(height: 10),
              Text('الإجمالي : ${moneyC(net(list))}'),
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
    final yesterday = day(r['time']) == day(DateTime.now().subtract(const Duration(days: 1)).toIso8601String());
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
          if (today || yesterday) Align(alignment: AlignmentDirectional.centerStart, child: badge(today ? 'اليوم' : 'أمس')),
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

  /// "استعراض الفاتورة": PDF or Excel, invoice or dispatch order, A4 or receipt.
  Future<void> export(BuildContext context, int id, List<Map<String, Object?>> items) async {
    var excel = false, dispatch = false, roll = false;
    final returned = invoice['returnedinvoice'] == 1;
    final action = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: C.bg,
          insetPadding: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('استعراض الفاتورة', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Segments(const ['فاتورة', 'أمر صرف'], dispatch ? 1 : 0, (i) => set(() => dispatch = i == 1)),
                if (!excel) Segments(const ['A4', 'حراري'], roll ? 1 : 0, (i) => set(() => roll = i == 1)),
                const SizedBox(height: 8),
                ExportChoices(
                  excel: excel,
                  onExcel: (v) => set(() => excel = v),
                  label: '${dispatch ? 'أمر صرف' : 'فاتورة'} - ${excel ? 'إكسل' : (roll ? 'حراري' : 'A4')}',
                  onAction: (a) => Navigator.pop(c, a),
                ),
                const SizedBox(height: 10),
                GradBtn('تعديل الفاتورة', icon: Icons.edit, onTap: () => Navigator.pop(c, 'edit')),
              ]),
            ),
          ),
        ),
      ),
    );
    if (action == null) return;
    if (action == 'edit') {
      // editing cancels the old invoice, so it is guarded like deleting
      if (!context.mounted || !await guard(context, kind == Kind.sale ? 'lockSaleDelete' : 'lockBuyDelete') || !context.mounted) return;
      final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => InvoiceScreen(kind: kind, isReturn: returned, editing: invoice)));
      if (saved == true && context.mounted) Navigator.pop(context);
      return;
    }
    final name = '${dispatch ? 'order' : 'invoice'}_${invoice['invoiceNum']}';
    if (excel) {
      final bytes = xlsxBytes([
        [dispatch ? 'أمر صرف' : 'فاتورة ${kind.title}', '${invoice['invoiceNum']}'],
        [kind.partyLabel, '${invoice['name'] ?? ''}'],
        ['التاريخ', fmtDate('${invoice['time']}')],
        ['اسم الصنف', 'الكمية', 'الوحدة', if (!dispatch) 'سعر الوحدة', if (!dispatch) 'الإجمالي'],
        for (final l in items) ['${l['brandname']}', '${l['quantity']}', '${l['unitName'] ?? ''}', if (!dispatch) '${l['price']}', if (!dispatch) '${l['total']}'],
        if (!dispatch) ['الإجمالي', '${invoice['total']}'],
      ]);
      if (action == 'open') {
        await openWithApp(bytes, '$name.xlsx', xlsxMime);
      } else {
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: xlsxMime)], fileNameOverrides: ['$name.xlsx']));
      }
      return;
    }
    final bytes = await PdfService.invoice(kind, id, roll: roll, dispatch: dispatch);
    if (action == 'open') {
      await openWithApp(bytes, '$name.pdf', pdfMime);
    } else if (action == 'share') {
      await Printing.sharePdf(bytes: bytes, filename: '$name.pdf');
    } else {
      final files = <XFile>[];
      await for (final page in Printing.raster(bytes, dpi: 150)) {
        files.add(XFile.fromData(await page.toPng(), mimeType: 'image/png'));
      }
      await SharePlus.instance.share(ShareParams(files: files, fileNameOverrides: [for (var i = 0; i < files.length; i++) '${name}_${i + 1}.png']));
    }
  }

  Future<void> returnItem(BuildContext context, Map<String, Object?> l) async {
    final ok = await appDialog(context, 'إرجاع الصنف (${l['brandname']}) ؟',
        content: const Text('سيتم فتح فاتورة مردود جديدة بهذا الصنف، ولن يتم تعديل هذه الفاتورة. أدخل الكمية المرتجعة في شاشة المردود ثم أكمل الحفظ.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 13)),
        ok: 'متابعة');
    if (!ok || !context.mounted) return;
    final left = l['product_id'] == null ? null : await Svc.returnable(kind, invoice['_id'] as int, l['product_id'] as int);
    if (!context.mounted) return;
    if (left != null && left <= 1e-6) return fail(context, 'تم إرجاع كامل كمية هذا الصنف من الفاتورة');
    final line = Line(
      productId: l['product_id'] as int?,
      name: '${l['brandname']}',
      price: (l['price'] as num).toDouble(),
      unit: '${l['unitName'] ?? ''}',
      factor: ((l['unitQty'] as num?) ?? 1).toDouble(),
      barcode: l['prodBarcode'] as String?,
    )..maxBase = left;
    if (line.productId != null) {
      final p = await (await Db.get()).query('products', where: '_id = ?', whereArgs: [line.productId]);
      if (p.isNotEmpty) line.cost = (p.first['buyprice'] as num).toDouble() * line.factor;
    }
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(kind: kind, isReturn: true, initial: line, origInvoice: invoice['_id'] as int)));
  }

  @override
  Widget build(BuildContext context) {
    final id = invoice['_id'] as int;
    final ret = invoice['returnedinvoice'] == 1;
    return FutureBuilder<List<Map<String, Object?>>>(
      future: Db.get().then((d) => d.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [id])),
      builder: (_, s) {
        final items = s.data ?? [];
        Widget line(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Text(t, textAlign: TextAlign.center));
        return AppPage(
          title: 'تفاصيل ${ret ? 'مردود' : 'فاتورة'} ${kind == Kind.sale ? 'البيع' : 'الشراء'}',
          actions: [
            IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: () => PdfService.print(kind, id)),
            IconButton(tooltip: 'مشاركة', icon: const Icon(Icons.share), onPressed: () => export(context, id, items)),
            IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete), onPressed: () async {
              if (!await guard(context, kind == Kind.sale ? 'lockSaleDelete' : 'lockBuyDelete') || !context.mounted) return;
              if (!await confirm(context, 'حذف الفاتورة؟ ستعود الكميات ورصيد الصندوق والحساب كما كانت.')) return;
              try {
                await Svc.deleteInvoice(kind, id);
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) toast(context, '$e');
              }
            }),
          ],
          body: Column(children: [
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${ret ? 'مردود' : 'فاتورة'} ${invoice['type'] == 1 ? 'نقدا' : 'آجل'}', style: const TextStyle(fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                  decoration: BoxDecoration(color: C.field, borderRadius: BorderRadius.circular(8)),
                  child: Text('${invoice['invoiceNum']}', style: const TextStyle(color: Colors.black87)),
                ),
                Text(moneyC(invoice['total'] as num), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ),
            const SizedBox(height: 4),
            line('${kind.partyLabel}: ${invoice['name'] ?? '—'}  •  ${fmtDate('${invoice['time']}')}'),
            line('مدفوع: ${moneyC(invoice['prepayment'] as num)}'),
            if (((invoice['discount'] as num?) ?? 0) > 0) line('الخصم: ${moneyC(invoice['discount'] as num)}'),
            if (((invoice['tax'] as num?) ?? 0) > 0) line('الضريبة: ${moneyC(invoice['tax'] as num)}'),
            const SizedBox(height: 6),
            Expanded(
              child: ReportTable(
                head: const ['اسم الصنف', 'الكمية', 'سعر الوحدة', 'الإجمالي'],
                flex: const [2, 1, 1, 1],
                count: items.length,
                cells: (i) {
                  final l = items[i];
                  final bonus = (l['bonus'] as num?) ?? 0;
                  return [
                    Text('${l['brandname']}'),
                    Text('${money(l['quantity'] as num)}${bonus > 0 ? ' +${money(bonus)}' : ''} ${l['unitName'] ?? ''}'),
                    Text(money(l['price'] as num)),
                    Text(money(l['total'] as num)),
                  ];
                },
                onTap: ret ? null : (i) => returnItem(context, items[i]),
              ),
            ),
          ]),
        );
      },
    );
  }
}
