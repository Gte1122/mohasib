import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../sections.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'party_form.dart';

/// Maintenance / rental / tailoring: the customers, each with the order in hand.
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

  /// The unfinished order of each customer, by customer id.
  Map<int, Map<String, Object?>> current = {};

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query(Kind.sale.partyTable, where: '(isArchived IS NULL OR isArchived = 0) AND name LIKE ?', whereArgs: ['%$q%'], orderBy: 'name COLLATE NOCASE');
    // only the customers who have a service registered in this section
    final served = {
      for (final o in await d.query('service_orders', columns: ['clientId'], where: 'kind = ?', whereArgs: [widget.kind])) o['clientId'],
    };
    final orders = await d.query('service_orders', where: "kind = ? AND paidAt IS NULL AND COALESCE(status,'جديد') != 'سُلّم'", whereArgs: [widget.kind], orderBy: '_id');
    final open = await openOrders(widget.kind);
    if (mounted) {
      setState(() {
        rows = [for (final c in r) if (served.contains(c['_id'])) c];
        current = {for (final o in orders) if (o['clientId'] != null) o['clientId'] as int: o};
        waiting = open.length;
      });
    }
  }

  /// The official «تسجيل عميل جديد» screen of the customers section.
  Future<void> addClient() async {
    if (!await allowed(context, 'إضافة / تعديل العملاء') || !mounted) return;
    if (!await guard(context, 'lockAddParty') || !mounted) return;
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => const PartyForm(kind: Kind.sale)));
    if (id == null || !mounted) return;
    final found = await (await Db.get()).query(Kind.sale.partyTable, where: '_id = ?', whereArgs: [id]);
    // the service is registered straight away, that is what lists the customer here
    if (found.isNotEmpty && mounted) await openClient(found.first);
  }

  /// A customer with an order in hand moves it on, otherwise a new order is registered.
  Future<void> openClient(Map<String, Object?> client) async {
    final order = current[client['_id']];
    if (order != null) return advance(order);
    final maintenance = widget.kind == 'maintenance';
    if (maintenance && (!await allowed(context, 'إنشاء طلب صيانة') || !mounted)) return;
    final programming = maintenance && Prefs.b('sec_programming');
    final notes = TextEditingController();
    var type = 'صيانة';
    DateTime? due;
    final ok = await navyDialog(context, 'طلب جديد: ${client['name']}', ok: 'تأكيد', cancel: 'رجوع',
        content: StatefulBuilder(
          builder: (c, set) => SizedBox(
            width: 280,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (programming)
                Row(children: [
                  for (final t in const ['صيانة', 'برمجة'])
                    Expanded(child: Padding(padding: const EdgeInsets.all(4), child: GradBtn(t, height: 34, outlined: true, on: type == t, onTap: () => set(() => type = t)))),
                ]),
              WField(c: notes, hint: 'البيان', center: true),
              const SizedBox(height: 8),
              GradBtn(due == null ? 'تاريخ التسليم (اختياري)' : 'تاريخ التسليم: ${due!.toIso8601String().substring(0, 10)}', height: 36, onTap: () async {
                final d = await showDatePicker(context: c, initialDate: due ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                if (d != null && c.mounted) set(() => due = d);
              }),
            ]),
          ),
        ));
    if (!ok) return;
    await (await Db.get()).insert('service_orders', {
      'kind': widget.kind, 'clientId': client['_id'], 'name': client['name'], 'phone': client['phone'], 'address': client['address'],
      'notes': notes.text.trim(), 'notifyVia': client['notifyVia'] ?? 'whatsapp', 'status': 'جديد', 'time': nowIso(),
      'type': programming ? type : null, 'dueDate': due?.toIso8601String(),
    });
    load();
  }

  @override
  void initState() {
    super.initState();
    load();
    // viewing the repair orders needs its own permission
    if (widget.kind == 'maintenance') {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!await allowed(context, 'عرض الصيانة') && mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> advance(Map<String, Object?> o) async {
    final next = {'جديد': 'قيد العمل', 'قيد العمل': 'منتهي', 'منتهي': 'سُلّم'}[o['status'] ?? 'جديد'] ?? 'جديد';
    final maintenance = widget.kind == 'maintenance';
    // a paid order is closed, going round again would let it be charged twice
    if (o['paidAt'] != null) return toast(context, 'تم تسليم الجهاز واستلام ${moneyC(o['amount'] as num?)}');
    if (maintenance && next == 'سُلّم') {
      final box = await maintenanceBoxId();
      if (!mounted || box == null) return;
      final amount = TextEditingController();
      final ok = await appDialog(context, 'تسليم الجهاز',
          content: SizedBox(width: 280, child: WField(c: amount, label: 'المبلغ المستلم', number: true, center: true)));
      if (!ok) return;
      await Svc.deliverService(o['_id'] as int, num0(amount.text), box);
    } else {
      if (!await appDialog(context, 'تغيير الحالة إلى "$next"؟')) return;
      await (await Db.get()).update('service_orders', {'status': next}, where: '_id = ?', whereArgs: [o['_id']]);
      if (next == 'منتهي' && maintenance) await notifyServiceDone(o);
    }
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
        fab: GradBtn('إضافة عميل', height: 40, width: 120, onTap: addClient),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: WField(hint: 'البحث باسم العميل', fill: Colors.white, onChanged: (v) {
              q = v;
              load();
            }),
          ),
          const THead(['\u260E\uFE0E', 'بيانات العميل', 'رقم الهاتف'], flex: [1, 3, 2]),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final client = rows[i];
                final order = current[client['_id']];
                final phone = '${client['phone'] ?? ''}';
                return TRow([
                  IconButton(
                    icon: const Icon(Icons.phone, size: 18, color: C.blue),
                    onPressed: phone.isEmpty ? null : () => launchUrl(Uri.parse('tel:$phone')),
                  ),
                  Text(order == null ? '${client['name']}' : '${client['name']}\n${order['type'] == null ? '' : '${order['type']} - '}${order['status'] ?? 'جديد'}', textAlign: TextAlign.center),
                  phone.isEmpty ? const SizedBox() : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFEDEDED), borderRadius: BorderRadius.circular(6)),
                    child: Text(phone, textDirection: TextDirection.ltr),
                  ),
                ], flex: const [1, 3, 2], index: i, onTap: () => openClient(client));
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
  static const head = ['العدد', 'العميل', 'تاريخ التسليم', 'البيان', 'أيام التأخير'];
  static const flex = [1, 2, 2, 2, 1];
  bool loaded = false;

  String get heading => switch (widget.kind) {
        'tailoring' => 'تقرير بالخياطات الغير مسلّمة',
        'rental' => 'تقرير بالتأجير الغير مسلّم',
        _ => 'تقرير بالصيانات الغير مكتملة',
      };
  List<List<String>> rows = [];

  @override
  void initState() {
    super.initState();
    openOrders(widget.kind).then((r) {
      if (!mounted) return;
      setState(() {
        loaded = true;
        rows = [
          for (final (i, o) in r.indexed) _row(i, o),
        ];
      });
    });
  }

  List<String> _row(int i, Map<String, Object?> o) {
    final due = DateTime.tryParse('${o['dueDate'] ?? ''}');
    return [
      '${i + 1}',
      '${o['name']}',
      due == null ? '-' : '${o['dueDate']}'.substring(0, 10),
      '${o['notes'] ?? ''}',
      // orders saved before the delivery date existed count from the day they were registered
      '${lateDays(due ?? DateTime.parse('${o['time']}'), DateTime.now())}',
    ];
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: heading,
        actions: [IconButton(icon: const Icon(Icons.picture_as_pdf), onPressed: () => PdfService.report(heading, head, rows, preview: true))],
        body: Column(children: [
          const THead(head, flex: flex),
          Expanded(
            child: loaded && rows.isEmpty
                ? const Center(child: Text('لا توجد صيانات غير مكتملة', style: TextStyle(color: Colors.white70)))
                : ListView.builder(
              itemCount: rows.length,
              itemBuilder: (_, i) => TRow([for (final c in rows[i]) Text(c)], flex: flex, index: i),
            ),
          ),
        ]),
      );
}
