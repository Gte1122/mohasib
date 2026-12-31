import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';
import 'employee_form.dart';
import 'employee_screens.dart';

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
    if (!await navyDialog(context, 'أدخل رمز الموظف ${emp['name']}', ok: 'متابعة', cancel: 'رجوع', content: WField(c: code, number: true, center: true, autofocus: true)) || !mounted) return;
    if (code.text.trim() != saved) return blockToast(context, 'رمز الموظف غير صحيح');
    final was = Prefs.i('currentEmp', 0) == emp['_id'];
    if (was && Prefs.b('lockUnassign') && (!mounted || !await unlock(context))) return;
    await Prefs.setI('currentEmp', was ? 0 : emp['_id'] as int);
    await Prefs.setS('currentEmpName', was ? '' : '${emp['name']}');
    Prefs.cashier = was ? '' : '${emp['name']}';
    // no saved list means the account predates permissions: everything allowed
    await Prefs.setS('currentEmpPerms', was ? '' : '${emp['perms'] ?? employeePerms.join('|')}');
    if (!mounted) return;
    setState(() {});
    toast(context, was ? 'تم إلغاء تعيين الموظف' : 'تم تعيين ${emp['name']} كمستخدم حالي');
  }

  Future<void> removeRow(Map<String, Object?> emp) async {
    if (!await guard(context, 'lockEmployeeDelete') || !mounted) return;
    if (!await navyDialog(context, 'حذف الموظف ${emp['name']} وكافة بياناته', ok: 'حذف', cancel: 'رجوع') || !mounted) return;
    final d = await Db.get();
    // the money already paid stays in the box history
    await d.delete('employee', where: '_id = ?', whereArgs: [emp['_id']]);
    load();
  }

  Future<void> add() async {
    if (!await guard(context, 'lockEmployees') || !mounted) return;
    await openForm();
  }

  Future<void> payMany() async {
    if (rows.isEmpty) return toast(context, 'أضف موظفًا أولًا');
    await Navigator.push(context, MaterialPageRoute(builder: (_) => MultiPay(staff: rows)));
    load();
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
          onPressed: () => menuDialog(context, 'لتحديد مجموعة من الموظفين', [('سند صرف متعدد', payMany), ('تغييب مجموعة من الموظفين', () => absentMany(context, rows))]),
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
              ], index: i, divider: true, onTap: () async {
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
