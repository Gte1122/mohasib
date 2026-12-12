import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// "تسجيل مورد جديد". Pops with the new supplier's id.
class SupplierForm extends StatefulWidget {
  const SupplierForm({super.key});
  @override
  State<SupplierForm> createState() => _SupplierFormState();
}

class _SupplierFormState extends State<SupplierForm> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final address = TextEditingController();
  final balance = TextEditingController();
  final commercial = TextEditingController();
  final balance2 = TextEditingController();
  final balance3 = TextEditingController();
  List<String> currencies = [];
  String? cur2, cur3;
  String notify = 'whatsapp';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    Db.get().then((d) => d.query('currencies', orderBy: '_id')).then((r) {
      if (mounted) setState(() => currencies = [for (final c in r) if (c['name'] != Prefs.currency) '${c['name']}']);
    });
  }

  Future<void> fromContacts() async {
    try {
      final c = await FlutterNativeContactPicker().selectContact();
      if (c == null || !mounted) return;
      setState(() {
        name.text = c.fullName ?? name.text;
        phone.text = c.phoneNumbers?.firstOrNull ?? phone.text;
      });
    } catch (_) {
      if (mounted) toast(context, 'تعذر فتح جهات الاتصال');
    }
  }

  Widget foreign(String? value, ValueChanged<String?> on, TextEditingController c) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          Expanded(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              hint: const Text('العملة', style: TextStyle(color: Colors.black38)),
              dropdownColor: Colors.white,
              style: const TextStyle(color: Colors.black87, fontSize: 13),
              items: [for (final x in currencies) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: on,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: WField(c: c, number: true, center: true, hint: '0')),
        ]),
      );

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'أدخل اسم المورد');
    if ((num0(balance2.text) != 0 && cur2 == null) || (num0(balance3.text) != 0 && cur3 == null)) return toast(context, 'اختر عملة الرصيد');
    if (cur2 != null && cur2 == cur3) return toast(context, 'لا تكرر العملة نفسها');
    if (saving) return;
    saving = true;
    final d = await Db.get();
    if ((await d.query('suppliers', where: 'name = ?', whereArgs: [n])).isNotEmpty) {
      saving = false;
      if (mounted) toast(context, 'الاسم موجود مسبقًا!');
      return;
    }
    final open = num0(balance.text);
    final id = await d.transaction((t) async {
      final id = await t.insert('suppliers', {
        'name': n, 'phone': phone.text.trim(), 'address': address.text.trim(),
        'commercialNo': commercial.text.trim(), 'notifyVia': notify,
        'totalremainOne': open, 'isArchived': 0,
        'cur2': cur2, 'bal2': num0(balance2.text), 'cur3': cur3, 'bal3': num0(balance3.text), 'time': nowIso(),
      });
      if (open != 0) {
        await t.insert('suppliertrans', {
          'process': 'رصيد افتتاحي', 'forHim': open, 'onHim': 0, 'totalForHim': open,
          'time': nowIso(), 'supplier_id': id, 'isArchived': 0,
        });
      }
      for (final (cur, v) in [(cur2, num0(balance2.text)), (cur3, num0(balance3.text))]) {
        if (cur == null || v == 0) continue;
        await t.insert('suppliertrans', {
          'process': 'رصيد افتتاحي', 'forHim': v, 'onHim': 0, 'totalForHim': v, 'currency': cur,
          'time': nowIso(), 'supplier_id': id, 'isArchived': 0,
        });
      }
      return id;
    });
    if (mounted) Navigator.pop(context, id);
  }

  Widget field(String label, TextEditingController c, {bool number = false}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
          const SizedBox(height: 4),
          WField(c: c, number: number, center: true, hint: number ? '0' : label),
        ]),
      );

  Widget radio(String label, String value) => InkWell(
        onTap: () => setState(() => notify = value),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(notify == value ? Icons.radio_button_checked : Icons.radio_button_off, color: notify == value ? C.blue2 : Colors.black45, size: 20),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(color: Colors.black87, fontSize: 13)),
        ]),
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تسجيل مورد جديد',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.person_add_alt, size: 56, color: Colors.black87),
              field('الإسم بالكامل', name),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(onPressed: fromContacts, icon: const Icon(Icons.contacts, size: 18), label: const Text('من جهات الاتصال')),
              ),
              field('رقم الهاتف', phone),
              field('العنوان', address),
              field('الرصيد الافتتاحي بالـ${Prefs.currency}', balance, number: true),
              foreign(cur2, (v) => setState(() => cur2 = v), balance2),
              foreign(cur3, (v) => setState(() => cur3 = v), balance3),
              field('رقم السجل التجاري', commercial),
              const SizedBox(height: 10),
              const Text('إرسال الإشعارات عبر', style: TextStyle(color: Colors.black54, fontSize: 12)),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [radio('واتس اب', 'whatsapp'), radio('رسائل نصية sms', 'sms')]),
              const SizedBox(height: 12),
              GradBtn('حفظ بيانات المورد', height: 46, width: double.infinity, onTap: save),
            ]),
          ),
        ),
      );
}
