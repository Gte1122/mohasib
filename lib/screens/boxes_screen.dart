import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

Future<List<Map<String, Object?>>> listBoxes() async => (await Db.get()).query('moneyboxes', orderBy: '_id');

Future<int?> defaultBoxId() async {
  final b = await listBoxes();
  return b.isEmpty ? null : b.first['_id'] as int;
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
    final b = await listBoxes();
    if (mounted) setState(() => boxes = b);
  }

  @override
  Widget build(BuildContext context) {
    final total = boxes.fold<double>(0, (a, e) => a + ((e['total'] as num?) ?? 0).toDouble());
    return AppPage(
      title: 'الصناديق',
      actions: [
        IconButton(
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
          child: Row(children: [const Text('إجمالي الرصيد', style: TextStyle(color: Colors.black87)), const Spacer(), Text(moneyC(total), style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold))]),
        ),
        for (final b in boxes)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: ListTile(
              leading: const Icon(Icons.lock, color: Color(0xFF6B6B7B)),
              title: Text('${b['name']}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
              trailing: Text(moneyC(b['total'] as num?), style: const TextStyle(color: C.blue, fontWeight: FontWeight.bold)),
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

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تقرير بحركة ${widget.box['name']}',
        body: Column(children: [
          Container(
            margin: const EdgeInsets.all(8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
            child: Text('${money(balance)} ${'ريال'}', style: TextStyle(color: balance < 0 ? Colors.red : Colors.black87, fontWeight: FontWeight.bold)),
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
  DateTime date = DateTime.now();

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
                if (!await appDialog(context, 'اتمام العملية')) return;
                await Svc.transferBetweenBoxes(from!, to!, num0(amount.text));
                if (mounted) Navigator.pop(context);
              }),
            ]),
          ),
        ]),
      );
}
