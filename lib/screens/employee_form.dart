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

/// A whole number spelled out in Arabic.
String arabicWords(int n) {
  const ones = ['', 'واحد', 'اثنان', 'ثلاثة', 'أربعة', 'خمسة', 'ستة', 'سبعة', 'ثمانية', 'تسعة', 'عشرة', 'أحد عشر', 'اثنا عشر', 'ثلاثة عشر', 'أربعة عشر', 'خمسة عشر', 'ستة عشر', 'سبعة عشر', 'ثمانية عشر', 'تسعة عشر'];
  const tens = ['', '', 'عشرون', 'ثلاثون', 'أربعون', 'خمسون', 'ستون', 'سبعون', 'ثمانون', 'تسعون'];
  const hundreds = ['', 'مائة', 'مائتان', 'ثلاثمائة', 'أربعمائة', 'خمسمائة', 'ستمائة', 'سبعمائة', 'ثمانمائة', 'تسعمائة'];
  String below(int v) => [
        hundreds[v ~/ 100],
        v % 100 < 20 ? ones[v % 100] : [ones[v % 10], tens[v % 100 ~/ 10]].where((x) => x.isNotEmpty).join(' و'),
      ].where((x) => x.isNotEmpty).join(' و');
  String group(int count, String one, String two, String few) => count == 0
      ? ''
      : count == 1
          ? one
          : count == 2
              ? two
              : count % 100 >= 3 && count % 100 <= 10
                  ? '${below(count)} $few'
                  : '${below(count)} $one';
  if (n <= 0 || n >= 1000000000) return n == 0 ? 'صفر' : '$n';
  return [
    group(n ~/ 1000000, 'مليون', 'مليونان', 'ملايين'),
    group(n ~/ 1000 % 1000, 'ألف', 'ألفان', 'آلاف'),
    below(n % 1000),
  ].where((x) => x.isNotEmpty).join(' و');
}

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
    shakeRequired();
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
    if (emp == null) {
      await d.insert('employee', {...row, 'created': DateTime.now().toIso8601String()});
    } else {
      await d.update('employee', row, where: '_id = ?', whereArgs: [emp!['_id']]);
      if (Prefs.i('currentEmp', 0) == emp!['_id']) await Prefs.setS('currentEmpPerms', perms.join('|'));
    }
    if (!mounted) return;
    toast(context, emp == null ? 'تمت الإضافة بنجاح' : 'تم حفظ التعديلات');
    Navigator.pop(context, true);
  }

  /// A pill with a square tick box at its start, like the permission list of the original.
  Widget check(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              gradient: on ? const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [Color(0xFF0574A6), Color(0xFF04507E)]) : null,
              border: Border.all(color: on ? Colors.white : C.blue2, width: on ? 1.5 : 1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(color: on ? Colors.white : Colors.transparent, border: Border.all(color: on ? Colors.white : Colors.white54), borderRadius: BorderRadius.circular(4)),
                child: on ? const Icon(Icons.check, size: 14, color: C.blue) : null,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13))),
            ]),
          ),
        ),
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
              WField(c: salary, label: 'الراتب للموظف', hint: 'بال$currency', number: true, center: true, onChanged: (_) => setState(() {}), suffix: Padding(padding: const EdgeInsets.all(12), child: Text(currencySymbol(currency), style: const TextStyle(color: C.blue2)))),
              if (num0(salary.text) >= 1) Text("'${arabicWords(num0(salary.text).toInt())} $currency'", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
