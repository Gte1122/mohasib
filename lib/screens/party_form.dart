import '../app_feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import '../db.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// "تسجيل عميل / مورد جديد", or editing one. Pops with the party's id.
class PartyForm extends StatefulWidget {
  /// Opened from the menu: after saving, the form empties for the next one.
  final bool stayOpen;
  final Kind kind;
  final Map<String, Object?>? party;
  const PartyForm({super.key, this.stayOpen = false, required this.kind, this.party});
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
  bool saving = false, tried = false, on1 = true, on2 = false, on3 = false;

  @override
  void initState() {
    super.initState();
    loadUsed();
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

  /// Names and phones already taken, for the live check under the fields.
  Set<String> usedNames = {}, usedPhones = {};

  Future<void> loadUsed() async {
    final d = await Db.get();
    final r = await d.query(widget.kind.partyTable, where: '(isArchived IS NULL OR isArchived = 0) AND _id != ?', whereArgs: [p?['_id'] ?? -1]);
    if (!mounted) return;
    setState(() {
      usedNames = {for (final x in r) '${x['name'] ?? ''}'.trim()};
      usedPhones = {for (final x in r) '${x['phone'] ?? ''}'.trim()}..remove('');
    });
  }

  /// A labelled field that turns green with a tick when free, red when taken.
  Widget checked(TextEditingController c, Set<String> used, {String? hint, bool number = false, bool required = false}) {
    final v = c.text.trim();
    final taken = used.contains(v);
    return WField(
      c: c,
      center: true,
      number: number,
      hint: hint,
      error: taken || (required && tried && v.isEmpty),
      ok: v.isNotEmpty && !taken,
      prefix: v.isEmpty ? null : Icon(taken ? Icons.close : Icons.check, size: 18, color: taken ? C.red : C.green),
      onChanged: (_) => setState(() {}),
    );
  }

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) {
      setState(() => tried = true);
      shakeRequired();
      return;
    }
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
    if (!mounted) return;
    if (!widget.stayOpen) return Navigator.pop(context, id);
    setState(() {
      for (final c in [name, phone, address, commercial, tax, notes, limit, balance, balance2, balance3]) {
        c.clear();
      }
      cur2 = cur3 = null;
      on2 = on3 = false;
      tried = saving = false;
    });
    await loadUsed();
    await AppFeedback.success(context, 'تم حفظ بيانات ${client ? 'العميل' : 'المورد'}');
  }

  Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 5),
      child: Align(alignment: AlignmentDirectional.centerStart, child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 13))));

  Widget field(String title, TextEditingController c, {String? hint, bool number = false}) =>
      Column(children: [label(title), WField(c: c, hint: hint, number: number, center: true)]);

  /// One "العملة" card: a switch that opens the opening balance in that currency.
  Widget currencyCard(String title, bool on, ValueChanged<bool> toggle, String? cur, ValueChanged<String?>? pick, TextEditingController c) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .04), border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Row(children: [
            const Icon(Icons.payments_outlined, color: Colors.white70, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 13))),
            Switch(value: on, onChanged: toggle, activeTrackColor: C.blue2),
          ]),
          if (on) ...[
            Row(children: [
              const Text('الرصيد الافتتاحي بالـ', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(18)),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: cur,
                      isExpanded: true,
                      isDense: true,
                      hint: const Text('العملة', style: TextStyle(color: Colors.white70)),
                      dropdownColor: C.blue2,
                      iconEnabledColor: Colors.white,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      items: [for (final x in pick == null ? [Prefs.currency] : currencies) DropdownMenuItem(value: x, child: Text(x))],
                      onChanged: pick ?? (_) {},
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            WField(c: c, number: true, center: true, hint: 'المبلغ بال${cur ?? 'عملة'}'),
            const SizedBox(height: 6),
          ],
        ]),
      );

  Widget via(String title, String value) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: GradBtn(title, height: 36, outlined: true, on: notify == value, onTap: () => setState(() => notify = value)),
        ),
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
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            label('الإسم بالكامل'),
            Row(children: [
              Expanded(child: checked(name, usedNames, hint: 'اسم $who', required: true)),
              IconButton(tooltip: 'حفظ سريع', icon: const Icon(Icons.add_box, color: C.blue2), onPressed: save),
            ]),
            label('رقم الهاتف'),
            checked(phone, usedPhones, number: true),
            field('العنوان', address),
            if (p == null) ...[
              currencyCard('العملة الأولى', on1, (v) => setState(() {
                    on1 = v;
                    if (!v) balance.clear();
                  }), Prefs.currency, null, balance),
              currencyCard('العملة الثانية', on2, (v) => setState(() {
                    on2 = v;
                    if (!v) {
                      balance2.clear();
                      cur2 = null;
                    }
                  }), cur2, (v) => setState(() => cur2 = v), balance2),
              currencyCard('العملة الثالثة', on3, (v) => setState(() {
                    on3 = v;
                    if (!v) {
                      balance3.clear();
                      cur3 = null;
                    }
                  }), cur3, (v) => setState(() => cur3 = v), balance3),
            ],
            field('رقم السجل التجاري', commercial),
            field('ملاحظات', notes),
            label('إرسال الإشعارات عبر'),
            Row(children: [via('واتس اب', 'whatsapp'), via('رسائل نصية sms', 'sms')]),
            const SizedBox(height: 14),
            GradBtn('حفظ بيانات $who', height: 42, width: double.infinity, onTap: save),
          ]),
        ),
      ),
    );
  }
}
