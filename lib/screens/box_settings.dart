import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

void _help(BuildContext context, String title, String text) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 16)),
        content: Text(text),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('حسنًا'))],
      ),
    );

Widget _titled(BuildContext context, String title, String text) => Row(children: [
      Flexible(child: Text(title, style: const TextStyle(fontSize: 14))),
      IconButton(icon: const Icon(Icons.help_outline, size: 18, color: Colors.white70), onPressed: () => _help(context, title, text)),
    ]);

/// Searchable list of currencies with their symbols; the chosen one is ticked.
Future<String?> _pickCurrency(BuildContext context, List<String> all, String current) {
  var q = '';
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Dialog(
        backgroundColor: const Color(0xFF0574A6),
        child: SizedBox(
          height: 380,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(8), child: WField(hint: 'ابحث', fill: Colors.white, prefix: const Icon(Icons.search, color: Colors.black38), onChanged: (v) => set(() => q = v.trim()))),
            Expanded(
              child: ListView(children: [
                for (final x in all.where((x) => x.contains(q)))
                  ListTile(
                    dense: true,
                    selected: x == current,
                    selectedTileColor: Colors.white12,
                    title: Text(x, style: const TextStyle(color: Colors.white)),
                    leading: x == current ? const Icon(Icons.check, color: Colors.white) : const SizedBox(width: 24),
                    trailing: symbolBadge(x),
                    onTap: () => Navigator.pop(c, x),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}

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
    final currencies = {Prefs.currency, ...knownCurrencies, for (final r in await d.query('currencies')) '${r['name']}', if (b != null) boxCurrency(b)}.toList();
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
              Expanded(child: Text(b == null ? 'إضافة صندوق/بنك' : 'تعديل بيانات الصندوق', textAlign: TextAlign.center)),
              if (b != null) IconButton(tooltip: 'حذف الصندوق', icon: const Icon(Icons.cleaning_services, color: Colors.white), onPressed: () => Navigator.pop(c, 'delete')),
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
            const SizedBox(height: 4),
            GradBtn('$currency  ${currencySymbol(currency)}', icon: Icons.keyboard_arrow_down, height: 36, onTap: () async {
              final v = await _pickCurrency(c, currencies, currency);
              if (v != null) set(() => currency = v);
            }),
            SwitchListTile(title: _titled(c, 'تعيين كصندوق افتراضي', 'الصندوق الافتراضي يُختار تلقائياً في الفواتير والسندات.'), value: isDefault, onChanged: wasDefault ? null : (v) => set(() => isDefault = v)),
          ]),
        ),
      ),
    );
    if (action == null) return;
    if (action == 'delete') {
      if (!mounted || !await appDialog(context, 'حذف الصندوق ؟') || !mounted) return;
      // only an empty, never used box can go: its history would be orphaned otherwise
      final used = await d.query('moneybox', where: 'boxId = ?', whereArgs: [b!['_id']], limit: 1);
      if (wasDefault || used.isNotEmpty || ((b['total'] as num?) ?? 0) != 0) {
        if (mounted) toast(context, 'لا يمكن حذف الصندوق الافتراضي أو صندوق له حركات');
        return;
      }
      await d.delete('moneyboxes', where: '_id = ?', whereArgs: [b['_id']]);
    } else {
      final old = b == null ? currency : boxCurrency(b);
      if (old != currency && (await d.query('moneybox', where: 'boxId = ?', whereArgs: [b!['_id']], limit: 1)).isNotEmpty) {
        if (!mounted || !await confirmCurrency('${b['name']}', old, currency)) return;
      }
      // the rates screen and transfers read the currencies table
      if (currency != Prefs.currency && (await d.query('currencies', where: 'name = ?', whereArgs: [currency])).isEmpty) {
        await d.insert('currencies', {'name': currency, 'rate': 1});
      }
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

  Future<bool> confirmCurrency(String box, String old, String next) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('تغيير عملة $box ؟', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Text(
              'في هذا الصندوق عمليات مسجلة بعملة «$old».\n\n'
              'تغيير العملة إلى «$next» يغيّر اسم العملة فقط، ولا يحوّل أي مبلغ ولا يعدّل أي عملية سابقة:\n'
              '• رصيد الصندوق يبقى بنفس الأرقام، لكنه سيظهر باسم «$next».\n'
              '• الفواتير والسندات وحسابات العملاء والموردين السابقة تبقى كما هي.\n'
              '• العمليات الجديدة ستُسجّل بعملة «$next».\n\n'
              'إن كان المقصود تصحيح اسم العملة فقط فتابع. وإن كنت ستتعامل بعملة مختلفة فعلاً فالأفضل إضافة صندوق جديد بها.',
              textAlign: TextAlign.center,
            ),
          ),
          actions: [
            GradBtn('متابعة', width: 100, onTap: () => Navigator.pop(c, true)),
            GradBtn('إلغاء', red: true, width: 100, onTap: () => Navigator.pop(c, false)),
          ],
        ),
      ) ==
      true;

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
          title: _titled(context, 'تفعيل تعدد الصناديق والبنوك', 'عند إيقافه يُستخدم الصندوق الافتراضي فقط.'),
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
  List<(String, String)> pairs = [];
  final fields = <(String, String), TextEditingController>{};
  final bigger = <(String, String), String>{};

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final used = {for (final b in await listBoxes(all: true)) boxCurrency(b)}.toList();
    final main = {for (final r in await (await Db.get()).query('currencies')) '${r['name']}': (r['rate'] as num).toDouble()};
    if (!mounted) return;
    // the main currency goes last, so «1 دولار = … ريال» reads naturally
    used.sort((a, b) => a == Prefs.currency ? 1 : b == Prefs.currency ? -1 : 0);
    setState(() {
      pairs = [for (var i = 0; i < used.length; i++) for (var j = i + 1; j < used.length; j++) (used[i], used[j])];
      for (final p in pairs) {
        final r = savedRate(p.$1, p.$2, main);
        bigger[p] = r == null || r >= 1 ? p.$1 : p.$2;
        fields[p] = TextEditingController(text: r == null ? '' : money(r >= 1 ? r : 1 / r).replaceAll(',', ''));
      }
    });
  }

  Future<void> save() async {
    final d = await Db.get();
    for (final p in pairs) {
      final v = num0(fields[p]!.text).toDouble();
      final big = bigger[p]!;
      await Prefs.setS(pairKey(p.$1, p.$2), v > 0 ? '$big;$v' : '');
      if (p.$2 == Prefs.currency) {
        // empty is stored as 1, the «never entered» value
        await d.update('currencies', {'rate': v <= 0 ? 1 : big == p.$1 ? v : 1 / v}, where: 'name = ?', whereArgs: [p.$1]);
      }
    }
    await Prefs.setS('ratesSaved', DateTime.now().toIso8601String());
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {});
    toast(context, 'تم حفظ أسعار الصرف');
  }

  String get savedAt {
    final t = DateTime.tryParse(Prefs.s('ratesSaved'));
    if (t == null) return '';
    final now = DateTime.now();
    final day = t.year == now.year && t.month == now.month && t.day == now.day ? 'اليوم' : '${t.day}-${t.month}-${t.year}';
    return 'آخر تحديث: $day الساعة ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
  }

  Widget pair((String, String) p) {
    final big = bigger[p]!;
    return _panel(Column(children: [
      Row(children: [
        Text('1 $big = '),
        Expanded(child: WField(c: fields[p], hint: 'السعر', number: true, center: true, fill: Colors.white)),
        const SizedBox(width: 6),
        Text(big == p.$1 ? p.$2 : p.$1),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        const Text('العملة الأكبر: '),
        for (final c in [p.$1, p.$2])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: GradBtn(c, height: 34, outlined: true, on: big == c, onTap: () => setState(() => bigger[p] = c)),
            ),
          ),
      ]),
      if (savedAt.isNotEmpty) Text(savedAt, style: const TextStyle(fontSize: 11, color: Colors.white54)),
    ]));
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'أسعار الصرف',
        actions: [
          IconButton(tooltip: 'الصندوق', icon: const Icon(Icons.account_balance_wallet_outlined), onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const BoxesScreen()));
            load();
          }),
          IconButton(tooltip: 'شرح', icon: const Icon(Icons.help_outline), onPressed: () => _help(context, 'أسعار الصرف', 'تُستخدم هذه الأسعار لتعبئة سعر التحويل تلقائياً عند التحويل بين صندوقين بعملتين مختلفتين.')),
        ],
        body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
          _panel(Text(
            'اكتب سعر الصرف بين كل عملتين واختر العملة الأكبر، مثل: 1 دولار = 1571 ${Prefs.currency}.\nتظهر هنا عملات الصناديق والبنوك المضافة فقط، ولإضافة عملة أضف صندوقاً أو بنكاً بعملتها.\nاترك الحقل فارغاً إذا لا تريد سعراً بين العملتين، ثم اضغط حفظ.',
            textAlign: TextAlign.center,
          )),
          if (pairs.isEmpty)
            _panel(const Text('قم بإضافة صناديق بعملات مختلفة من الإعدادات، إعدادات الصناديق، لتظهر العملات هنا', textAlign: TextAlign.center))
          else ...[
            _panel(SwitchListTile(
              title: _titled(context, 'إظهار أسعار الصرف في القائمة الجانبية', 'يضيف «سعر الصرف» إلى القائمة الجانبية في الشاشة الرئيسية.'),
              subtitle: const Text('لتعديل الأسعار بسرعة دون فتح هذه الشاشة'),
              value: Prefs.b('ratesInDrawer'),
              onChanged: (v) async {
                await Prefs.setB('ratesInDrawer', v);
                setState(() {});
              },
            )),
            for (final p in pairs) pair(p),
            Padding(padding: const EdgeInsets.fromLTRB(80, 12, 80, 0), child: GradBtn('حفظ', height: 40, onTap: save)),
          ],
        ]),
      );
}
