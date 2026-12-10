import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, Object?>> rows = [];
  DateTimeRange range = DateTimeRange(start: DateTime(DateTime.now().year, DateTime.now().month, 1), end: DateTime.now());

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('expenses',
        where: '(isArchived IS NULL OR isArchived = 0) AND time >= ? AND time < ?',
        whereArgs: [range.start.toIso8601String(), range.end.add(const Duration(days: 1)).toIso8601String()],
        orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  Future<void> add() async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    final boxes = await listBoxes();
    int? boxId = boxes.isEmpty ? null : boxes.first['_id'] as int;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('إضافة مصروف'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            field(amount, 'المبلغ', number: true),
            field(notes, 'البيان'),
            DropdownButtonFormField<int>(
              value: boxId,
              decoration: const InputDecoration(labelText: 'الصندوق'),
              items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
              onChanged: (v) => set(() => boxId = v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true && num0(amount.text) > 0 && boxId != null && notes.text.trim().isNotEmpty) {
      await Svc.addExpense(num0(amount.text), notes.text.trim(), boxId!);
      load();
    } else if (ok == true) {
      if (mounted) toast(context, 'أدخل المبلغ والبيان');
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (a, e) => a + ((e['money'] as num)).toDouble());
    return Scaffold(
      appBar: AppBar(title: const Text('المصروفات'), actions: [
        IconButton(
          icon: const Icon(Icons.date_range),
          onPressed: () async {
            final r = await pickRange(context, range);
            if (r != null) {
              range = r;
              load();
            }
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton(onPressed: add, child: const Icon(Icons.add)),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(10), child: Text('إجمالي المصروفات: ${moneyC(total)}', style: const TextStyle(fontWeight: FontWeight.bold))),
        Expanded(
          child: ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) => ListTile(
              title: Text('${rows[i]['notes']}'),
              subtitle: Text(fmtDate('${rows[i]['time']}')),
              trailing: Text(money(rows[i]['money'] as num), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ]),
    );
  }
}
