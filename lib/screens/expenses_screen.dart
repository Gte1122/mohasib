import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'employees_screen.dart';

/// "تسجيل مصروف جديد" form + shortcuts, like the original.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final notes = TextEditingController();
  final amount = TextEditingController();
  DateTime date = DateTime.now();
  List<Map<String, Object?>> boxes = [];
  int? boxId;

  @override
  void initState() {
    super.initState();
    listBoxes().then((b) => mounted ? setState(() { boxes = b; boxId = b.isEmpty ? null : b.first['_id'] as int; }) : null);
  }

  @override
  Widget build(BuildContext context) {
    final box = boxes.where((b) => b['_id'] == boxId).toList();
    return AppPage(
      title: box.isEmpty ? 'المصروفات' : 'مصروفات ${box.first['name']}',
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.request_quote, size: 70, color: Color(0xFF5BA55B)),
            const Center(child: Text('تسجيل مصروف جديد', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold))),
            const SizedBox(height: 8),
            Row(children: [
              const Text('خصم من :', style: TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: boxId,
                isDense: true,
                dropdownColor: Colors.white,
                style: const TextStyle(color: Colors.black87, fontSize: 12),
                items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
                onChanged: (v) => setState(() => boxId = v),
              ),
            ]),
            WField(c: notes, label: 'البيان', hint: 'مثل: فاتورة كهرباء راتب عامل'),
            WField(c: amount, label: 'المبلغ', hint: 'المبلغ بالريال', number: true),
            Row(children: [
              GradBtn('${date.day}-${date.month}-${date.year}', height: 30, onTap: () async {
                final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                if (d != null) setState(() => date = d);
              }),
              const Spacer(),
              const Text('التاريخ', style: TextStyle(color: Colors.black54, fontSize: 12)),
            ]),
            const SizedBox(height: 10),
            GradBtn('حفظ', height: 42, onTap: () async {
              if (boxId == null || num0(amount.text) <= 0 || notes.text.trim().isEmpty) return toast(context, 'أدخل البيان والمبلغ');
              await Svc.addExpense(num0(amount.text), notes.text.trim(), boxId!);
              notes.clear();
              amount.clear();
              if (mounted) toast(context, 'تم حفظ المصروف');
            }),
          ]),
        ),
        const SizedBox(height: 10),
        GradBtn('تقرير بالمصروفات', height: 42, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesReport()))),
        const SizedBox(height: 8),
        GradBtn('شؤون الموظفين', height: 42, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EmployeesScreen()))),
      ]),
    );
  }
}

class ExpensesReport extends StatefulWidget {
  const ExpensesReport({super.key});
  @override
  State<ExpensesReport> createState() => _ExpensesReportState();
}

class _ExpensesReportState extends State<ExpensesReport> {
  List<Map<String, Object?>> rows = [];
  DateTimeRange? range;

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('expenses',
        where: range == null ? '(isArchived IS NULL OR isArchived = 0)' : '(isArchived IS NULL OR isArchived = 0) AND time >= ? AND time < ?',
        whereArgs: range == null ? null : [range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()],
        orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (a, e) => a + (e['money'] as num).toDouble());
    return AppPage(
      title: 'تقرير المصروفات',
      body: Column(children: [
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Text('إجمالي المصروفات: ${moneyC(total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const THead(['المبلغ', 'التاريخ', 'البيان']),
        Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => TRow([Text(money(rows[i]['money'] as num)), Text(fmtDate('${rows[i]['time']}').substring(0, 10)), Text('${rows[i]['notes']}')], index: i))),
      ]),
    );
  }
}
