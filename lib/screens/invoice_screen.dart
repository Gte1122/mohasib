import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// New sale / purchase / return invoice.
class InvoiceScreen extends StatefulWidget {
  final Kind kind;
  final bool isReturn;
  const InvoiceScreen({super.key, required this.kind, this.isReturn = false});
  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  final lines = <Line>[];
  final discount = TextEditingController();
  final paid = TextEditingController();
  final notes = TextEditingController();
  Map<String, Object?>? party;
  List<Map<String, Object?>> boxes = [];
  int? boxId;
  bool paidTouched = false;
  bool saving = false;

  Kind get kind => widget.kind;
  double get taxPct => Prefs.taxEnabled ? Prefs.taxPercent : 0;
  InvoiceTotals get totals => InvoiceTotals.of(lines, num0(discount.text), taxPct);

  @override
  void initState() {
    super.initState();
    listBoxes().then((b) async {
      final def = await defaultBoxId();
      if (mounted) setState(() { boxes = b; boxId = def; });
    });
  }

  String get title => '${widget.isReturn ? 'مردود ' : ''}${kind == Kind.sale ? 'مبيعات' : 'مشتريات'}';

  void recalc() {
    if (!paidTouched) paid.text = totals.total == 0 ? '' : money(totals.total).replaceAll(',', '');
    setState(() {});
  }

  Future<void> addProduct() async {
    final d = await Db.get();
    final picked = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProductPicker(rows: () => d.query('products', orderBy: 'name COLLATE NOCASE')),
    );
    if (picked == null) return;
    final qty = TextEditingController(text: '1');
    final price = TextEditingController(
        text: money((kind == Kind.sale ? picked['price'] : picked['buyprice']) as num).replaceAll(',', ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${picked['name']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          field(qty, 'الكمية', number: true),
          field(price, 'السعر', number: true),
          if (kind == Kind.sale) Text('المتوفر: ${money(picked['quantity'] as num)}'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('إضافة')),
        ],
      ),
    );
    if (ok != true || num0(qty.text) <= 0) return;
    lines.add(Line(
      productId: picked['_id'] as int,
      name: '${picked['name']}',
      qty: num0(qty.text),
      price: num0(price.text),
      cost: (picked['buyprice'] as num).toDouble(),
      unit: '${picked['unit'] ?? ''}',
      barcode: picked['barcode'] as String?,
    ));
    recalc();
  }

  Future<void> pickParty() async {
    final d = await Db.get();
    final rows = await d.query(kind.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name COLLATE NOCASE');
    if (!mounted) return;
    final p = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      builder: (c) => ListView(children: [
        ListTile(title: Text('بدون ${kind.partyLabel} (نقدي)'), onTap: () => Navigator.pop(c, <String, Object?>{})),
        for (final r in rows) ListTile(title: Text('${r['name']}'), subtitle: Text('${r['phone'] ?? ''}'), onTap: () => Navigator.pop(c, r)),
      ]),
    );
    if (p != null) setState(() => party = p.isEmpty ? null : p);
  }

  Future<void> save() async {
    if (boxId == null) return toast(context, 'اختر الصندوق');
    setState(() => saving = true);
    try {
      final id = await Svc.saveInvoice(
        kind: kind,
        isReturn: widget.isReturn,
        partyId: party?['_id'] as int?,
        partyName: party?['name'] as String?,
        lines: lines,
        discount: num0(discount.text),
        taxPercent: taxPct,
        paid: num0(paid.text),
        boxId: boxId!,
        notes: notes.text,
        cashier: Prefs.cashier,
      );
      if (!mounted) return;
      final act = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('تم حفظ الفاتورة'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, 'close'), child: const Text('إغلاق')),
            TextButton(onPressed: () => Navigator.pop(c, 'share'), child: const Text('مشاركة PDF')),
            FilledButton(onPressed: () => Navigator.pop(c, 'print'), child: const Text('طباعة')),
          ],
        ),
      );
      if (act == 'share') await PdfService.share(kind, id);
      if (act == 'print') await PdfService.print(kind, id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, '$e');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = totals;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        ListTile(
          leading: const Icon(Icons.person),
          title: Text(party == null ? 'اختر ${kind.partyLabel} (اختياري للنقدي)' : '${party!['name']}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: pickParty,
        ),
        const Divider(height: 1),
        Expanded(
          child: lines.isEmpty
              ? const Center(child: Text('لم تتم إضافة أصناف'))
              : ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (_, i) {
                    final l = lines[i];
                    return Dismissible(
                      key: ObjectKey(l),
                      onDismissed: (_) {
                        lines.removeAt(i);
                        recalc();
                      },
                      background: Container(color: Colors.red),
                      child: ListTile(
                        title: Text(l.name),
                        subtitle: Text('${money(l.qty)} × ${money(l.price)}'),
                        trailing: Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest),
          child: Column(children: [
            Row(children: [
              Expanded(child: field(discount, 'خصم', number: true, onChanged: (_) => recalc())),
              const SizedBox(width: 8),
              Expanded(
                child: field(paid, 'المدفوع', number: true, onChanged: (_) {
                  paidTouched = true;
                  setState(() {});
                }),
              ),
            ]),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  value: boxId,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'الصندوق', border: OutlineInputBorder(), isDense: true),
                  items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
                  onChanged: (v) => setState(() => boxId = v),
                ),
              ),
            ]),
            const SizedBox(height: 6),
            if (taxPct > 0) Text('الضريبة ${money(taxPct)}%: ${moneyC(t.tax)}'),
            Text('الإجمالي: ${moneyC(t.total)}   •   المتبقي: ${moneyC((t.total - num0(paid.text)).clamp(0, double.infinity))}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Row(children: [
              OutlinedButton.icon(onPressed: addProduct, icon: const Icon(Icons.add), label: const Text('إضافة صنف')),
              const Spacer(),
              FilledButton.icon(
                onPressed: saving || lines.isEmpty ? null : save,
                icon: const Icon(Icons.check),
                label: const Text('إتمام العملية'),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _ProductPicker extends StatefulWidget {
  final Future<List<Map<String, Object?>>> Function() rows;
  const _ProductPicker({required this.rows});
  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  List<Map<String, Object?>> all = [];
  String q = '';
  @override
  void initState() {
    super.initState();
    widget.rows().then((r) => mounted ? setState(() => all = r) : null);
  }

  @override
  Widget build(BuildContext context) {
    final shown = all.where((p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'اسم الصنف أو الباركود', border: OutlineInputBorder(), isDense: true),
            onChanged: (v) => setState(() => q = v),
            onSubmitted: (v) {
              final m = all.where((p) => p['barcode'] == v.trim()).toList();
              if (m.length == 1) Navigator.pop(context, m.first);
            },
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: shown.length,
            itemBuilder: (_, i) => ListTile(
              title: Text('${shown[i]['name']}'),
              subtitle: Text('متوفر: ${money(shown[i]['quantity'] as num)}'),
              trailing: Text(money(shown[i]['price'] as num)),
              onTap: () => Navigator.pop(context, shown[i]),
            ),
          ),
        ),
      ]),
    );
  }
}
