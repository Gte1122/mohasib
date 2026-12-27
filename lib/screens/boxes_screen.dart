import 'package:flutter/material.dart';
import '../main_currency.dart';
import 'entry_actions.dart';
import '../db.dart';
import '../currency_mark.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'report_widgets.dart';

/// Money boxes with the default one first. With multiple boxes switched off only
/// the default is offered, unless [all] asks for the balances of every box.
Future<List<Map<String, Object?>>> listBoxes({bool all = false}) async {
  final rows = await (await Db.get()).query('moneyboxes', orderBy: '_id');
  final def = Prefs.i('defaultBox');
  final sorted = [...rows.where((b) => b['_id'] == def), ...rows.where((b) => b['_id'] != def)];
  return all || Prefs.b('multiBox', true) ? sorted : sorted.take(1).toList();
}

/// The currencies actually in use: the main one and those of the boxes and banks.
Future<List<String>> activeCurrencies() async {
  await adoptMainBoxCurrency();
  return {Prefs.currency, for (final b in await listBoxes(all: true)) boxCurrency(b)}.toList();
}

String boxCurrency(Map<String, Object?> b) {
  final c = '${b['currency'] ?? ''}';
  return c.isEmpty ? Prefs.currency : c;
}

Future<int?> defaultBoxId() async {
  final b = await listBoxes();
  return b.isEmpty ? null : b.first['_id'] as int;
}

/// The box maintenance charges go into; the default one unless another was chosen.
Future<int?> maintenanceBoxId() async {
  final b = await listBoxes();
  if (b.isEmpty) return null;
  final chosen = Prefs.i('maintBox');
  return b.any((x) => x['_id'] == chosen) ? chosen : b.first['_id'] as int;
}

const _symbols = {'ريال يمني': 'ر.ي', 'ريال يمني جديد': 'ر.ي.ج', 'سعودي': 'ر.س', 'ريال سعودي': 'ر.س', 'محلي': 'م', 'دولار': r'$', 'درهم': 'د', 'دينار': 'د.ك'};
String currencySymbol(String name) => _symbols[name] ?? name;

/// Offered when choosing a box currency, beside the ones already saved.
const knownCurrencies = ['ريال يمني', 'ريال يمني جديد', 'ريال سعودي', 'محلي', 'دولار', 'درهم', 'دينار'];

Widget symbolBadge(String currency) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: C.thead, borderRadius: BorderRadius.circular(6)),
      child: CurrencyMark.of(currency, size: 11) ?? Text(currencySymbol(currency), style: const TextStyle(fontSize: 11, color: Colors.white)),
    );

Widget _boxLine(Map<String, Object?> b) => Row(mainAxisSize: MainAxisSize.min, children: [
      Text('${b['name']}', style: const TextStyle(color: Colors.white)),
      const SizedBox(width: 10),
      symbolBadge(boxCurrency(b)),
    ]);

const payMethods = ['دفع نقدي', 'بطاقة/شبكة', 'تحويل بنكي'];

/// Key and stored form of a pair without the main currency: «bigger;value».
String pairKey(String a, String b) => 'fx_${([a, b]..sort()).join('|')}';

/// How much of [to] one [from] is worth, or null when no rate was saved.
/// [main] holds each currency's value in the main currency (1: never entered).
double? savedRate(String from, String to, Map<String, double> main) {
  final p = Prefs.s(pairKey(from, to)).split(';');
  final v = p.length == 2 ? double.tryParse(p[1]) : null;
  if (v != null && v > 0) return p[0] == from ? v : 1 / v;
  double? value(String c) => c == Prefs.currency ? 1.0 : (main[c] == 1 ? null : main[c]);
  final a = value(from), b = value(to);
  return a == null || b == null || b == 0 ? null : a / b;
}

/// Dropdown-like pill with a check mark on nothing but the chosen box.
Widget boxPill(List<Map<String, Object?>> boxes, int? v, void Function(int) on) => PopupMenuButton<int>(
      color: C.blue2,
      onSelected: on,
      itemBuilder: (_) => [for (final b in boxes) PopupMenuItem(value: b['_id'] as int, child: _boxLine(b))],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(child: Text('${boxes.where((b) => b['_id'] == v).firstOrNull?['name'] ?? 'اختر صندوق/بنك'}', textAlign: TextAlign.center)),
          const Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white),
        ]),
      ),
    );

/// The date pill and the collapsible «طريقة الدفع» of box operations.
class DateAndMethod extends StatefulWidget {
  final DateTime date;
  final int method;
  final void Function(DateTime) onDate;
  final void Function(int) onMethod;
  const DateAndMethod({super.key, required this.date, required this.method, required this.onDate, required this.onMethod});
  @override
  State<DateAndMethod> createState() => _DateAndMethodState();
}

class _DateAndMethodState extends State<DateAndMethod> {
  bool open = true;
  @override
  Widget build(BuildContext context) {
    final d = widget.date;
    return Column(children: [
      Row(children: [
        const Text('التاريخ', style: TextStyle(color: Colors.white70)),
        const SizedBox(width: 10),
        GradBtn('${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}  ${d.day}-${d.month}-${d.year}', height: 30, onTap: () async {
          final v = await showDatePicker(context: context, initialDate: d, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'), helpText: 'اختيار التاريخ', cancelText: 'الإلغاء', confirmText: 'حسنًا');
          if (v != null) widget.onDate(DateTime(v.year, v.month, v.day, d.hour, d.minute));
        }),
      ]),
      InkWell(
        onTap: () => setState(() => open = !open),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Icon(open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: Colors.white), const Text('طريقة الدفع', style: TextStyle(color: Colors.white70))])),
      ),
      if (open)
        Row(children: [
          for (var i = 0; i < 3; i++)
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: GradBtn(payMethods[i], height: 34, outlined: true, on: widget.method == i, onTap: () => widget.onMethod(i)))),
        ]),
    ]);
  }
}

BoxDecoration get _card => BoxDecoration(color: C.card, border: Border.all(color: Colors.white10), borderRadius: BorderRadius.circular(24));

Widget _balance(num v, String currency, VoidCallback onTap) => Center(
      child: GestureDetector(onTap: onTap, child: Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: money(v), style: TextStyle(color: v < 0 ? C.red : Colors.black87)),
          TextSpan(text: ' ${currencySymbol(currency)}', style: const TextStyle(color: C.blue2)),
        ]), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      )),
    );

/// Tapping a balance moves on to the next box.
Map<String, Object?> _nextBox(List<Map<String, Object?>> boxes, Map<String, Object?> current) =>
    boxes.isEmpty ? current : boxes[(boxes.indexWhere((b) => b['_id'] == current['_id']) + 1) % boxes.length];

Widget _boxSwitch(List<Map<String, Object?>> boxes, int? current, void Function(Map<String, Object?>) on) => PopupMenuButton<int>(
      tooltip: 'تغيير الصندوق',
      icon: const Icon(Icons.currency_exchange),
      color: C.blue2,
      onSelected: (id) => on(boxes.firstWhere((b) => b['_id'] == id)),
      itemBuilder: (_) => [for (final b in boxes) CheckedPopupMenuItem(value: b['_id'] as int, checked: b['_id'] == current, child: _boxLine(b))],
    );

/// «الصندوق»: add to / take from one box, then its report and transfers.
class BoxesScreen extends StatefulWidget {
  const BoxesScreen({super.key});
  @override
  State<BoxesScreen> createState() => _BoxesScreenState();
}

class _BoxesScreenState extends State<BoxesScreen> {
  List<Map<String, Object?>> boxes = [];
  Map<String, Object?>? box;
  final note = TextEditingController();
  final amount = TextEditingController();
  final noteFocus = FocusNode();
  final amountFocus = FocusNode();
  bool add = true, tried = false, busy = false;
  DateTime date = DateTime.now();
  int method = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final b = await listBoxes();
    if (!mounted || b.isEmpty) return;
    setState(() {
      boxes = b;
      box = b.where((x) => x['_id'] == box?['_id']).firstOrNull ?? b.first;
    });
  }

  Future<void> open(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    load();
  }

  Future<void> submit() async {
    setState(() => tried = true);
    shakeRequired();
    final v = num0(amount.text).toDouble();
    if (v <= 0) {
      amountFocus.requestFocus();
      return;
    }
    if (note.text.trim().isEmpty) {
      noteFocus.requestFocus();
      return;
    }
    if (busy) return;
    busy = true;
    try {
      await Svc.boxEntry(box!['_id'] as int, add ? v : -v, note.text.trim(), method: method, date: date);
      if (!mounted) return;
      toast(context, 'تمت العملية بنجاح');
      note.clear();
      amount.clear();
      tried = false;
      date = DateTime.now();
      await load();
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = box;
    if (b == null) return const AppPage(title: 'الصندوق', body: Center(child: CircularProgressIndicator()));
    return AppPage(
      title: '${b['name']}',
      actions: [if (boxes.length > 1) _boxSwitch(boxes, b['_id'] as int, (x) => setState(() => box = x))],
      body: ListView(padding: const EdgeInsets.all(10), children: [
        _balance((b['total'] as num?) ?? 0, boxCurrency(b), () => setState(() => box = _nextBox(boxes, b))),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: _card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Image.asset('assets/images/atm_1.png', width: 60, height: 60)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: GradBtn('إضافة إلى الصندوق', height: 36, outlined: true, on: add, onTap: () => setState(() => add = true))),
              const SizedBox(width: 8),
              Expanded(child: GradBtn('خصم من الصندوق', height: 36, outlined: true, on: !add, onTap: () => setState(() => add = false))),
            ]),
            WField(c: note, focus: noteFocus, label: 'البيان', hint: 'مثل: فاتورة كهرباء', fill: Colors.white, error: tried && note.text.trim().isEmpty, onChanged: (_) => setState(() {})),
            WField(c: amount, focus: amountFocus, label: 'المبلغ', hint: 'المبلغ بال${boxCurrency(b)}', suffix: Padding(padding: const EdgeInsets.all(12), child: Text(currencySymbol(boxCurrency(b)), style: const TextStyle(color: C.blue2, fontWeight: FontWeight.bold))), number: true, center: true, fill: Colors.white, error: tried && num0(amount.text) <= 0, onChanged: (_) => setState(() {})),
            const SizedBox(height: 10),
            DateAndMethod(date: date, method: method, onDate: (v) => setState(() => date = v), onMethod: (v) => setState(() => method = v)),
            const SizedBox(height: 10),
            GradBtn(add ? 'إضافة المبلغ إلى الصندوق' : 'خصم المبلغ من الصندوق', height: 42, onTap: submit),
          ]),
        ),
        const SizedBox(height: 12),
        GradBtn('تقرير بحركة الصندوق', height: 42, onTap: () => open(BoxMovements(box: b))),
        if (boxes.length > 1) ...[
          const SizedBox(height: 8),
          GradBtn('تحويل بين الصناديق', height: 42, onTap: () => open(const BoxTransferScreen())),
        ],
      ]),
    );
  }
}

class BoxMovements extends StatefulWidget {
  final Map<String, Object?> box;
  const BoxMovements({super.key, required this.box});
  @override
  State<BoxMovements> createState() => _BoxMovementsState();
}

class _BoxMovementsState extends State<BoxMovements> {
  late Map<String, Object?> box = widget.box;
  List<Map<String, Object?>> boxes = [];
  List<Map<String, Object?>> rows = [];
  DateTimeRange? range;
  String q = '';
  int? method; // null: every payment method

  Future<void> load() async {
    final d = await Db.get();
    final w = StringBuffer("boxId = ? AND (COALESCE(notes,'') || process) LIKE ?");
    final args = <Object?>[box['_id'], '%$q%'];
    if (range != null) {
      w.write(' AND time >= ? AND time < ?');
      args.addAll([range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()]);
    }
    if (method != null) {
      // movements saved without a method were cash
      w.write(' AND COALESCE(payMethod, 0) = ?');
      args.add(method);
    }
    final r = await d.query('moneybox', where: w.toString(), whereArgs: args, orderBy: 'time DESC, _id DESC');
    final all = await listBoxes();
    if (!mounted) return;
    setState(() {
      rows = r;
      boxes = all;
      box = all.where((x) => x['_id'] == box['_id']).firstOrNull ?? box;
    });
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  String line(Map<String, Object?> r) => '${r['process']}${(r['notes'] ?? '').toString().isEmpty ? '' : ' : ${r['notes']}'}';

  String when(String iso) {
    final t = DateTime.tryParse(iso);
    if (t == null) return iso;
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
    final clock = '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
    final ago = now.difference(t);
    final rel = days == 0 && !ago.isNegative
        ? (ago.inHours > 0 ? 'قبل ${ago.inHours} ساعة' : 'قبل ${ago.inMinutes} دقيقة')
        : days == 1 ? 'أمس $clock' : clock;
    return '${t.day}-${t.month}-${t.year}\n$rel';
  }

  Future<void> printDialog() async {
    int? chosen = method;
    var picked = false, order = false;
    await printReport(
      context,
      () => ReportDoc('تقرير بحركة ${box['name']}', sections: [
        ReportSection(['التاريخ', 'العملية', 'البيان', 'المبلغ', 'الرصيد بعد العملية'], [
          for (final r in rows.where((r) => chosen == null || (r['payMethod'] ?? 0) == chosen))
            [fmtDate('${r['time']}'), (r['money'] as num) >= 0 ? 'إضافة' : 'خصم', line(r), money((r['money'] as num).abs()), money(r['moneyafter'] as num)]
        ])
      ]),
      label: 'تقرير بحركة الصندوق',
      header: Builder(
        builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('فرز حسب طريقة الدفع', style: TextStyle(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in <int?>[null, 0, 1, 2])
              GradBtn(m == null ? 'الكل' : payMethods[m], width: 120, height: 32, outlined: true, on: chosen == m, onTap: () {
                chosen = m;
                picked = true;
                Navigator.pop(c);
              }),
          ]),
          const SizedBox(height: 8),
        ]),
      ),
      footer: Builder(
        builder: (c) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: GradBtn('فرز العمليات حسب', height: 40, width: double.infinity, onTap: () {
            order = true;
            Navigator.pop(c);
          }),
        ),
      ),
    );
    if (!mounted) return;
    if (picked) {
      method = chosen;
      await load();
      if (mounted) toast(context, 'تم الفرز حسب طريقة الدفع - ${chosen == null ? 'الكل' : payMethods[chosen!]}');
    } else if (order) {
      menuDialog(context, 'فرز العمليات حسب', [
        ('الأحدث أولاً', () => sortBy((a, b) => '${b['time']}'.compareTo('${a['time']}'))),
        ('الأقدم أولاً', () => sortBy((a, b) => '${a['time']}'.compareTo('${b['time']}'))),
        ('المبلغ الأكبر أولاً', () => sortBy((a, b) => (b['money'] as num).abs().compareTo((a['money'] as num).abs()))),
      ]);
    }
  }

  void sortBy(int Function(Map<String, Object?>, Map<String, Object?>) compare) => setState(() => rows = [...rows]..sort(compare));

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تقرير بحركة ${box['name']}',
        actions: [
          if (boxes.length > 1)
            _boxSwitch(boxes, box['_id'] as int, (x) {
              box = x;
              load();
            }),
          IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: printDialog),
        ],
        body: Column(children: [
          _balance((box['total'] as num?) ?? 0, boxCurrency(box), () {
            box = _nextBox(boxes, box);
            load();
          }),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: WField(hint: 'البحث بواسطة البيان', center: true, onChanged: (v) {
              q = v;
              load();
            }),
          ),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          // wider than a phone, dragged sideways, so that figures stay on one line
          Expanded(
            child: LayoutBuilder(
              builder: (_, size) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: size.maxWidth < 680 ? 680 : size.maxWidth,
                  height: size.maxHeight,
                  child: Column(children: [
          const THead(['التاريخ', 'العملية', 'البيان', 'المبلغ', 'الرصيد\nبعد العملية'], flex: [3, 2, 3, 3, 3]),
          Expanded(
            child: rows.isEmpty
                ? const Center(child: Text('لا توجد عمليات'))
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final m = (r['money'] as num).toDouble();
                      return TRow([
                        Text(when('${r['time']}'), style: const TextStyle(fontSize: 10)),
                        Text(m >= 0 ? 'إضافة' : 'خصم'),
                        Text(line(r), style: const TextStyle(fontSize: 11)),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: m == 0 ? const Color(0xFFE0E0E0) : m > 0 ? const Color(0xFF8EE08E) : const Color(0xFFF08A8A), borderRadius: BorderRadius.circular(8)),
                          child: oneLine(money(m.abs())),
                        ),
                        oneLine(money(r['moneyafter'] as num)),
                      ], flex: const [3, 2, 3, 3, 3], index: i, onTap: () => openMovement(context, r, load));
                    },
                  ),
          ),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// A figure that never wraps; a very long one shrinks to its column.
Widget oneLine(String text) => FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1, softWrap: false));

class BoxTransferScreen extends StatefulWidget {
  const BoxTransferScreen({super.key});
  @override
  State<BoxTransferScreen> createState() => _BoxTransferScreenState();
}

class _BoxTransferScreenState extends State<BoxTransferScreen> {
  List<Map<String, Object?>> boxes = [];
  Map<String, double> rates = {}; // value of one unit in the main currency
  int? from, to;
  final amount = TextEditingController();
  final rate = TextEditingController();
  DateTime date = DateTime.now();
  int method = 0;
  bool tried = false, busy = false;

  String? currencyOf(int? id) {
    final b = boxes.where((b) => b['_id'] == id).firstOrNull;
    return b == null ? null : boxCurrency(b);
  }

  bool get exchange => from != null && to != null && currencyOf(from) != currencyOf(to);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final b = await listBoxes();
    final c = await (await Db.get()).query('currencies');
    if (!mounted) return;
    setState(() {
      boxes = b;
      rates = {for (final r in c) '${r['name']}': (r['rate'] as num).toDouble(), Prefs.currency: 1};
    });
  }

  void choose(void Function() set) => setState(() {
        set();
        if (exchange) {
          final r = savedRate(currencyOf(from)!, currencyOf(to)!, rates);
          rate.text = r == null ? '' : r.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
        }
      });

  Widget pick(String label, int? v, void Function(int) on) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 90, child: Text(label)),
          Expanded(child: boxPill(boxes, v, (x) => choose(() => on(x)))),
          if (tried && (v == null || from == to)) const Icon(Icons.error_outline, color: C.red),
        ]),
      );

  Future<void> submit() async {
    setState(() => tried = true);
    shakeRequired();
    final v = num0(amount.text).toDouble();
    if (busy || from == null || to == null || from == to || v <= 0) return;
    if (exchange && num0(rate.text) <= 0) return;
    busy = true;
    try {
      await Svc.transferBetweenBoxes(from!, to!, v, rate: exchange ? num0(rate.text).toDouble() : 1, date: date, method: method);
      if (!mounted) return;
      toast(context, 'تمت العملية بنجاح');
      Navigator.pop(context);
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تحويل مبلغ من صندوق إلى آخر',
        body: ListView(padding: const EdgeInsets.all(10), children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: _card,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              pick('التحويل من :', from, (v) => from = v),
              pick('إلى :', to, (v) => to = v),
              WField(c: amount, hint: 'ادخل المبلغ المراد تحويله', number: true, center: true, error: tried && num0(amount.text) <= 0, onChanged: (_) => setState(() {})),
              if (exchange) WField(c: rate, label: 'كم يساوي 1 ${currencyOf(from)} بـ${currencyOf(to)}', number: true, center: true, error: tried && num0(rate.text) <= 0, onChanged: (_) => setState(() {})),
              const SizedBox(height: 10),
              DateAndMethod(date: date, method: method, onDate: (v) => setState(() => date = v), onMethod: (v) => setState(() => method = v)),
              const SizedBox(height: 12),
              GradBtn('إتمام العملية', height: 42, onTap: submit),
            ]),
          ),
        ]),
      );
}
