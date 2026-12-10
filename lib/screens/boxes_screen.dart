import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../widgets.dart';

Future<List<Map<String, Object?>>> listBoxes() async =>
    (await Db.get()).query('moneyboxes', orderBy: '_id');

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

  Future<void> addBox() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة صندوق / بنك'),
        content: field(name, 'اسم الصندوق'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    if (boxes.any((b) => b['name'] == name.text.trim())) return toast(context, 'اسم الصندوق موجود مسبقًا!');
    final d = await Db.get();
    await d.insert('moneyboxes', {'name': name.text.trim(), 'currency': '', 'total': 0});
    load();
  }

  Future<void> transfer() async {
    if (boxes.length < 2) return toast(context, 'أضف صندوقًا ثانيًا أولاً');
    int from = boxes[0]['_id'] as int, to = boxes[1]['_id'] as int;
    final amount = TextEditingController();
    final rate = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('تحويل بين الصناديق'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<int>(
              value: from,
              decoration: const InputDecoration(labelText: 'من الصندوق'),
              items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
              onChanged: (v) => set(() => from = v!),
            ),
            DropdownButtonFormField<int>(
              value: to,
              decoration: const InputDecoration(labelText: 'إلى الصندوق'),
              items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
              onChanged: (v) => set(() => to = v!),
            ),
            field(amount, 'المبلغ', number: true),
            field(rate, 'سعر التحويل', number: true),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تحويل')),
          ],
        ),
      ),
    );
    if (ok == true && from != to && num0(amount.text) > 0) {
      await Svc.transferBetweenBoxes(from, to, num0(amount.text), rate: num0(rate.text) == 0 ? 1 : num0(rate.text));
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = boxes.fold<double>(0, (a, e) => a + (((e['total'] as num?) ?? 0)).toDouble());
    return Scaffold(
      appBar: AppBar(title: const Text('الصناديق'), actions: [
        IconButton(icon: const Icon(Icons.swap_horiz), tooltip: 'تحويل', onPressed: transfer),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: addBox, child: const Icon(Icons.add)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        StatCard('إجمالي الرصيد', moneyC(total)),
        for (final b in boxes)
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet),
              title: Text('${b['name']}'),
              trailing: Text(moneyC(b['total'] as num?), style: const TextStyle(fontWeight: FontWeight.bold)),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BoxMovements(box: b))),
            ),
          ),
      ]),
    );
  }
}

class BoxMovements extends StatelessWidget {
  final Map<String, Object?> box;
  const BoxMovements({super.key, required this.box});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('حركة ${box['name']}')),
        body: FutureBuilder<List<Map<String, Object?>>>(
          future: Db.get().then((d) => d.query('moneybox', where: 'boxId = ?', whereArgs: [box['_id']], orderBy: '_id DESC')),
          builder: (_, s) {
            final rows = s.data ?? [];
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final r = rows[i];
                final m = (r['money'] as num).toDouble();
                return ListTile(
                  dense: true,
                  title: Text('${r['process']}'),
                  subtitle: Text(fmtDate('${r['time']}') + ((r['notes'] ?? '').toString().isEmpty ? '' : '  •  ${r['notes']}')),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${m >= 0 ? '+' : ''}${money(m)}', style: TextStyle(color: m >= 0 ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
                    Text('الرصيد ${money(r['moneyafter'] as num)}', style: const TextStyle(fontSize: 11)),
                  ]),
                );
              },
            );
          },
        ),
      );
}
