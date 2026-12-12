import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../scanner.dart';
import '../ui.dart';
import '../widgets.dart';

class StoreMovesScreen extends StatefulWidget {
  const StoreMovesScreen({super.key});
  @override
  State<StoreMovesScreen> createState() => _StoreMovesScreenState();
}

class _StoreMovesScreenState extends State<StoreMovesScreen> {
  List<Map<String, Object?>> rows = [];
  DateTimeRange? range;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('store_moves',
        where: range == null ? null : 'time >= ? AND time < ?',
        whereArgs: range == null ? null : [range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()],
        orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  static const kinds = {'transfer': 'تحويل', 'supply': 'توريد', 'issue': 'صرف'};

  Future<void> start(String kind) async {
    final d = await Db.get();
    final stores = [for (final r in await d.query('product_storage', orderBy: '_id')) '${r['name']}'];
    String? a = stores.isEmpty ? null : stores.first, b = stores.length > 1 ? stores[1] : null;
    final notes = TextEditingController();
    var deduct = true;
    if (!mounted) return;
    Widget dd(String label, String? v, void Function(String?) on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.black87, fontSize: 12)),
          DropdownButtonFormField<String>(
            value: v,
            isDense: true,
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87, fontSize: 13),
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            hint: const Text('اختر مخزن', style: TextStyle(color: Colors.black54)),
            items: [for (final s in stores) DropdownMenuItem(value: s, child: Text(s))],
            onChanged: on,
          ),
        ]);
    final title = kind == 'transfer' ? 'تحويل الأصناف من مخزن إلى آخر' : kind == 'supply' ? 'توريد الأصناف إلى المخزن' : 'صرف الأصناف من المخزن';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 15)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            dd(kind == 'transfer' ? 'من المخزن :' : 'المخزن', a, (v) => set(() => a = v)),
            if (kind == 'transfer') ...[const SizedBox(height: 8), dd('إلى المخزن :', b, (v) => set(() => b = v))],
            const SizedBox(height: 8),
            WField(c: notes, hint: 'البيان'),
            if (kind == 'issue')
              CheckboxListTile(
                dense: true,
                title: const Text('خصم الكميات من المخزن', style: TextStyle(color: Colors.black87, fontSize: 13)),
                value: deduct,
                onChanged: (v) => set(() => deduct = v!),
              ),
          ]),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [GradBtn('رجوع', red: true, onTap: () => Navigator.pop(c, false)), GradBtn('تأكيد', onTap: () => Navigator.pop(c, true))],
        ),
      ),
    );
    if (ok != true || a == null || (kind == 'transfer' && (b == null || a == b))) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StockMoveScreen(kind: kind, title: title, from: kind == 'supply' ? null : a, to: kind == 'transfer' ? b : (kind == 'supply' ? a : null), notes: notes.text, deduct: deduct)),
    );
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'التحويلات المخزنية',
        fab: FloatingActionButton.small(
          backgroundColor: C.blue,
          child: const Icon(Icons.add, color: Colors.white),
          onPressed: () => showModalBottomSheet(
            context: context,
            backgroundColor: Colors.white,
            builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
              for (final e in kinds.entries)
                ListTile(
                  title: Text(e.key == 'transfer' ? 'تحويل الأصناف من مخزن إلى آخر' : e.key == 'supply' ? 'توريد الأصناف إلى المخزن' : 'صرف الأصناف من المخزن', style: const TextStyle(color: Colors.black87)),
                  onTap: () {
                    Navigator.pop(c);
                    start(e.key);
                  },
                ),
            ]),
          ),
        ),
        body: Column(children: [
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          const THead(['العملية', 'المخزن', 'التاريخ', 'البيان', 'الصنف', 'الكمية']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                return TRow([
                  Text(kinds['${r['kind']}'] ?? ''),
                  Text('${r['fromStore'] ?? ''}${r['fromStore'] != null && r['toStore'] != null ? ' ← ' : ''}${r['toStore'] ?? ''}', style: const TextStyle(fontSize: 11)),
                  Text(fmtDate('${r['time']}').substring(0, 10), style: const TextStyle(fontSize: 11)),
                  Text('${r['notes'] ?? ''}'),
                  Text('${r['prodName']}'),
                  Text(money(r['qty'] as num)),
                ], index: i);
              },
            ),
          ),
        ]),
      );
}

/// Pick items and quantities, then confirm the stock movement.
class StockMoveScreen extends StatefulWidget {
  final String kind, title;
  final String? from, to, notes;
  final bool deduct;
  const StockMoveScreen({super.key, required this.kind, required this.title, this.from, this.to, this.notes, this.deduct = true});
  @override
  State<StockMoveScreen> createState() => _StockMoveScreenState();
}

class _StockMoveScreenState extends State<StockMoveScreen> {
  final lines = <Line>[];

  Future<void> add() async {
    final d = await Db.get();
    final all = await d.query('products', where: 'isServProd IS NOT 1', orderBy: 'name COLLATE NOCASE');
    if (!mounted) return;
    final p = await pickProduct(context, all);
    if (p == null) return;
    final q = TextEditingController(text: '1');
    final ok = await appDialog(context, '${p['name']}', content: WField(c: q, label: 'الكمية', number: true), ok: 'إضافة');
    if (!ok || num0(q.text) <= 0) return;
    setState(() => lines.add(Line(productId: p['_id'] as int, name: '${p['name']}', qty: num0(q.text), price: 0)));
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        body: Column(children: [
          const THead(['الصنف', 'الكمية']),
          Expanded(
            child: ListView.builder(
              itemCount: lines.length,
              itemBuilder: (_, i) => Dismissible(
                key: ObjectKey(lines[i]),
                onDismissed: (_) => setState(() => lines.removeAt(i)),
                child: TRow([Text(lines[i].name), Text(money(lines[i].qty))], index: i),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              GradBtn('إضافة صنف', icon: Icons.add, onTap: add),
              const Spacer(),
              GradBtn('إتمام العملية', onTap: lines.isEmpty
                  ? null
                  : () async {
                      if (!await appDialog(context, 'اتمام العملية')) return;
                      try {
                        await Svc.storeMove(widget.kind, widget.from, widget.to, widget.notes, lines, deduct: widget.deduct);
                        if (mounted) Navigator.pop(context);
                      } catch (e) {
                        if (mounted) toast(context, '$e');
                      }
                    }),
            ]),
          ),
        ]),
      );
}

Future<Map<String, Object?>?> pickProduct(BuildContext context, List<Map<String, Object?>> all) {
  String q = '';
  final sc = TextEditingController();
  return showModalBottomSheet<Map<String, Object?>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        final shown = all.where((p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(q.toLowerCase())).toList();
        return SizedBox(
          height: MediaQuery.of(c).size.height * .8,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(8), child: WField(c: sc, hint: 'ابحث عن صنف أو باركود', prefix: const Icon(Icons.search, color: Colors.black38), suffix: ScanButton(color: Colors.black87, onCode: (v) => set(() { sc.text = v; q = v; })), onChanged: (v) => set(() => q = v))),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => TRow([Text('${shown[i]['name']}'), Text(money(shown[i]['quantity'] as num)), Text(money(shown[i]['price'] as num))], index: i, onTap: () => Navigator.pop(c, shown[i])),
              ),
            ),
          ]),
        );
      },
    ),
  );
}
