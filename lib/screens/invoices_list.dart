import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../services.dart';
import '../widgets.dart';

class InvoicesList extends StatefulWidget {
  final Kind kind;
  final bool returnsOnly;
  const InvoicesList({super.key, required this.kind, this.returnsOnly = false});
  @override
  State<InvoicesList> createState() => _InvoicesListState();
}

class _InvoicesListState extends State<InvoicesList> {
  List<Map<String, Object?>> rows = [];
  DateTimeRange range = DateTimeRange(start: DateTime.now().subtract(const Duration(days: 30)), end: DateTime.now());

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query(widget.kind.invTable,
        where: '(isArchived IS NULL OR isArchived = 0) AND time >= ? AND time < ?${widget.returnsOnly ? ' AND returnedinvoice = 1' : ''}',
        whereArgs: [range.start.toIso8601String(), range.end.add(const Duration(days: 1)).toIso8601String()],
        orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  Widget build(BuildContext context) {
    final sum = rows.fold<double>(0, (a, e) => a + ((e['returnedinvoice'] == 1 ? -1 : 1) * (e['total'] as num)).toDouble());
    return Scaffold(
      appBar: AppBar(title: Text(widget.returnsOnly ? 'مردود فواتير ${widget.kind == Kind.sale ? 'البيع' : 'الشراء'}' : 'فواتير ${widget.kind.title}'), actions: [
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
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text('${rows.length} فاتورة  •  الصافي ${moneyC(sum)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final r = rows[i];
              final ret = r['returnedinvoice'] == 1;
              final rest = (r['total'] as num) - (r['prepayment'] as num);
              return ListTile(
                leading: Icon(ret ? Icons.assignment_return : Icons.receipt_long, color: ret ? Colors.orange : null),
                title: Text('${ret ? 'مردود ' : ''}فاتورة ${r['invoiceNum']}  ${r['name'] ?? ''}'),
                subtitle: Text(fmtDate('${r['time']}')),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(money(r['total'] as num), style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (rest > 0.001) Text('متبقي ${money(rest)}', style: const TextStyle(color: Colors.red, fontSize: 11)),
                ]),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: widget.kind, invoice: r))),
              );
            },
          ),
        ),
      ]),
    );
  }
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
                subtitle: Text('${money(l['quantity'] as num)} × ${money(l['price'] as num)}'),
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
