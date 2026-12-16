import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

Widget _panel(Widget child) => Container(
      margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
      child: child,
    );

/// «إعدادات الصناديق والبنوك».
class BoxSettings extends StatefulWidget {
  /// [addNow] opens the new box sheet straight away (the + of the payment dialog).
  final bool addNow;
  const BoxSettings({super.key, this.addNow = false});
  @override
  State<BoxSettings> createState() => _BoxSettingsState();
}

class _BoxSettingsState extends State<BoxSettings> {
  List<Map<String, Object?>> boxes = [];

  Future<void> load() async {
    final b = await listBoxes(all: true);
    if (mounted) setState(() => boxes = b);
  }

  @override
  void initState() {
    super.initState();
    load().then((_) {
      if (mounted && widget.addNow && Prefs.b('multiBox', true)) edit();
    });
  }

  Future<void> edit([Map<String, Object?>? b]) async {
    final d = await Db.get();
    final currencies = {Prefs.currency, for (final r in await d.query('currencies')) '${r['name']}', if (b != null) boxCurrency(b)};
    if (!mounted) return;
    final name = TextEditingController(text: '${b?['name'] ?? ''}');
    var currency = b == null ? Prefs.currency : boxCurrency(b);
    final wasDefault = b != null && boxes.isNotEmpty && b['_id'] == boxes.first['_id'];
    var isDefault = wasDefault;
    var tried = false;
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF07507A),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 14 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(b == null ? 'إضافة صندوق/بنك' : 'تعديل صندوق/بنك', textAlign: TextAlign.center)),
              if (b != null) IconButton(tooltip: 'حذف الصندوق', icon: const Icon(Icons.delete, color: Colors.white), onPressed: () => Navigator.pop(c, 'delete')),
              GradBtn('حفظ', height: 34, width: 80, onTap: () {
                if (name.text.trim().isEmpty) {
                  set(() => tried = true);
                } else {
                  Navigator.pop(c, 'save');
                }
              }),
            ]),
            WField(c: name, label: 'اسم الصندوق', fill: Colors.white, error: tried),
            const SizedBox(height: 8),
            const Text('عملة الصندوق'),
            DropdownButton<String>(
              value: currency,
              isExpanded: true,
              dropdownColor: C.blue2,
              items: [for (final x in currencies) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => set(() => currency = v!),
            ),
            SwitchListTile(title: const Text('تعيين كصندوق افتراضي'), value: isDefault, onChanged: wasDefault ? null : (v) => set(() => isDefault = v)),
          ]),
        ),
      ),
    );
    if (action == null) return;
    if (action == 'delete') {
      // only an empty, never used box can go: its history would be orphaned otherwise
      final used = await d.query('moneybox', where: 'boxId = ?', whereArgs: [b!['_id']], limit: 1);
      if (wasDefault || used.isNotEmpty || ((b['total'] as num?) ?? 0) != 0) {
        if (mounted) toast(context, 'لا يمكن حذف الصندوق الافتراضي أو صندوق له حركات');
        return;
      }
      await d.delete('moneyboxes', where: '_id = ?', whereArgs: [b['_id']]);
    } else {
      // the main currency is stored empty, so renaming it later keeps the box on it
      final row = {'name': name.text.trim(), 'currency': currency == Prefs.currency ? '' : currency};
      var id = b?['_id'] as int?;
      if (id == null) {
        id = await d.insert('moneyboxes', {...row, 'total': 0});
      } else {
        await d.update('moneyboxes', row, where: '_id = ?', whereArgs: [id]);
      }
      if (isDefault) await Prefs.setI('defaultBox', id);
    }
    await load();
    if (mounted) toast(context, 'تمت العملية بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final multi = Prefs.b('multiBox', true);
    return AppPage(
      title: 'إعدادات الصناديق والبنوك',
      actions: [
        IconButton(tooltip: 'أسعار الصرف', icon: const Icon(Icons.currency_exchange), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RatesScreen()))),
        if (multi) IconButton(icon: const Icon(Icons.add), onPressed: edit),
      ],
      body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        _panel(SwitchListTile(
          title: const Text('تفعيل تعدد الصناديق والبنوك'),
          subtitle: const Text('لإضافة أكثر من صندوق أو بنك'),
          value: multi,
          onChanged: (v) async {
            await Prefs.setB('multiBox', v);
            setState(() {});
          },
        )),
        for (var i = 0; i < boxes.length; i++)
          Container(
            margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            decoration: BoxDecoration(color: i == 0 ? const Color(0xFFBBD7F0) : Colors.white, borderRadius: BorderRadius.circular(18)),
            child: ListTile(
              title: Text('${boxes[i]['name']}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
              subtitle: Text('العملة: ${boxCurrency(boxes[i])}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              leading: IconButton(icon: const Icon(Icons.edit, color: Colors.black87), onPressed: () => edit(boxes[i])),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(12)),
                child: Text(money(boxes[i]['total'] as num?), style: const TextStyle(color: Colors.black87)),
              ),
            ),
          ),
      ]),
    );
  }
}

/// «أسعار الصرف» between the main currency and the other box currencies.
/// currencies.rate keeps the value of one unit in the main currency.
class RatesScreen extends StatefulWidget {
  const RatesScreen({super.key});
  @override
  State<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends State<RatesScreen> {
  List<Map<String, Object?>> rows = [];
  final fields = <int, TextEditingController>{};
  final otherBigger = <int, bool>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final used = {for (final b in await listBoxes(all: true)) boxCurrency(b)}..remove(Prefs.currency);
    final all = await (await Db.get()).query('currencies', orderBy: '_id');
    if (!mounted) return;
    setState(() {
      rows = [for (final r in all) if (used.contains(r['name'])) r];
      for (final r in rows) {
        final id = r['_id'] as int;
        final rate = (r['rate'] as num).toDouble();
        otherBigger[id] = rate >= 1;
        // 1 means "never entered": leave the field empty
        fields[id] = TextEditingController(text: rate == 1 || rate <= 0 ? '' : money(rate >= 1 ? rate : 1 / rate).replaceAll(',', ''));
      }
    });
  }

  Future<void> save() async {
    final d = await Db.get();
    for (final r in rows) {
      final id = r['_id'] as int;
      final v = num0(fields[id]!.text).toDouble();
      if (v > 0) await d.update('currencies', {'rate': otherBigger[id]! ? v : 1 / v}, where: '_id = ?', whereArgs: [id]);
    }
    await Prefs.setS('ratesSaved', DateTime.now().toString().substring(0, 16));
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {});
    toast(context, 'تم حفظ أسعار الصرف');
  }

  Widget pair(Map<String, Object?> r) {
    final id = r['_id'] as int;
    final other = '${r['name']}';
    final big = otherBigger[id]! ? other : Prefs.currency;
    final small = otherBigger[id]! ? Prefs.currency : other;
    return _panel(Column(children: [
      Row(children: [
        Text('1 $big = '),
        Expanded(child: WField(c: fields[id], hint: 'السعر', number: true, center: true, fill: Colors.white)),
        const SizedBox(width: 6),
        Text(small),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        const Text('العملة الأكبر: '),
        for (final v in [true, false])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: GradBtn(v ? other : Prefs.currency, height: 34, outlined: true, on: otherBigger[id] == v, onTap: () => setState(() => otherBigger[id] = v)),
            ),
          ),
      ]),
      if (Prefs.s('ratesSaved').isNotEmpty) Text('آخر تحديث: ${Prefs.s('ratesSaved')}', style: const TextStyle(fontSize: 11, color: Colors.white54)),
    ]));
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'أسعار الصرف',
        body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
          _panel(Text(
            'اكتب سعر الصرف بين كل عملتين واختر العملة الأكبر، مثل: 1 دولار = 1571 ${Prefs.currency}.\nتظهر هنا عملات الصناديق والبنوك المضافة فقط، ولإضافة عملة أضف صندوقاً أو بنكاً بعملتها.\nاترك الحقل فارغاً إذا لا تريد سعراً بين العملتين، ثم اضغط حفظ.',
            textAlign: TextAlign.center,
          )),
          if (rows.isEmpty)
            _panel(const Text('قم بإضافة صناديق بعملات مختلفة من الإعدادات، إعدادات الصناديق، لتظهر العملات هنا', textAlign: TextAlign.center))
          else ...[
            _panel(SwitchListTile(
              title: const Text('إظهار أسعار الصرف في القائمة الجانبية'),
              subtitle: const Text('لتعديل الأسعار بسرعة دون فتح هذه الشاشة'),
              value: Prefs.b('ratesInDrawer', true),
              onChanged: (v) async {
                await Prefs.setB('ratesInDrawer', v);
                setState(() {});
              },
            )),
            for (final r in rows) pair(r),
            Padding(padding: const EdgeInsets.fromLTRB(80, 12, 80, 0), child: GradBtn('حفظ', height: 40, onTap: save)),
          ],
        ]),
      );
}
