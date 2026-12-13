import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// "تسجيل عميل / مورد جديد", or editing one. Pops with the party's id.
class PartyForm extends StatefulWidget {
  final Kind kind;
  final Map<String, Object?>? party;
  const PartyForm({super.key, required this.kind, this.party});
  @override
  State<PartyForm> createState() => _PartyFormState();
}

class _PartyFormState extends State<PartyForm> {
  late final Map<String, Object?>? p = widget.party;
  bool get client => widget.kind == Kind.sale;
  String get taxKey => client ? 'cliTaxNum' : 'suppTaxNum';

  late final name = TextEditingController(text: '${p?['name'] ?? ''}');
  late final phone = TextEditingController(text: '${p?['phone'] ?? ''}');
  late final address = TextEditingController(text: '${p?['address'] ?? ''}');
  late final commercial = TextEditingController(text: '${p?['commercialNo'] ?? ''}');
  late final tax = TextEditingController(text: '${p?[taxKey] ?? ''}');
  late final notes = TextEditingController(text: '${p?['notes'] ?? ''}');
  late final limit = TextEditingController(text: ((p?['money_limitOne'] as num?) ?? 0) > 0 ? '${p!['money_limitOne']}' : '');
  final balance = TextEditingController();
  final balance2 = TextEditingController();
  final balance3 = TextEditingController();
  List<String> currencies = [];
  String? cur2, cur3;
  late String notify = '${p?['notifyVia'] ?? 'whatsapp'}';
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

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'أدخل اسم ${client ? 'العميل' : 'المورد'}');
    if ((num0(balance2.text) != 0 && cur2 == null) || (num0(balance3.text) != 0 && cur3 == null)) return toast(context, 'اختر عملة الرصيد');
    if (cur2 != null && cur2 == cur3) return toast(context, 'لا تكرر العملة نفسها');
    if (saving) return;
    saving = true;
    final table = widget.kind.partyTable;
    final d = await Db.get();
    final same = await d.query(table, where: 'name = ? AND (isArchived IS NULL OR isArchived = 0) AND _id != ?', whereArgs: [n, p?['_id'] ?? -1]);
    if (same.isNotEmpty) {
      saving = false;
      if (mounted) toast(context, 'الاسم موجود مسبقًا!');
      return;
    }
    final data = <String, Object?>{
      'name': n, 'phone': phone.text.trim(), 'address': address.text.trim(), 'commercialNo': commercial.text.trim(),
      taxKey: tax.text.trim(), 'notes': notes.text.trim(), 'notifyVia': notify,
      if (client) 'money_limitOne': num0(limit.text),
    };
    if (p != null) {
      await d.update(table, data, where: '_id = ?', whereArgs: [p!['_id']]);
      if (mounted) Navigator.pop(context, p!['_id'] as int);
      return;
    }
    final open = num0(balance.text);
    final id = await d.transaction((t) async {
      final id = await t.insert(table, {
        ...data, 'totalremainOne': open, 'isArchived': 0, 'time': nowIso(),
        'cur2': cur2, 'bal2': num0(balance2.text), 'cur3': cur3, 'bal3': num0(balance3.text),
      });
      for (final (cur, v) in [(null, open), (cur2, num0(balance2.text)), (cur3, num0(balance3.text))]) {
        if (v == 0) continue;
        await t.insert(widget.kind.ledgerTable, {
          'process': 'رصيد افتتاحي', 'onHim': client ? v : 0, 'forHim': client ? 0 : v, client ? 'totalOnHim' : 'totalForHim': v,
          'currency': cur, 'time': nowIso(), widget.kind.partyFk: id, 'isArchived': 0,
        });
      }
      return id;
    });
    if (mounted) Navigator.pop(context, id);
  }

  Widget label(String t) => Padding(padding: const EdgeInsets.only(top: 10, bottom: 4), child: Text(t, style: const TextStyle(color: Colors.black54, fontSize: 12)));

  Widget field(String title, TextEditingController c, {bool number = false, String? hint}) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label(title), WField(c: c, number: number, center: true, hint: hint ?? (number ? '0' : title))],
      );

  Widget foreign(String? value, ValueChanged<String?> on, TextEditingController c) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          label('الرصيد الافتتاحي بالـ'),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              isDense: true,
              hint: const Text('العملة', style: TextStyle(color: Colors.black38)),
              dropdownColor: Colors.white,
              style: const TextStyle(color: Colors.black87, fontSize: 13),
              items: [for (final x in currencies) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: on,
            ),
          ),
        ]),
        WField(c: c, number: true, center: true, hint: '0'),
      ]);

  Widget radio(String title, String value) => InkWell(
        onTap: () => setState(() => notify = value),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(notify == value ? Icons.radio_button_checked : Icons.radio_button_off, color: notify == value ? C.blue2 : Colors.black45, size: 20),
          const SizedBox(width: 4),
          Text(title, style: const TextStyle(color: Colors.black87, fontSize: 13)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final who = client ? 'العميل' : 'المورد';
    return AppPage(
      title: p != null ? 'تعديل بيانات $who' : 'تسجيل $who جديد',
      actions: [IconButton(tooltip: 'من جهات الاتصال', icon: const Icon(Icons.account_circle), onPressed: fromContacts)],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.person_add_alt, size: 56, color: Colors.black87),
            field('الإسم بالكامل', name, hint: 'اسم $who'),
            field('رقم الهاتف', phone),
            field('العنوان', address),
            if (p == null) ...[
              field('الرصيد الافتتاحي بالـ${Prefs.currency}', balance, number: true, hint: 'المبلغ بالـ${Prefs.currency}'),
              foreign(cur2, (v) => setState(() => cur2 = v), balance2),
              foreign(cur3, (v) => setState(() => cur3 = v), balance3),
            ],
            if (client) field('حد أقصى للمديونية بالـ${Prefs.currency}', limit, number: true),
            field('رقم السجل التجاري', commercial),
            field('الرقم الضريبي لل${client ? 'عميل' : 'مورد'}', tax),
            field('ملاحظات', notes),
            label('إرسال الإشعارات عبر'),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [radio('واتس اب', 'whatsapp'), radio('رسائل نصية sms', 'sms')]),
            const SizedBox(height: 12),
            GradBtn('حفظ بيانات $who', height: 46, width: double.infinity, onTap: save),
          ]),
        ),
      ),
    );
  }
}
