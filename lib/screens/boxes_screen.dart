import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// Money boxes with the default one first. With multiple boxes switched off only
/// the default is offered, unless [all] asks for the balances of every box.
Future<List<Map<String, Object?>>> listBoxes({bool all = false}) async {
  final rows = await (await Db.get()).query('moneyboxes', orderBy: '_id');
  final def = Prefs.i('defaultBox');
  final sorted = [...rows.where((b) => b['_id'] == def), ...rows.where((b) => b['_id'] != def)];
  return all || Prefs.b('multiBox', true) ? sorted : sorted.take(1).toList();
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

class BoxesScreen extends StatefulWidget {
  const BoxesScreen({super.key});
  @override
  State<BoxesScreen> createState() => _BoxesScreenState();
}

class _BoxesScreenState extends State<BoxesScreen> {
  List<Map<String, Object?>> boxes = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final b = await listBoxes(all: true);
    if (mounted) setState(() => boxes = b);
  }

  @override
  Widget build(BuildContext context) {
    final totals = <String, double>{};
    for (final b in boxes) {
      totals[boxCurrency(b)] = (totals[boxCurrency(b)] ?? 0) + ((b['total'] as num?) ?? 0).toDouble();
    }
    return AppPage(
      title: 'الصناديق',
      actions: [
        if (Prefs.b('multiBox', true)) IconButton(
          tooltip: 'تحويل بين الصناديق',
          icon: const Icon(Icons.swap_horiz),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const BoxTransferScreen()));
            load();
          },
        ),
      ],
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: Row(children: [const Text('إجمالي الرصيد', style: TextStyle(color: Colors.black87)), const Spacer(), Text(totals.entries.map((t) => '${money(t.value)} ${t.key}').join('\n'), style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold))]),
        ),
        for (final b in boxes)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: ListTile(
              leading: const Icon(Icons.lock, color: Color(0xFF6B6B7B)),
              title: Text('${b['name']}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
              trailing: Text('${money(b['total'] as num?)} ${boxCurrency(b)}', style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold)),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoxMovements(box: b))),
            ),
          ),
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
  List<Map<String, Object?>> rows = [];
  DateTimeRange? range;
  String q = '';
  double balance = 0;

  Future<void> load() async {
    final d = await Db.get();
    final w = StringBuffer('boxId = ? AND notes_or_process LIKE ?'.replaceFirst('notes_or_process', "(COALESCE(notes,'') || process)"));
    final args = <Object?>[widget.box['_id'], '%$q%'];
    if (range != null) {
      w.write(' AND time >= ? AND time < ?');
      args.addAll([range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()]);
    }
    final r = await d.query('moneybox', where: w.toString(), whereArgs: args, orderBy: '_id DESC');
    final b = await d.query('moneyboxes', where: '_id = ?', whereArgs: [widget.box['_id']]);
    if (mounted) setState(() { rows = r; balance = (b.first['total'] as num?)?.toDouble() ?? 0; });
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  void printDialog() {
    Future<void> make({required bool preview, bool image = false}) => PdfService.report('تقرير بحركة ${widget.box['name']}', [
          'العملية',
          'المبلغ',
          'الإجمالي بعد العملية',
          'التاريخ',
          'البيان'
        ], [
          for (final r in rows)
            [
              (r['money'] as num) >= 0 ? 'إضافة' : 'خصم',
              money(r['money'] as num),
              money(r['moneyafter'] as num),
              fmtDate('${r['time']}').substring(0, 10),
              '${r['process']}${(r['notes'] ?? '').toString().isEmpty ? '' : ' : ${r['notes']}'}',
            ]
        ], preview: preview, image: image);
    menuDialog(context, 'طباعة التقرير', [
      ('عرض التقرير PDF', () => make(preview: true)),
      ('مشاركة التقرير PDF', () => make(preview: false)),
      ('مشاركة التقرير كصورة', () => make(preview: false, image: true)),
    ]);
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تقرير بحركة ${widget.box['name']}',
        actions: [IconButton(tooltip: 'طباعة', icon: const Icon(Icons.picture_as_pdf), onPressed: printDialog)],
        body: Column(children: [
          Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: Text('${money(balance)} ${boxCurrency(widget.box)}', style: TextStyle(color: balance < 0 ? Colors.red : Colors.black87, fontWeight: FontWeight.bold)),
          ),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: WField(hint: 'البحث بواسطة البيان', fill: Colors.white, prefix: const Icon(Icons.search, color: Colors.black38, size: 18), onChanged: (v) {
              q = v;
              load();
            }),
          ),
          const SizedBox(height: 6),
          const THead(['العملية', 'المبلغ', 'الإجمالي بعد', 'التاريخ', 'البيان'], flex: [1, 1, 1, 1, 2]),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                final m = (r['money'] as num).toDouble();
                return TRow([
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), color: m >= 0 ? const Color(0xFF8EE08E) : const Color(0xFFF08A8A), child: Text(m >= 0 ? 'إضافة' : 'خصم')),
                  Text(money(m)),
                  Text(money(r['moneyafter'] as num)),
                  Text(fmtDate('${r['time']}').substring(0, 10), style: const TextStyle(fontSize: 10)),
                  Text('${r['process']}${(r['notes'] ?? '').toString().isEmpty ? '' : ' : ${r['notes']}'}', style: const TextStyle(fontSize: 11)),
                ], flex: const [1, 1, 1, 1, 2], index: i);
              },
            ),
          ),
        ]),
      );
}

class BoxTransferScreen extends StatefulWidget {
  const BoxTransferScreen({super.key});
  @override
  State<BoxTransferScreen> createState() => _BoxTransferScreenState();
}

class _BoxTransferScreenState extends State<BoxTransferScreen> {
  List<Map<String, Object?>> boxes = [];
  int? from, to;
  final amount = TextEditingController();
  final rate = TextEditingController();
  DateTime date = DateTime.now();

  String? currencyOf(int? id) {
    for (final b in boxes) {
      if (b['_id'] == id) return boxCurrency(b);
    }
    return null;
  }

  bool get exchange => from != null && to != null && currencyOf(from) != currencyOf(to);

  @override
  void initState() {
    super.initState();
    listBoxes().then((b) => mounted ? setState(() => boxes = b) : null);
  }

  Widget pick(String label, int? v, void Function(int?) on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), decoration: BoxDecoration(color: Colors.grey.shade700, borderRadius: BorderRadius.circular(14)), child: Text(label, style: const TextStyle(fontSize: 12))),
        const SizedBox(height: 4),
        DropdownButtonFormField<int>(
          value: v,
          isDense: true,
          dropdownColor: Colors.white,
          hint: const Text('اضغط لاختيار صندوق', style: TextStyle(color: Colors.black54, fontSize: 12)),
          style: const TextStyle(color: Colors.black87, fontSize: 13),
          decoration: InputDecoration(filled: true, fillColor: const Color(0xFFD6E8FA), isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none)),
          items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
          onChanged: on,
        ),
      ]);

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تحويل مبلغ من صندوق إلى آخر',
        body: ListView(padding: const EdgeInsets.all(10), children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              pick('التحويل من الصندوق :', from, (v) => setState(() => from = v)),
              const SizedBox(height: 10),
              pick('إلى الصندوق :', to, (v) => setState(() => to = v)),
              const SizedBox(height: 10),
              WField(c: amount, hint: 'ادخل المبلغ المراد تحويله', number: true),
              if (exchange) ...[
                const SizedBox(height: 6),
                WField(c: rate, hint: 'كم يساوي 1 ${currencyOf(from)} بالـ${currencyOf(to)}', number: true),
              ],
              const SizedBox(height: 8),
              Row(children: [
                GradBtn('${date.day}-${date.month}-${date.year}', height: 28, onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                  if (d != null) setState(() => date = d);
                }),
                const Spacer(),
                const Text('التاريخ', style: TextStyle(color: Colors.black54)),
              ]),
              const SizedBox(height: 10),
              GradBtn('إتمام العملية', height: 42, onTap: () async {
                if (from == null || to == null || from == to || num0(amount.text) <= 0) return toast(context, 'اختر صندوقين مختلفين وأدخل المبلغ');
                if (exchange && num0(rate.text) <= 0) return toast(context, 'أدخل سعر التحويل');
                if (!await appDialog(context, 'اتمام العملية')) return;
                await Svc.transferBetweenBoxes(from!, to!, num0(amount.text), rate: exchange ? num0(rate.text) : 1, date: date);
                if (mounted) Navigator.pop(context);
              }),
            ]),
          ),
        ]),
      );
}
