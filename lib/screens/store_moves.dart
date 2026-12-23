import 'dart:io';
import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../scanner.dart';
import '../sound_service.dart';
import '../ui.dart';
import '../widgets.dart';
import 'product_screens.dart';
import 'report_widgets.dart';

const moveKinds = {'issue': 'صرف مخزني', 'supply': 'توريد مخزني', 'damage': 'إتلاف الأصناف', 'transfer': 'تحويل مخزني'};

Color _kindColor(String k) => k == 'supply' ? C.green : (k == 'transfer' ? C.blue2 : C.red);

String _storeText(Map<String, Object?> r) {
  final from = r['fromStore'], to = r['toStore'];
  if (from != null && to != null) return 'من $from إلى $to';
  return from != null ? 'من $from' : (to == null ? '' : 'إلى $to');
}

/// "العمليات المخزنية": one card per operation.
class StoreMovesScreen extends StatefulWidget {
  const StoreMovesScreen({super.key});
  @override
  State<StoreMovesScreen> createState() => _StoreMovesScreenState();
}

class _StoreMovesScreenState extends State<StoreMovesScreen> {
  List<List<Map<String, Object?>>> ops = [];
  DateTimeRange? range;
  String q = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final where = <String>[];
    final args = <Object?>[];
    inPeriod(where, args, range);
    final r = await d.query('store_moves', where: where.isEmpty ? null : where.join(' AND '), whereArgs: args, orderBy: '_id DESC');
    final groups = <Object, List<Map<String, Object?>>>{};
    for (final x in r) {
      // rows saved before operations were numbered stand alone
      (groups[x['opNo'] ?? 'row${x['_id']}'] ??= []).add(x);
    }
    if (mounted) setState(() => ops = groups.values.toList());
  }

  bool matches(List<Map<String, Object?>> op) {
    final r = op.first;
    return '${r['notes'] ?? ''} ${r['opNo'] ?? ''} ${moveKinds[r['kind']] ?? ''} ${op.map((e) => e['prodName']).join(' ')}'.contains(q);
  }

  Future<void> start(String kind) async {
    final d = await Db.get();
    final stores = [for (final r in await d.query('product_storage', orderBy: '_id')) '${r['name']}'];
    final transfer = kind == 'transfer';
    final choose = transfer || (kind != 'damage' && Prefs.b('multiStore') && stores.length > 1);
    String? a = transfer && stores.isNotEmpty ? stores.first : null, b = transfer && stores.length > 1 ? stores[1] : null;
    final notes = TextEditingController();
    var deduct = true;
    if (!mounted) return;
    final title = switch (kind) {
      'supply' => 'توريد الأصناف إلى المخزن',
      'issue' => 'صرف الأصناف من المخزن',
      'damage' => 'إتلاف الأصناف',
      _ => 'تحويل الأصناف من مخزن إلى آخر',
    };
    Widget label(String t) => Padding(padding: const EdgeInsets.only(bottom: 4, top: 8), child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16)),
          content: SizedBox(
            width: 320,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (choose) ...[
                label(transfer || kind == 'issue' ? 'من المخزن :' : 'إلى المخزن :'),
                PillDrop(value: a, items: stores, hint: transfer ? 'اختر مخزن' : 'مخزن كل صنف', onChanged: (v) => set(() => a = v)),
              ],
              if (transfer) ...[
                label('إلى المخزن :'),
                PillDrop(value: b, items: stores, hint: 'اختر مخزن', onChanged: (v) => set(() => b = v)),
              ],
              const SizedBox(height: 10),
              WField(c: notes, center: true, hint: kind == 'damage' ? 'سبب الإتلاف/البيان' : 'البيان'),
              if (kind == 'issue') ...[
                const SizedBox(height: 10),
                GradBtn('خصم الكميات من المخزن', outlined: true, on: deduct, icon: deduct ? Icons.check_box : Icons.check_box_outline_blank, onTap: () => set(() => deduct = !deduct)),
              ],
            ]),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [GradBtn('رجوع', red: true, width: 100, onTap: () => Navigator.pop(c, false)), GradBtn('تأكيد', width: 100, onTap: () => Navigator.pop(c, true))],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (transfer && (a == null || b == null || a == b)) return fail(context, 'اختر مخزنين مختلفين');
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StockMoveScreen(kind: kind, from: kind == 'supply' ? null : a, to: transfer ? b : (kind == 'supply' ? a : null), notes: notes.text.trim(), deduct: deduct)),
    );
    load();
  }

  Future<void> menu() async {
    final kind = await showDialog<String>(
      context: context,
      builder: (c) => Align(
        alignment: AlignmentDirectional.bottomEnd,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 86),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (k, icon) in [
              ('issue', Icons.outbox),
              ('supply', Icons.move_to_inbox),
              ('damage', Icons.delete_forever),
              if (Prefs.b('multiStore')) ('transfer', Icons.swap_horiz),
            ])
              Padding(padding: const EdgeInsets.only(bottom: 10), child: Material(color: Colors.transparent, child: GradBtn(moveKinds[k]!, icon: icon, width: 190, height: 44, onTap: () => Navigator.pop(c, k)))),
          ]),
        ),
      ),
    );
    if (kind != null) start(kind);
  }

  Widget card(List<Map<String, Object?>> op, int i) {
    final r = op.first;
    final kind = '${r['kind']}';
    const dark = TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold);
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MoveDetail(op))),
      child: Container(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(color: i.isEven ? C.hl : Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Column(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: _kindColor(kind), borderRadius: BorderRadius.circular(10)),
                child: Text(moveKinds[kind] ?? kind, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              ),
              if (r['opNo'] != null) Text('${r['opNo']}', style: dark),
            ]),
          ),
          Expanded(child: Text(_storeText(r), textAlign: TextAlign.center, style: dark)),
          Expanded(
            child: Column(children: [
              Text(dayOf(r['time']), style: dark),
              Text(ago('${r['time']}'), style: const TextStyle(color: Colors.black54, fontSize: 11)),
            ]),
          ),
          Expanded(child: Text('${r['notes'] ?? ''}', textAlign: TextAlign.center, style: dark)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = [for (final o in ops) if (matches(o)) o];
    return AppPage(
      title: 'العمليات المخزنية',
      fab: FloatingActionButton(backgroundColor: C.blue2, onPressed: menu, child: const Icon(Icons.swap_vert, color: Colors.white)),
      body: Column(children: [
        searchField('البحث بالبيان/الرقم/العملية', (v) => setState(() => q = v)),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        const THead(['العملية', 'المخزن', 'التاريخ', 'البيان']),
        const SizedBox(height: 8),
        Expanded(
          child: shown.isEmpty
              ? const Center(child: Text('لا توجد عمليات مخزنية', style: TextStyle(color: Colors.white70)))
              : ListView.builder(itemCount: shown.length, itemBuilder: (_, i) => card(shown[i], i)),
        ),
      ]),
    );
  }
}

/// The items of one saved operation, with printing.
class MoveDetail extends StatelessWidget {
  final List<Map<String, Object?>> op;
  const MoveDetail(this.op, {super.key});
  @override
  Widget build(BuildContext context) {
    final r = op.first;
    final title = '${moveKinds[r['kind']] ?? ''} ${r['notes'] ?? ''}'.trim();
    final lines = op.reversed.toList();
    return ReportPage(
      title: title,
      doc: () => ReportDoc(title, stats: [('التاريخ', dayOf(r['time']))], sections: [
        ReportSection(['الصنف', 'الكمية'], [for (final l in lines) ['${l['prodName']}', money(l['qty'] as num)]]),
      ]),
      body: ReportTable(head: const ['الصنف', 'الكمية'], count: lines.length, cells: (i) => [Text('${lines[i]['prodName']}'), Text(money(lines[i]['qty'] as num))]),
    );
  }
}

/// Collects the items of one operation; "+" at the top saves it.
class StockMoveScreen extends StatefulWidget {
  final String kind;
  final String? from, to, notes;
  final bool deduct;
  const StockMoveScreen({super.key, required this.kind, this.from, this.to, this.notes, this.deduct = true});
  @override
  State<StockMoveScreen> createState() => _StockMoveScreenState();
}

class _StockMoveScreenState extends State<StockMoveScreen> {
  final lines = <Line>[];
  final search = TextEditingController();
  List<Map<String, Object?>> products = [];
  Map<int, double> inStore = {};
  DateTime? lastBack;
  bool leave = false;

  bool get damage => widget.kind == 'damage';
  bool get supply => widget.kind == 'supply';
  /// Whether the operation takes stock out, so it cannot exceed what is there.
  bool get takes => widget.kind == 'transfer' || damage || (widget.kind == 'issue' && widget.deduct);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('products', where: 'isServProd IS NOT 1', orderBy: 'name COLLATE NOCASE');
    final st = widget.kind == 'transfer' ? await d.query('product_stock', where: 'storage = ?', whereArgs: [widget.from]) : const <Map<String, Object?>>[];
    if (!mounted) return;
    setState(() {
      products = r;
      inStore = {for (final x in st) x['prodId'] as int: (x['qty'] as num).toDouble()};
    });
  }

  double available(Map<String, Object?> p) => widget.kind == 'transfer' ? (inStore[p['_id']] ?? 0) : (p['quantity'] as num).toDouble();

  Map<String, Object?> productOf(Line l) => products.firstWhere((p) => p['_id'] == l.productId);

  double qtyIn(Map<String, Object?> p) => lines.where((l) => l.productId == p['_id']).fold(0.0, (a, l) => a + l.qty);

  double get cost => lines.fold(0, (a, l) => a + l.qty * l.price);

  /// Sets the quantity of a product in the list; zero removes it.
  bool setQty(Map<String, Object?> p, double qty) {
    if (takes && qty > available(p) + 1e-6) {
      fail(context, available(p) <= 0 ? 'لا يمكن إضافة الصنف بسبب نفاد الكمية' : 'الكمية بالمخزن لا تكفي');
      return false;
    }
    if (qty > qtyIn(p)) SoundService.scan(); // the same add sound as the invoices
    final i = lines.indexWhere((l) => l.productId == p['_id']);
    setState(() {
      if (qty <= 0) {
        if (i >= 0) lines.removeAt(i);
      } else if (i >= 0) {
        lines[i].qty = qty;
      } else {
        lines.add(Line(productId: p['_id'] as int, name: '${p['name']}', qty: qty, price: (p['buyprice'] as num?)?.toDouble() ?? 0));
      }
    });
    return true;
  }

  void addOne(Map<String, Object?> p) {
    search.clear();
    setQty(p, qtyIn(p) + 1);
    setState(() {});
  }

  Future<void> edit(Line l) async {
    final p = productOf(l);
    final t = TextEditingController(text: money(l.qty).replaceAll(',', ''));
    final action = await showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        void step(double by) => set(() => t.text = money((num0(t.text) + by).clamp(1, double.infinity)).replaceAll(',', ''));
        return AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text('تعديل بيانات الصنف ${l.name}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
          content: SizedBox(
            width: 320,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${money(available(p))} متوفر بالمخزن', style: const TextStyle(color: C.red, fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const Text('الكمية', style: TextStyle(color: Colors.white, fontSize: 13)),
              const SizedBox(height: 4),
              Row(children: [
                IconButton.filledTonal(onPressed: () => step(1), icon: const Icon(Icons.add)),
                Expanded(child: WField(c: t, number: true, center: true, onChanged: (_) => set(() {}))),
                IconButton.filledTonal(onPressed: () => step(-1), icon: const Icon(Icons.remove)),
              ]),
              if (damage) ...[
                const SizedBox(height: 10),
                Text('سعر الشراء: ${money(l.price)}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                Text('إجمالي التكلفة: ${money(l.price * num0(t.text))}', style: const TextStyle(color: C.teal, fontSize: 13, fontWeight: FontWeight.bold)),
              ],
            ]),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            GradBtn('حذف', red: true, width: 100, onTap: () => Navigator.pop(c, 'remove')),
            GradBtn('حفظ', width: 100, onTap: () => Navigator.pop(c, 'save')),
          ],
        );
      }),
    );
    if (!mounted) return;
    if (action == 'remove') setState(() => lines.remove(l));
    if (action == 'save' && num0(t.text) > 0) setQty(p, num0(t.text));
  }

  /// Picture grid with a − / + counter on every product.
  Future<void> picker() async {
    final d = await Db.get();
    final cats = [for (final r in await d.query('product_category', orderBy: '_id')) '${r['name']}'];
    if (!mounted) return;
    String? cat;
    var q = '';
    final name = damage ? 'للإتلاف' : (supply ? 'للتوريد' : (widget.kind == 'issue' ? 'للصرف' : 'للتحويل'));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF2F5F8),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final shown = products.where((p) => (cat == null || p['category'] == cat) && '${p['name']}'.toLowerCase().contains(q.toLowerCase())).toList();
        return SizedBox(
          height: MediaQuery.of(c).size.height * .86,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Text('اختر صنف $name', style: const TextStyle(color: Colors.black87, fontSize: 16, fontWeight: FontWeight.bold)),
              Text('${shown.length} صنف', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 8),
              WField(hint: 'ابحث عن صنف', center: true, fill: Colors.white, onChanged: (v) => set(() => q = v)),
              if (cats.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final x in cats)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                        child: ChoiceChip(
                          label: Text(x, style: const TextStyle(color: Colors.black87, fontSize: 12)),
                          selected: cat == x,
                          backgroundColor: Colors.white,
                          selectedColor: C.hl,
                          onSelected: (on) => set(() => cat = on ? x : null),
                        ),
                      ),
                  ]),
                ),
              const SizedBox(height: 6),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, childAspectRatio: .66, crossAxisSpacing: 8, mainAxisSpacing: 8),
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final p = shown[i];
                    final img = '${p['image'] ?? ''}';
                    final n = qtyIn(p);
                    Widget button(IconData icon, double to) => InkWell(
                          onTap: () {
                            setQty(p, to);
                            set(() {});
                          },
                          child: Padding(padding: const EdgeInsets.all(4), child: Icon(icon, size: 22, color: C.blue)),
                        );
                    return Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: n > 0 ? C.blue2 : Colors.black12)),
                      child: Column(children: [
                        Expanded(child: img.isNotEmpty && File(img).existsSync() ? Image.file(File(img), fit: BoxFit.contain, cacheWidth: 200) : const Icon(Icons.inventory_2_outlined, size: 44, color: C.blue2)),
                        Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.bold)),
                        Text(available(p) <= 0 ? 'نفد' : money(p['buyprice'] as num), style: TextStyle(color: available(p) <= 0 ? C.red : C.blue, fontSize: 11)),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          button(Icons.add_circle, n + 1),
                          Text(money(n), style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                          button(Icons.remove_circle, n - 1),
                        ]),
                      ]),
                    );
                  },
                ),
              ),
              if (damage) Padding(padding: const EdgeInsets.all(6), child: Text('تكلفة الأصناف التالفة · ${lines.length} صنف / ${money(cost)}', style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold, fontSize: 13))),
              GradBtn('تم', width: double.infinity, height: 44, onTap: () => Navigator.pop(c)),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> confirmSave() async {
    if (lines.isEmpty) return fail(context, 'أضف صنفًا واحدًا على الأقل');
    int? boxId;
    if (damage && cost > 0) {
      final d = await Db.get();
      final boxes = await d.query('moneyboxes', orderBy: '_id');
      if (!mounted) return;
      final currencies = {for (final l in lines) '${productOf(l)['currency'] ?? Prefs.currency}'};
      String? chosen;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => AlertDialog(
            backgroundColor: C.bg,
            surfaceTintColor: C.bg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text('تأكيد العملية', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17)),
            content: SizedBox(
              width: 320,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('هل تريد إتلاف الأصناف من المخزن بتكلفة ${money(cost)} ${currencies.join('، ')}؟\nيُخصم المبلغ من الصندوق المختار ويُسجَّل مصروف «خسائر إتلاف».', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
                const SizedBox(height: 12),
                const Text('اختر الصندوق :', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                PillDrop(value: chosen, items: [for (final b in boxes) '${b['name']}'], hint: 'اختر الصندوق', onChanged: (v) => set(() => chosen = v)),
              ]),
            ),
            actionsAlignment: MainAxisAlignment.spaceEvenly,
            actions: [
              GradBtn('رجوع', red: true, width: 100, onTap: () => Navigator.pop(c, false)),
              GradBtn('تأكيد', width: 100, onTap: () {
                if (chosen == null) return fail(context, 'اختر الصندوق');
                final box = boxes.firstWhere((b) => b['name'] == chosen);
                final cur = '${box['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${box['currency']}';
                if (currencies.length != 1 || currencies.first != cur) return fail(context, 'اختر الصندوق بعملة مطابقة للأصناف المراد إتلافها');
                boxId = box['_id'] as int;
                Navigator.pop(c, true);
              }),
            ],
          ),
        ),
      );
      if (ok != true) return;
    } else {
      final what = switch (widget.kind) { 'supply' => 'توريد الأصناف إلى المخزن', 'issue' => 'صرف الأصناف من المخزن', 'damage' => 'إتلاف الأصناف من المخزن', _ => 'تحويل الأصناف' };
      if (!await navyDialog(context, 'تأكيد العملية', content: Text('هل تريد $what', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)))) return;
    }
    try {
      await Svc.storeMove(widget.kind, widget.from, widget.to, widget.notes, lines, deduct: widget.deduct, boxId: boxId);
      if (!mounted) return;
      toast(context, 'تم ${switch (widget.kind) { 'supply' => 'توريد', 'issue' => 'صرف', 'damage' => 'إتلاف', _ => 'تحويل' }} الأصناف');
      setState(() => leave = true);
      Navigator.pop(context);
    } catch (e) {
      if (mounted) fail(context, '$e');
    }
  }

  Widget suggestion(Map<String, Object?> p) => ListTile(
        dense: true,
        onTap: () => addOne(p),
        leading: CircleAvatar(backgroundColor: C.hl, child: Text('${p['name']}'.characters.take(1).toString(), style: const TextStyle(color: C.blue))),
        title: Text('${p['name']}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        subtitle: Text(available(p) <= 0 ? 'نفد من المخزن' : '${money(available(p))} متوفر بالمخزن', style: TextStyle(color: available(p) <= 0 ? C.red : C.green, fontSize: 11)),
        trailing: Text(money(p['buyprice'] as num), style: const TextStyle(color: Colors.black87)),
      );

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final found = q.isEmpty ? const <Map<String, Object?>>[] : products.where((p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(q)).toList();
    final total = lines.fold<double>(0, (a, l) => a + l.qty);
    return PopScope(
      canPop: lines.isEmpty || leave,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final now = DateTime.now();
        if (lastBack != null && now.difference(lastBack!) < const Duration(seconds: 3)) {
          setState(() => leave = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
          return;
        }
        lastBack = now;
        toast(context, 'إضغط مرة أخرى للرجوع');
      },
      child: AppPage(
        title: '${moveKinds[widget.kind]} ${widget.notes ?? ''}'.trim(),
        actions: [IconButton(tooltip: 'حفظ العملية', icon: const Icon(Icons.add, size: 28), onPressed: confirmSave)],
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(children: [
              SizedBox(width: 60, child: Text(total > 0 ? money(total) : '', style: const TextStyle(color: C.teal, fontWeight: FontWeight.bold))),
              Expanded(child: Text(dayOf(nowIso()), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold))),
              const SizedBox(width: 60),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              Expanded(
                child: WField(
                  c: search,
                  hint: 'ابحث عن صنف',
                  center: true,
                  onChanged: (_) => setState(() {}),
                  prefix: ScanButton(color: Colors.black87, size: 20, onCode: (v) => setState(() => search.text = v)),
                  suffix: search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 18, color: Colors.black54), onPressed: () => setState(search.clear)),
                ),
              ),
              IconButton(tooltip: 'اختيار من الأصناف', icon: const Icon(Icons.grid_view), onPressed: picker),
              IconButton(
                tooltip: 'إضافة صنف جديد',
                icon: const Icon(Icons.add_business),
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm()));
                  load();
                },
              ),
            ]),
          ),
          const SizedBox(height: 8),
          if (q.isNotEmpty)
            Flexible(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Material(
                  color: Colors.transparent,
                  child: found.isEmpty
                      ? const Padding(padding: EdgeInsets.all(14), child: Center(heightFactor: 1, child: Text('لا يوجد', style: TextStyle(color: Colors.black54))))
                      : ListView(shrinkWrap: true, children: [for (final p in found) suggestion(p)]),
                ),
              ),
            ),
          const THead(['الصنف', 'الكمية']),
          Expanded(
            child: ListView.builder(
              itemCount: lines.length,
              itemBuilder: (_, i) => TRow([Text(lines[i].name), Text(money(lines[i].qty))], index: i, onTap: () => edit(lines[i])),
            ),
          ),
          if (damage && lines.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: C.card,
              child: Row(children: [
                const Expanded(child: Text('تكلفة الأصناف التالفة :', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                Text(money(cost), style: const TextStyle(color: C.teal, fontSize: 17, fontWeight: FontWeight.w800)),
              ]),
            ),
        ]),
      ),
    );
  }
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
