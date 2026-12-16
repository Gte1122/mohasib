import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// Add / edit sheet for an employee or a plain account. Returns true when saved.
Future<bool> _employeeSheet(BuildContext context, [Map<String, Object?>? emp]) async {
  var isEmp = emp == null || emp['isEmp'] != 0;
  var via = emp?['notifyVia'] == 'sms' ? 'sms' : 'whatsapp';
  final name = TextEditingController(text: '${emp?['name'] ?? ''}');
  final phone = TextEditingController(text: '${emp?['phone'] ?? ''}');
  final salary = TextEditingController(text: emp?['salary'] == null ? '' : '${emp!['salary']}');
  final code = TextEditingController(text: '${emp?['empCode'] ?? ''}');
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF19436E),
    builder: (c) => StatefulBuilder(
      builder: (c, set) => Padding(
        padding: EdgeInsets.fromLTRB(10, 10, 10, 16 + MediaQuery.of(c).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('${emp == null ? 'إضافة' : 'تعديل'} ${isEmp ? 'موظف' : 'حساب'}', style: const TextStyle(fontWeight: FontWeight.bold))),
              GradBtn('حفظ', height: 32, onTap: () {
                if (name.text.trim().isEmpty) return toast(context, 'أدخل الاسم');
                Navigator.pop(c, true);
              }),
            ]),
            if (emp == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  chipToggle('إضافة موظف', isEmp, () => set(() => isEmp = true)),
                  chipToggle('إضافة حساب', !isEmp, () => set(() => isEmp = false)),
                ]),
              ),
            const SizedBox(height: 6),
            WField(c: name, hint: isEmp ? 'اسم الموظف' : 'مثلًا: حساب الإيجار'),
            if (isEmp) ...[
              const SizedBox(height: 6),
              WField(c: phone, hint: 'رقم الجوال', number: true),
              const SizedBox(height: 6),
              WField(c: salary, hint: 'راتب الموظف', number: true),
              const SizedBox(height: 6),
              WField(c: code, hint: 'رمز الموظف (للحضور والانصراف)', number: true),
              const SizedBox(height: 8),
              const Text('إرسال الإشعارات عبر', style: TextStyle(fontSize: 12)),
              Row(children: [
                chipToggle('واتس اب', via == 'whatsapp', () => set(() => via = 'whatsapp')),
                chipToggle('رسائل نصية sms', via == 'sms', () => set(() => via = 'sms')),
              ]),
            ],
          ]),
        ),
      ),
    ),
  );
  if (ok != true) return false;
  final d = await Db.get();
  final row = {
    'isEmp': isEmp ? 1 : 0,
    'name': name.text.trim(),
    'phone': phone.text.trim(),
    'salary': isEmp ? num0(salary.text) : 0.0,
    'notifyVia': via,
    'empCode': code.text.trim(),
  };
  emp == null ? await d.insert('employee', row) : await d.update('employee', row, where: '_id = ?', whereArgs: [emp['_id']]);
  return true;
}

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

  Future<void> add() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    if (await _employeeSheet(context)) load();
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
        const THead(['الاسم', 'الراتب']),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => TRow([
              Text('${list[i]['name']}'),
              Text(list[i]['isEmp'] == 0 ? 'حساب' : moneyC(list[i]['salary'] as num?)),
            ], index: i, onTap: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeDetail(emp: list[i])));
              load();
            }),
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
    if (await _employeeSheet(context, emp)) load();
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
