import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'employee_form.dart';

/// Amount, notes and money box for one payment voucher.
Future<({double amount, String notes, int box})?> _payDialog(BuildContext context, String title) async {
  final boxes = await listBoxes();
  if (boxes.isEmpty || !context.mounted) return null;
  var box = boxes.first['_id'] as int;
  final amount = TextEditingController();
  final notes = TextEditingController();
  final ok = await appDialog(
    context,
    title,
    ok: 'صرف',
    content: StatefulBuilder(
      builder: (c, set) => SizedBox(
        width: 300,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButton<int>(
            value: box,
            isExpanded: true,
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87, fontSize: 13),
            items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('خصم من: ${b['name']}'))],
            onChanged: (v) => set(() => box = v!),
          ),
          WField(c: amount, hint: 'المبلغ', number: true),
          const SizedBox(height: 6),
          WField(c: notes, hint: 'البيان'),
        ]),
      ),
    ),
  );
  if (!ok || num0(amount.text) <= 0) return null;
  return (amount: num0(amount.text), notes: notes.text.trim(), box: box);
}

class EmployeesScreen extends StatefulWidget {
  const EmployeesScreen({super.key});
  @override
  State<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends State<EmployeesScreen> {
  List<Map<String, Object?>> rows = [];
  String q = '';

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

  Future<void> openForm([Map<String, Object?>? emp]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EmployeeForm(emp: emp)));
    if (saved == true) load();
  }

  Future<void> edit(Map<String, Object?> emp) async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    await openForm(emp);
  }

  /// «تعيين / إلغاء التعيين» as the current user, confirmed by the employee's code.
  Future<void> assign(Map<String, Object?> emp) async {
    final saved = '${emp['empCode'] ?? ''}';
    if (saved.isEmpty) return toast(context, 'أضف رمزًا لهذا الموظف أولًا');
    final code = TextEditingController();
    if (!await appDialog(context, 'أدخل رمز الموظف ${emp['name']}', ok: 'متابعة', cancel: 'رجوع', content: WField(c: code, number: true, center: true, autofocus: true)) || !mounted) return;
    if (code.text.trim() != saved) return toast(context, 'رمز الموظف غير صحيح');
    final was = Prefs.i('currentEmp', 0) == emp['_id'];
    await Prefs.setI('currentEmp', was ? 0 : emp['_id'] as int);
    await Prefs.setS('currentEmpName', was ? '' : '${emp['name']}');
    if (!mounted) return;
    setState(() {});
    toast(context, was ? 'تم إلغاء تعيين الموظف' : 'تم تعيين ${emp['name']} كمستخدم حالي');
  }

  Future<void> removeRow(Map<String, Object?> emp) async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    if (!await appDialog(context, 'حذف الموظف ${emp['name']} وكافة بياناته', ok: 'حذف', cancel: 'رجوع') || !mounted) return;
    final d = await Db.get();
    // the money already paid stays in the box history
    await d.delete('employee', where: '_id = ?', whereArgs: [emp['_id']]);
    load();
  }

  Future<void> add() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    await openForm();
  }

  /// Ticks a group of employees; accounts are left out since they have no attendance.
  Future<List<Map<String, Object?>>> pickEmployees(String title) async {
    final staff = rows.where((e) => e['isEmp'] != 0).toList();
    if (staff.isEmpty) {
      toast(context, 'أضف موظفًا أولًا');
      return [];
    }
    final picked = <Object?>{};
    final ok = await appDialog(
      context,
      title,
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(
          width: 300,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final e in staff)
              CheckboxListTile(
                dense: true,
                value: picked.contains(e['_id']),
                title: Text('${e['name']}', style: const TextStyle(color: Colors.black87)),
                onChanged: (v) => set(() => v == true ? picked.add(e['_id']) : picked.remove(e['_id'])),
              ),
          ]),
        ),
      ),
    );
    return ok ? staff.where((e) => picked.contains(e['_id'])).toList() : [];
  }

  Future<void> payMany() async {
    final staff = await pickEmployees('سند صرف متعدد');
    if (staff.isEmpty || !mounted) return;
    final p = await _payDialog(context, 'المبلغ لكل موظف (${staff.length})');
    if (p == null) return;
    for (final e in staff) {
      await Svc.employeePay(e['_id'] as int, p.amount, p.box, p.notes);
    }
    if (mounted) toast(context, 'تم الصرف لعدد ${staff.length}');
  }

  Future<void> absentMany() async {
    final staff = await pickEmployees('تغييب مجموعة من الموظفين');
    if (staff.isEmpty) return;
    for (final e in staff) {
      await Svc.employeeAbsent(e['_id'] as int);
    }
    if (mounted) toast(context, 'تم تسجيل غياب اليوم لعدد ${staff.length}');
  }

  @override
  Widget build(BuildContext context) {
    final list = rows.where((e) => '${e['name']}'.contains(q)).toList();
    return AppPage(
      title: 'شؤون الموظفين والحسابات',
      actions: [
        IconButton(tooltip: 'إضافة', icon: const Icon(Icons.add), onPressed: add),
        IconButton(
          tooltip: 'تحديد مجموعة',
          icon: const Icon(Icons.more_vert),
          onPressed: () => menuDialog(context, 'لتحديد مجموعة من الموظفين', [('سند صرف متعدد', payMany), ('تغييب مجموعة من الموظفين', absentMany)]),
        ),
      ],
      body: Column(children: [
        Text('العدد : ${rows.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Padding(
          padding: const EdgeInsets.all(8),
          child: WField(hint: 'البحث باسم الحساب', prefix: const Icon(Icons.search, color: Colors.black38, size: 18), onChanged: (v) => setState(() => q = v)),
        ),
        const THead(['تعديل', 'الاسم', 'تعيين كمُستخدم']),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => GestureDetector(
              onLongPress: () => removeRow(list[i]),
              child: TRow([
                IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit, size: 18, color: Colors.black87), onPressed: () => edit(list[i])),
                Text('${list[i]['name']}'),
                list[i]['isEmp'] == 0
                    ? const SizedBox.shrink()
                    : GradBtn(Prefs.i('currentEmp', 0) == list[i]['_id'] ? 'إلغاء التعيين' : 'تعيين', height: 30, onTap: () => assign(list[i])),
              ], index: i, onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeDetail(emp: list[i])));
                load();
              }),
            ),
          ),
        ),
      ]),
    );
  }
}

class EmployeeDetail extends StatefulWidget {
  final Map<String, Object?> emp;
  const EmployeeDetail({super.key, required this.emp});
  @override
  State<EmployeeDetail> createState() => _EmployeeDetailState();
}

class _EmployeeDetailState extends State<EmployeeDetail> {
  late Map<String, Object?> emp = widget.emp;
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
    final e = await d.query('employee', where: '_id = ?', whereArgs: [widget.emp['_id']]);
    final r = await d.query('employeeTrans', where: 'employeeId = ?', whereArgs: [widget.emp['_id']], orderBy: '_id DESC');
    final month = r.where((e) => '${e['time']}'.compareTo(monthStart) >= 0);
    if (mounted) {
      setState(() {
        if (e.isNotEmpty) emp = e.first;
        rows = r;
        advances = month.where((e) => e['isAbsent'] == 0).fold<double>(0, (a, e) => a + ((e['money'] as num?) ?? 0).toDouble());
        absentDays = month.where((e) => e['isAbsent'] == 1).length;
      });
    }
  }

  Future<void> pay() async {
    final p = await _payDialog(context, 'صرف سحبية / راتب');
    if (p == null) return;
    await Svc.employeePay(emp['_id'] as int, p.amount, p.box, p.notes);
    await load();
    await notifyEmployeePay(emp, p.amount);
  }

  Future<void> edit() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EmployeeForm(emp: emp)));
    if (saved == true) load();
  }

  Future<void> remove() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    if (!await appDialog(context, 'حذف ${emp['name']}؟', content: const Text('المبالغ المصروفة سابقًا تبقى في حركة الصندوق.'))) return;
    final d = await Db.get();
    await d.delete('employee', where: '_id = ?', whereArgs: [emp['_id']]);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEmp = emp['isEmp'] != 0;
    final salary = (emp['salary'] as num?)?.toDouble() ?? 0;
    final due = salary - advances - absentDays * salary / 30;
    return AppPage(
      title: '${emp['name']}',
      actions: [
        if (isEmp)
          IconButton(
            icon: const Icon(Icons.event_busy),
            tooltip: 'تغييب اليوم',
            onPressed: () async {
              if (!await appDialog(context, 'تسجيل غياب اليوم؟')) return;
              await Svc.employeeAbsent(emp['_id'] as int);
              load();
            },
          ),
        IconButton(tooltip: 'تعديل', icon: const Icon(Icons.edit), onPressed: edit),
        IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete), onPressed: remove),
      ],
      fab: FloatingActionButton.extended(backgroundColor: C.blue, onPressed: pay, icon: const Icon(Icons.payments), label: const Text('صرف')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: isEmp
              ? Column(children: [
                  StatCard('الراتب المستحق هذا الشهر (بعد السحبيات والغياب)', moneyC(due)),
                  Row(children: [
                    Expanded(child: StatCard('سحبيات الشهر', moneyC(advances))),
                    const SizedBox(width: 8),
                    Expanded(child: StatCard('أيام الغياب', '$absentDays')),
                  ]),
                ])
              : StatCard('إجمالي المصروف', moneyC(rows.fold<double>(0, (a, e) => a + ((e['money'] as num?) ?? 0).toDouble()))),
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
