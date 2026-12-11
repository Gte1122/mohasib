import 'package:flutter/material.dart';
import '../db.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';

/// Maintenance / rental / tailoring: customer list + registration form.
class ServiceScreen extends StatefulWidget {
  final String kind; // maintenance | rental | tailoring
  final String title;
  const ServiceScreen({super.key, required this.kind, required this.title});
  @override
  State<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends State<ServiceScreen> {
  List<Map<String, Object?>> rows = [];
  String q = '';

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('service_orders', where: 'kind = ? AND name LIKE ?', whereArgs: [widget.kind, '%$q%'], orderBy: '_id DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        actions: [IconButton(icon: const Icon(Icons.notifications), onPressed: () => info(context, 'لا توجد إشعارات.'))],
        fab: FloatingActionButton.extended(
          backgroundColor: C.blue,
          icon: const Icon(Icons.add, color: Colors.white),
          label: const Text('إضافة عميل', style: TextStyle(color: Colors.white)),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ServiceCustomerForm(kind: widget.kind)));
            load();
          },
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: WField(hint: 'البحث باسم العميل', fill: Colors.white, onChanged: (v) {
              q = v;
              load();
            }),
          ),
          const THead(['رقم الهاتف', 'بيانات العميل', 'الحالة'], flex: [2, 3, 2]),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TRow([Text('${rows[i]['phone'] ?? ''}'), Text('${rows[i]['name']}'), Text('${rows[i]['status'] ?? 'جديد'}')], flex: const [2, 3, 2], index: i, onTap: () async {
                final next = {'جديد': 'قيد العمل', 'قيد العمل': 'منتهي', 'منتهي': 'سُلّم'}[rows[i]['status'] ?? 'جديد'] ?? 'جديد';
                if (await appDialog(context, 'تغيير الحالة إلى "$next"؟')) {
                  await (await Db.get()).update('service_orders', {'status': next}, where: '_id = ?', whereArgs: [rows[i]['_id']]);
                  load();
                }
              }),
            ),
          ),
        ]),
      );
}

class ServiceCustomerForm extends StatefulWidget {
  final String kind;
  const ServiceCustomerForm({super.key, required this.kind});
  @override
  State<ServiceCustomerForm> createState() => _ServiceCustomerFormState();
}

class _ServiceCustomerFormState extends State<ServiceCustomerForm> {
  final name = TextEditingController(), phone = TextEditingController(), addr = TextEditingController(), open = TextEditingController(text: '0'), limit = TextEditingController(text: '0'), reg = TextEditingController(), notes = TextEditingController();
  String via = 'whatsapp';

  Widget f(String l, TextEditingController c, {bool n = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(l, style: const TextStyle(color: Colors.black54, fontSize: 12))),
        WField(c: c, number: n, center: n),
      ]);

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تسجيل عميل جديد',
        body: ListView(padding: const EdgeInsets.all(10), children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Icon(Icons.person_add_alt_1, size: 54, color: Colors.black87),
              f('الاسم بالكامل', name),
              f('رقم الهاتف', phone),
              f('العنوان', addr),
              f('الرصيد الافتتاحي "بالريال يمني"', open, n: true),
              f('حد أقصى للمديونية "بالريال يمني"', limit, n: true),
              f('رقم السجل التجاري', reg),
              f('ملاحظات', notes),
              const Padding(padding: EdgeInsets.only(top: 10), child: Text('إرسال الإشعارات عبر', style: TextStyle(color: Colors.black54, fontSize: 12))),
              Row(children: [
                Radio<String>(value: 'whatsapp', groupValue: via, onChanged: (v) => setState(() => via = v!)),
                const Text('واتس اب', style: TextStyle(color: Colors.black87, fontSize: 12)),
                Radio<String>(value: 'sms', groupValue: via, onChanged: (v) => setState(() => via = v!)),
                const Text('رسائل نصية sms', style: TextStyle(color: Colors.black87, fontSize: 12)),
              ]),
              const SizedBox(height: 8),
              GradBtn('حفظ بيانات العميل', height: 42, onTap: () async {
                if (name.text.trim().isEmpty) return toast(context, 'أدخل اسم العميل');
                final d = await Db.get();
                await d.insert('service_orders', {
                  'kind': widget.kind, 'name': name.text.trim(), 'phone': phone.text.trim(), 'address': addr.text.trim(),
                  'balance': num0(open.text), 'limitDebt': num0(limit.text), 'commercialNo': reg.text.trim(), 'notes': notes.text.trim(),
                  'notifyVia': via, 'status': 'جديد', 'time': nowIso(),
                });
                if (mounted) Navigator.pop(context);
              }),
            ]),
          ),
        ]),
      );
}
