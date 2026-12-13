import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});
  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  List<Map<String, Object?>> rows = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('employee', orderBy: 'name COLLATE NOCASE');
    if (mounted) setState(() => rows = r);
  }

  Future<void> add() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    final name = TextEditingController();
    final phone = TextEditingController();
    final salary = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة موظف'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          field(name, 'اسم الموظف'),
          field(phone, 'الهاتف'),
          field(salary, 'الراتب الشهري', number: true),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final d = await Db.get();
      await d.insert('employee', {'isEmp': 1, 'name': name.text.trim(), 'phone': phone.text.trim(), 'salary': num0(salary.text)});
      load();
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'شؤون الموظفين والحسابات',
        fab: FloatingActionButton(backgroundColor: C.blue, onPressed: add, child: const Icon(Icons.person_add, color: Colors.white)),
        body: Column(children: [
          const THead(['الراتب', 'اسم الموظف']),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TRow([Text(moneyC(rows[i]['salary'] as num?)), Text('${rows[i]['name']}')], index: i, onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeDetail(emp: rows[i])));
                load();
              }),
            ),
          ),
        ]),
      );
}

class EmployeeDetail extends StatefulWidget {
  final Map<String, Object?> emp;
  const EmployeeDetail({super.key, required this.emp});
  @override
  State<EmployeeDetail> createState() => _EmployeeDetailState();
}

class _EmployeeDetailState extends State<EmployeeDetail> {
  List<Map<String, Object?>> rows = [];
  double advances = 0;
  int absentDays = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1).toIso8601String();
    final r = await d.query('employeeTrans', where: 'employeeId = ?', whereArgs: [widget.emp['_id']], orderBy: '_id DESC');
    final month = r.where((e) => '${e['time']}'.compareTo(monthStart) >= 0);
    if (mounted) {
      setState(() {
        rows = r;
        advances = month.where((e) => e['isAbsent'] == 0).fold<double>(0, (a, e) => a + ((e['money'] as num?) ?? 0).toDouble());
        absentDays = month.where((e) => e['isAbsent'] == 1).length;
      });
    }
  }

  Future<void> pay() async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('صرف سحبية / راتب'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [field(amount, 'المبلغ', number: true), field(notes, 'ملاحظات')]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('صرف')),
        ],
      ),
    );
    final box = await defaultBoxId();
    if (ok == true && num0(amount.text) > 0 && box != null) {
      await Svc.employeePay(widget.emp['_id'] as int, num0(amount.text), box, notes.text);
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final salary = (widget.emp['salary'] as num?)?.toDouble() ?? 0;
    final daily = salary / 30;
    final due = salary - advances - absentDays * daily;
    return AppPage(
      title: '${widget.emp['name']}',
      actions: [
        IconButton(
          icon: const Icon(Icons.event_busy),
          tooltip: 'تغييب اليوم',
          onPressed: () async {
            await Svc.employeeAbsent(widget.emp['_id'] as int);
            load();
          },
        ),
      ],
      fab: FloatingActionButton.extended(backgroundColor: C.blue, onPressed: pay, icon: const Icon(Icons.payments), label: const Text('صرف')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            StatCard('الراتب المستحق هذا الشهر (بعد السحبيات والغياب)', moneyC(due)),
            Row(children: [
              Expanded(child: StatCard('سحبيات الشهر', moneyC(advances))),
              const SizedBox(width: 8),
              Expanded(child: StatCard('أيام الغياب', '$absentDays')),
            ]),
          ]),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) => ListTile(
              dense: true,
              leading: Icon(rows[i]['isAbsent'] == 1 ? Icons.event_busy : Icons.payments),
              title: Text(rows[i]['isAbsent'] == 1 ? 'غياب' : moneyC(rows[i]['money'] as num?)),
              subtitle: Text(fmtDate('${rows[i]['time']}') + ((rows[i]['notes'] ?? '').toString().isEmpty ? '' : '  •  ${rows[i]['notes']}')),
            ),
          ),
        ),
      ]),
    );
  }
}
