import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db.dart';
import '../notify.dart';
import '../pdf_service.dart';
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
  int waiting = 0;

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query('service_orders', where: 'kind = ? AND name LIKE ?', whereArgs: [widget.kind, '%$q%'], orderBy: '_id DESC');
    final open = await openOrders(widget.kind);
    if (mounted) {
      setState(() {
        rows = r;
        waiting = open.length;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        actions: [
          IconButton(
            tooltip: 'غير المكتملة',
            icon: Badge(label: Text('$waiting'), child: const Icon(Icons.notifications)),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => OpenOrdersReport(kind: widget.kind, title: widget.title)));
              load();
            },
          ),
        ],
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
          const THead(['☎', 'بيانات العميل', 'رقم الهاتف'], flex: [1, 3, 2]),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final o = rows[i];
                final phone = '${o['phone'] ?? ''}';
                return TRow([
                  IconButton(
                    icon: const Icon(Icons.phone, size: 18, color: C.blue),
                    onPressed: phone.isEmpty ? null : () => launchUrl(Uri.parse('tel:$phone')),
                  ),
                  Text('${o['name']}\n${o['status'] ?? 'جديد'}', textAlign: TextAlign.center),
                  Text(phone),
                ], flex: const [1, 3, 2], index: i, onTap: () async {
                  final next = {'جديد': 'قيد العمل', 'قيد العمل': 'منتهي', 'منتهي': 'سُلّم'}[o['status'] ?? 'جديد'] ?? 'جديد';
                  if (await appDialog(context, 'تغيير الحالة إلى "$next"؟')) {
                    await (await Db.get()).update('service_orders', {'status': next}, where: '_id = ?', whereArgs: [o['_id']]);
                    if (next == 'منتهي' && widget.kind == 'maintenance') await notifyServiceDone(o);
                    load();
                  }
                });
              },
            ),
          ),
        ]),
      );
}

/// Orders of one section that are not finished yet, oldest first.
Future<List<Map<String, Object?>>> openOrders(String kind) async => (await Db.get()).query('service_orders',
    where: "kind = ? AND COALESCE(status,'جديد') IN ('جديد','قيد العمل')", whereArgs: [kind], orderBy: '_id');

class OpenOrdersReport extends StatefulWidget {
  final String kind, title;
  const OpenOrdersReport({super.key, required this.kind, required this.title});
  @override
  State<OpenOrdersReport> createState() => _OpenOrdersReportState();
}

class _OpenOrdersReportState extends State<OpenOrdersReport> {
  static const head = ['العدد', 'اسم العميل', 'التاريخ', 'ايام التأخير'];
  List<List<String>> rows = [];

  @override
  void initState() {
    super.initState();
    openOrders(widget.kind).then((r) {
      if (!mounted) return;
      setState(() => rows = [
            for (final (i, o) in r.indexed)
              ['${i + 1}', '${o['name']}', '${o['time']}'.substring(0, 10), '${DateTime.now().difference(DateTime.parse('${o['time']}')).inDays}'],
          ]);
    });
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'غير المكتملة: ${widget.title}',
        actions: [IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => PdfService.report('${widget.title}: غير المكتملة', head, rows, preview: true))],
        body: Column(children: [
          const THead(head, flex: [1, 3, 2, 2]),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TRow([for (final c in rows[i]) Text(c)], flex: const [1, 3, 2, 2], index: i),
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

  Widget f(String l, TextEditingController c, {bool n = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text(l, style: const TextStyle(color: Colors.black54, fontSize: 12))),
        WField(c: c, number: n, center: n),
      ]);

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تسجيل عميل جديد',
        actions: [IconButton(tooltip: 'من جهات الاتصال', icon: const Icon(Icons.account_circle), onPressed: fromContacts)],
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
