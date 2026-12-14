import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'product_screens.dart';
import 'stock_alerts.dart';
import 'store_moves.dart';

class WarehouseScreen extends StatelessWidget {
  const WarehouseScreen({super.key});
  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final comp = Prefs.b('prodCompany', true), units = Prefs.b('multiUnits', true);
    final items = <(String, IconData, Widget)>[
      ('إضافة صنف جديد', Icons.add_circle_outline, const ProductForm()),
      ('الأصناف المتوفرة في المخزن', Icons.dialpad, const AvailableProducts()),
      ('حد أدنى للأصناف', Icons.format_list_bulleted, const StockAlertsScreen(tab: 1)),
      ('التحويلات المخزنية', Icons.move_to_inbox, const StoreMovesScreen()),
      if (comp) ('تعديل أسعار أصناف الشركات', Icons.attach_money, const PriceUpdateScreen()),
      ('إضافة وتعديل المخازن', Icons.store, const NameListScreen(table: 'product_storage', title: 'إضافة مخزن جديد', label: 'اسم المخزن', saveLabel: 'حفظ المخزن', protectFirst: true)),
      if (comp) ('إضافة شركة جديدة', Icons.add_box_outlined, const NameListScreen(table: 'product_company', title: 'إضافة شركة جديدة', label: 'اسم الشركة', saveLabel: 'حفظ الشركة', column: 'company')),
      ('إضافة تصنيف جديد', Icons.reply, const NameListScreen(table: 'product_category', title: 'إضافة تصنيف جديد', label: 'اسم التصنيف', saveLabel: 'حفظ التصنيف', column: 'category')),
      if (units) ('إضافة وحدة صنف', Icons.credit_card, const NameListScreen(table: 'product_units', title: 'إضافة وحدة صنف جديدة', label: 'اسم وحدة الصنف', saveLabel: 'حفظ الوحدة')),
    ];
    return AppPage(
      title: 'المخزن',
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            const Icon(Icons.storefront, size: 90, color: Color(0xFFC0563B)),
            const SizedBox(height: 12),
            for (final i in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), gradient: const LinearGradient(colors: [C.blue, C.blue2])),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => go(i.$3),
                      child: Row(children: [
                        Container(
                          width: 34,
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                          child: Icon(i.$2, size: 18, color: C.blue),
                        ),
                        Expanded(child: Text(i.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                        const SizedBox(width: 34),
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
    if (n.isEmpty) return;
    if (rows.any((r) => r['name'] == n)) return toast(context, 'الاسم موجود مسبقًا!');
    final d = await Db.get();
    await d.insert(widget.table, {'name': n, 'time': nowIso()});
    name.clear();
    load();
    if (mounted && widget.table == 'product_units') toast(context, 'تم إضافة وحدة الصنف');
  }

  Future<void> rename(Map<String, Object?> r) async {
    final c = TextEditingController();
    final msg = widget.table == 'product_storage'
        ? 'عند تعديل اسم المخزن، سيتم تعديل جميع الأصناف الموجودة في هذا المخزن وتغييره للاسم الجديد'
        : 'عند تعديل الاسم، سيتم تعديل جميع الأصناف المدرجة تحت هذا الاسم وتغييره للاسم الجديد';
    final ok = await appDialog(context, '${r['name']}',
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(msg, textAlign: TextAlign.center),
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
    final ok = await appDialog(context, isStore ? 'حذف ${r['name']}!' : 'حذف ${r['name']}!',
        content: Text(isStore ? 'إذا كان المخزن \'${r['name']}\' يحتوي على أصناف، الرجاء نقلها إلى مخزن آخر حتى تتم عملية الحذف' : 'سيتم حذف هذا العنصر من القائمة.', textAlign: TextAlign.center),
        ok: 'حذف');
    if (!ok) return;
    final d = await Db.get();
    if (isStore) {
      final used = await d.query('product_stock', where: 'storage = ? AND qty != 0', whereArgs: [r['name']]);
      final prods = await d.query('products', where: 'storageN = ?', whereArgs: [r['name']], limit: 1);
      if (used.isNotEmpty || prods.isNotEmpty) {
        if (mounted) toast(context, 'المخزن يحتوي على أصناف، انقلها أولاً');
        return;
      }
    }
    await d.delete(widget.table, where: '_id = ?', whereArgs: [r['_id']]);
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              WField(c: name, label: widget.label),
              const SizedBox(height: 10),
              Center(child: GradBtn(widget.saveLabel, onTap: add)),
            ]),
          ),
          const Divider(color: Colors.white24),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => Container(
                color: i.isEven ? C.hl : Colors.white,
                child: ListTile(
                  dense: true,
                  leading: editable ? IconButton(icon: const Icon(Icons.edit, color: Colors.black87, size: 18), onPressed: () => rename(rows[i])) : null,
                  trailing: editable ? IconButton(icon: const Icon(Icons.delete, color: Colors.black87, size: 18), onPressed: () => remove(rows[i], i)) : null,
                  title: Text('${rows[i]['name']}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87)),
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
