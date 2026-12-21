import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'product_screens.dart';
import 'stock_alerts.dart';
import 'store_moves.dart';

class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});
  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  @override
  Widget build(BuildContext context) {
    // rebuilt on return: a setting changed elsewhere shows or hides buttons
    Future<void> go(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      if (mounted) setState(() {});
    }

    final comp = Prefs.b('prodCompany');
    final items = <(String, IconData, Widget)>[
      ('إضافة صنف جديد', Icons.add_circle_outline, const ProductForm(keepOpen: true)),
      ('الأصناف المتوفرة في المخزن', Icons.apps, const AvailableProducts()),
      ('أصناف تنفد قريبًا', Icons.format_list_numbered_rtl, const StockAlertsScreen(tab: 1)),
      ('العمليات المخزنية', Icons.move_down, const StoreMovesScreen()),
      if (comp) ('تعديل أسعار أصناف الشركات', Icons.attach_money, const PriceUpdateScreen()),
      if (Prefs.b('multiStore')) ('إضافة مخزن جديد', Icons.store, const NameListScreen(table: 'product_storage', title: 'إضافة مخزن جديد', label: 'اسم المخزن', saveLabel: 'حفظ المخزن', protectFirst: true)),
      if (comp) ('إضافة شركة جديدة', Icons.add_box_outlined, const NameListScreen(table: 'product_company', title: 'إضافة شركة جديدة', label: 'اسم الشركة', saveLabel: 'حفظ الشركة', column: 'company')),
      ('إضافة تصنيف جديد', Icons.label_outline, const NameListScreen(table: 'product_category', title: 'إضافة تصنيف جديد', label: 'اسم التصنيف', saveLabel: 'حفظ التصنيف', column: 'category')),
    ];
    return AppPage(
      title: 'المخزن',
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 18, 18, 18), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
          decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF123550), Color(0xFF0E2A44)]), borderRadius: BorderRadius.circular(34), border: Border.all(color: const Color(0xFF2C4F6B), width: 1.2)),
          child: Column(children: [
            Image.asset('assets/images/store_big.png', height: 96, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => const Icon(Icons.storefront, size: 90, color: Color(0xFFE8895A))),
            const SizedBox(height: 10),
            const Text('إدارة المخزن', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('تحكّم بالأصناف وإدارة كميات المخزون وأكثر', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, fontSize: 13)),
            const SizedBox(height: 18),
            for (final i in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Ink(
                  height: 36,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.btnA, C.btnB]), boxShadow: const [BoxShadow(color: Color(0x66001A2E), blurRadius: 5, offset: Offset(0, 3))]),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => go(i.$3),
                    child: Row(children: [
                      Container(
                        width: 45,
                        height: 36,
                        decoration: BoxDecoration(color: const Color(0x4D6CC4E6), borderRadius: BorderRadius.circular(16)),
                        child: Icon(i.$2, size: 20, color: Colors.white),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(i.$1, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700))),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Generic "add / rename / delete a named thing" list (stores, companies, categories, units).
class NameListScreen extends StatefulWidget {
  final String table, title, label, saveLabel;
  final String? column; // products column that stores this name, renamed along with it
  final bool protectFirst;
  const NameListScreen({super.key, required this.table, required this.title, required this.label, required this.saveLabel, this.column, this.protectFirst = false});
  @override
  State<NameListScreen> createState() => _NameListScreenState();
}

class _NameListScreenState extends State<NameListScreen> {
  final name = TextEditingController();
  List<Map<String, Object?>> rows = [];
  bool empty = false;

  bool get editable => widget.table != 'product_units';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query(widget.table, orderBy: '_id');
    if (mounted) setState(() => rows = r);
  }

  String get productCol => widget.table == 'product_storage' ? 'storageN' : (widget.column ?? '');

  Future<void> add() async {
    final n = name.text.trim();
    if (n.isEmpty) {
      setState(() => empty = true);
      shakeRequired();
      return;
    }
    if (rows.any((r) => r['name'] == n)) return fail(context, 'الاسم موجود مسبقًا!');
    final d = await Db.get();
    await d.insert(widget.table, {'name': n, 'time': nowIso()});
    name.clear();
    load();
    if (mounted) toast(context, 'تم الحفظ');
  }

  /// Products saved without a store (or with one that was deleted) are moved to the chosen store.
  Future<void> fixStores() async {
    final names = [for (final r in rows) '${r['name']}'];
    String? target;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('تصحيح مخزن الأصناف', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 17)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('الأصناف المضافة بدون تحديد مخزن يمكن نقلها جميعًا إلى مخزن واحد: اختر المخزن ثم اضغط تأكيد.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 13)),
            const SizedBox(height: 14),
            SizedBox(width: 260, child: PillDrop(value: target, items: names, hint: 'اختر مخزن', onChanged: (v) => set(() => target = v))),
          ]),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            GradBtn('رجوع', red: true, width: 100, onTap: () => Navigator.pop(c, false)),
            GradBtn('تأكيد', width: 100, onTap: () => target == null ? fail(context, 'قم باختيار مخزن !') : Navigator.pop(c, true)),
          ],
        ),
      ),
    );
    if (ok != true || target == null) return;
    final d = await Db.get();
    await d.transaction((t) async {
      final lost = await t.query('products', where: "storageN IS NULL OR storageN = '' OR storageN NOT IN (SELECT name FROM product_storage)");
      for (final p in lost) {
        await t.update('products', {'storageN': target}, where: '_id = ?', whereArgs: [p['_id']]);
        await t.delete('product_stock', where: 'prodId = ?', whereArgs: [p['_id']]);
        await t.insert('product_stock', {'prodId': p['_id'], 'storage': target, 'qty': p['quantity']});
      }
    });
    if (mounted) toast(context, 'تم نقل الأصناف');
  }

  Future<void> rename(Map<String, Object?> r) async {
    final c = TextEditingController();
    final msg = widget.table == 'product_storage'
        ? 'عند تعديل اسم المخزن، سيتم تعديل جميع الأصناف الموجودة في هذا المخزن وتغييره للاسم الجديد'
        : 'عند تعديل الاسم، سيتم تعديل جميع الأصناف المدرجة تحت هذا الاسم وتغييره للاسم الجديد';
    final ok = await navyDialog(context, '${r['name']}',
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(msg, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
          const SizedBox(height: 10),
          WField(c: c, hint: 'ادخل الاسم الجديد'),
        ]));
    if (!ok || c.text.trim().isEmpty) return;
    final d = await Db.get();
    final nn = c.text.trim();
    await d.update(widget.table, {'name': nn}, where: '_id = ?', whereArgs: [r['_id']]);
    if (productCol.isNotEmpty) {
      await d.update('products', {productCol: nn}, where: '$productCol = ?', whereArgs: [r['name']]);
      if (widget.table == 'product_storage') {
        await d.update('product_stock', {'storage': nn}, where: 'storage = ?', whereArgs: [r['name']]);
      }
    }
    load();
  }

  Future<void> remove(Map<String, Object?> r, int index) async {
    if (widget.protectFirst && index == 0 && rows.length == 1) {
      return info(context, 'لا يمكن حذف المخزن الوحيد.');
    }
    final isStore = widget.table == 'product_storage';
    final ok = await navyDialog(context, 'حذف ${r['name']}!',
        content: Text(isStore ? 'إذا كان المخزن \'${r['name']}\' يحتوي على أصناف، الرجاء نقلها إلى مخزن آخر حتى تتم عملية الحذف' : 'سيتم حذف هذا العنصر من القائمة.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
        ok: 'حذف');
    if (!ok) return;
    final d = await Db.get();
    if (isStore) {
      final used = await d.query('product_stock', where: 'storage = ? AND qty != 0', whereArgs: [r['name']]);
      final prods = await d.query('products', where: 'storageN = ?', whereArgs: [r['name']], limit: 1);
      if (used.isNotEmpty || prods.isNotEmpty) {
        if (mounted) fail(context, 'المخزن يحتوي على أصناف، انقلها أولاً');
        return;
      }
    }
    await d.delete(widget.table, where: '_id = ?', whereArgs: [r['_id']]);
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        actions: [
          if (widget.table == 'product_storage') IconButton(tooltip: 'تصحيح مخزن الأصناف', icon: const Icon(Icons.view_list), onPressed: fixStores),
        ],
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              WField(c: name, center: true, hint: 'ادخل ${widget.label}', error: empty, onChanged: (_) {
                if (empty) setState(() => empty = false);
              }),
              const SizedBox(height: 14),
              Center(child: GradBtn(widget.saveLabel, width: 180, onTap: add)),
            ]),
          ),
          const Divider(color: Colors.white24, indent: 10, endIndent: 10),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => Container(
                color: i.isEven ? C.hl : Colors.white,
                child: ListTile(
                  // right to left: delete on the right, rename on the left
                  leading: editable ? IconButton(icon: const Icon(Icons.delete, color: Colors.black87, size: 20), onPressed: () => remove(rows[i], i)) : null,
                  trailing: editable ? IconButton(icon: const Icon(Icons.edit, color: Colors.black87, size: 20), onPressed: () => rename(rows[i])) : null,
                  title: Text('${rows[i]['name']}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ),
        ]),
      );
}

class PriceUpdateScreen extends StatefulWidget {
  const PriceUpdateScreen({super.key});
  @override
  State<PriceUpdateScreen> createState() => _PriceUpdateScreenState();
}

class _PriceUpdateScreenState extends State<PriceUpdateScreen> {
  List<String> companies = [];
  String? company;
  bool increase = true;
  final pct = TextEditingController();
  List<Map<String, Object?>> prods = [];

  @override
  void initState() {
    super.initState();
    Db.get().then((d) async {
      final c = await d.query('product_company', orderBy: 'name');
      if (mounted) setState(() => companies = [for (final r in c) '${r['name']}']);
    });
  }

  Future<void> loadProds() async {
    final d = await Db.get();
    final r = company == null ? <Map<String, Object?>>[] : await d.query('products', where: 'company = ?', whereArgs: [company], orderBy: 'name');
    if (mounted) setState(() => prods = r);
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تعديل أسعار مجموعة من الأصناف',
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              value: company,
              dropdownColor: Colors.white,
              style: const TextStyle(color: Colors.black87),
              decoration: const InputDecoration(filled: true, fillColor: C.field, hintText: 'اختر اسم الشركة', hintStyle: TextStyle(color: Colors.black38), isDense: true, border: InputBorder.none, prefixIcon: Icon(Icons.search, color: Colors.black38)),
              items: [for (final c in companies) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) {
                company = v;
                loadProds();
              },
            ),
          ),
          const THead(['اسم الصنف', 'سعر الشراء', 'سعر البيع']),
          Expanded(
            child: ListView.builder(
              itemCount: prods.length,
              itemBuilder: (_, i) => TRow([Text('${prods[i]['name']}'), Text(money(prods[i]['buyprice'] as num)), Text(money(prods[i]['price'] as num))], index: i),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                Row(children: [Radio<bool>(value: true, groupValue: increase, onChanged: (v) => setState(() => increase = v!)), const Text('زيادة السعر')]),
                Row(children: [Radio<bool>(value: false, groupValue: increase, onChanged: (v) => setState(() => increase = v!)), const Text('تخفيض السعر')]),
              ]),
              WField(c: pct, hint: 'ادخل النسبة المئوية %', number: true, center: true),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: GradBtn('حفظ أسعار الأصناف الجديدة', height: 42, onTap: () async {
                  final p = num0(pct.text);
                  if (company == null || p <= 0) return toast(context, 'اختر الشركة وأدخل النسبة');
                  await Svc.bumpPrices(company, p, increase);
                  await loadProds();
                  if (mounted) toast(context, 'تم تعديل الأسعار');
                }),
              ),
            ]),
          ),
        ]),
      );
}
