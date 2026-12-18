import 'package:flutter/material.dart';
import '../db.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

const employeePerms = [
  'عرض فواتير المبيعات', 'إنشاء فاتورة مبيعات', 'تعديل فاتورة مبيعات', 'حذف فاتورة مبيعات',
  'عرض فواتير المشتريات', 'إنشاء فاتورة مشتريات', 'تعديل فاتورة مشتريات', 'حذف فاتورة مشتريات',
  'عرض العملاء', 'إضافة / تعديل العملاء', 'حذف العملاء',
  'عرض الموردين', 'إضافة / تعديل الموردين', 'حذف الموردين',
  'عرض الموظفين', 'إضافة / تعديل الموظفين', 'حذف الموظفين', 'إضافة سندات الموظفين',
  'عرض الأصناف', 'إضافة / تعديل الأصناف', 'حذف الأصناف',
  'إنشاء السندات', 'حذف وتعديل السندات',
  'عرض الصندوق', 'حذف تقرير الصندوق', 'عرض المصروفات', 'حذف المصروفات وسندات الموظفين',
  'عرض التقارير', 'عرض أرباح فواتير المبيعات',
  'تعديل سعر شراء الصنف في فواتير المشتريات', 'تعديل سعر بيع الصنف في فواتير المبيعات',
  'السماح بالخصومات عند عملية البيع', 'استعادة البيانات من درايف', 'عرض الإعدادات', 'عرض الصيانة', 'إنشاء طلب صيانة',
];

/// «إضافة بيانات الموظف / الحساب». Pops true when saved.
class EmployeeForm extends StatefulWidget {
  final Map<String, Object?>? emp;
  const EmployeeForm({super.key, this.emp});
  @override
  State<EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends State<EmployeeForm> {
  late final Map<String, Object?>? emp = widget.emp;
  late bool isEmp = emp == null || emp!['isEmp'] != 0;
  late String via = emp?['notifyVia'] == 'sms' ? 'sms' : 'whatsapp';
  late String currency = '${emp?['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${emp!['currency']}';
  late final name = TextEditingController(text: '${emp?['name'] ?? ''}');
  late final phone = TextEditingController(text: '${emp?['phone'] ?? ''}');
  late final salary = TextEditingController(text: emp?['salary'] == null || emp!['salary'] == 0 ? '' : money(emp!['salary'] as num).replaceAll(',', ''));
  late final code = TextEditingController(text: '${emp?['empCode'] ?? ''}');
  // a new employee starts with everything allowed
  late final perms = emp?['perms'] == null ? employeePerms.toSet() : '${emp!['perms']}'.split('|').where((p) => p.isNotEmpty).toSet();
  bool tried = false, busy = false;

  Future<void> save() async {
    setState(() => tried = true);
    if (busy || name.text.trim().isEmpty) return;
    busy = true;
    final d = await Db.get();
    final row = {
      'isEmp': isEmp ? 1 : 0,
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'salary': isEmp ? num0(salary.text) : 0.0,
      'currency': currency == Prefs.currency ? '' : currency,
      'notifyVia': via,
      'empCode': code.text.trim(),
      'perms': perms.join('|'),
    };
    emp == null ? await d.insert('employee', row) : await d.update('employee', row, where: '_id = ?', whereArgs: [emp!['_id']]);
    if (!mounted) return;
    toast(context, emp == null ? 'تمت الإضافة بنجاح' : 'تم حفظ التعديلات');
    Navigator.pop(context, true);
  }

  Widget check(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.all(3),
        child: GradBtn(label, height: 36, width: double.infinity, outlined: true, on: on, icon: on ? Icons.check_box : Icons.check_box_outline_blank, onTap: onTap),
      );

  @override
  Widget build(BuildContext context) {
    final who = isEmp ? 'الموظف' : 'الحساب';
    return AppPage(
      title: '${emp == null ? 'إضافة' : 'تعديل'} بيانات $who',
      actions: [IconButton(tooltip: 'حفظ', icon: const Icon(Icons.save), onPressed: save)],
      body: ListView(padding: const EdgeInsets.all(10), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.card, border: Border.all(color: Colors.white10), borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('نوع الحساب :'),
            Row(children: [
              Expanded(child: check('موظف', isEmp, () => setState(() => isEmp = true))),
              Expanded(child: check('حساب المصروفات', !isEmp, () => setState(() => isEmp = false))),
            ]),
            WField(c: name, label: 'اسم $who', hint: isEmp ? 'اسم الموظف' : 'مثلًا: المصروفات للإيجار', center: true, error: tried && name.text.trim().isEmpty, onChanged: (_) => setState(() {})),
            if (isEmp) ...[
              WField(c: phone, label: 'هاتف الموظف', number: true, center: true),
              WField(c: salary, label: 'الراتب للموظف', hint: 'بال$currency', number: true, center: true, suffix: Padding(padding: const EdgeInsets.all(12), child: Text(currencySymbol(currency), style: const TextStyle(color: C.blue2)))),
            ],
            const SizedBox(height: 10),
            Row(children: [
              const Text('عملة الحساب : '),
              Expanded(
                child: PopupMenuButton<String>(
                  color: C.blue2,
                  onSelected: (v) => setState(() => currency = v),
                  itemBuilder: (_) => [for (final x in {Prefs.currency, ...knownCurrencies}) PopupMenuItem(value: x, child: Text('$x  ${currencySymbol(x)}', style: const TextStyle(color: Colors.white)))],
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(18)),
                    child: Text('$currency  ${currencySymbol(currency)}', textAlign: TextAlign.center),
                  ),
                ),
              ),
            ]),
            if (isEmp) ...[
              WField(c: code, label: 'رمز الموظف', number: true, center: true),
              const Text('يستخدم عند التعيين كمستخدم حالي ولتسجيل الحضور والانصراف', style: TextStyle(color: Colors.white54, fontSize: 11)),
              const SizedBox(height: 10),
              const Text('الصلاحيات المسموحة للموظف'),
              Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn('تحديد الكل', height: 36, outlined: true, on: perms.length == employeePerms.length, onTap: () => setState(() => perms.addAll(employeePerms))))),
                Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn('إلغاء الكل', height: 36, outlined: true, on: perms.isEmpty, onTap: () => setState(perms.clear)))),
              ]),
              for (final p in employeePerms) check(p, perms.contains(p), () => setState(() => perms.contains(p) ? perms.remove(p) : perms.add(p))),
              const SizedBox(height: 10),
              const Text('إرسال الإشعارات للموظف عبر'),
              Row(children: [
                for (final (v, label) in const [('whatsapp', 'واتس اب'), ('sms', 'رسائل نصية sms')])
                  Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn(label, height: 36, outlined: true, on: via == v, onTap: () => setState(() => via = v)))),
              ]),
            ],
            const SizedBox(height: 12),
            GradBtn('حفظ بيانات $who', height: 42, onTap: save),
          ]),
        ),
      ]),
    );
  }
}
