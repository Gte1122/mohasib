import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db.dart';
import '../lock.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../sections.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'party_form.dart';
import 'service_jobs.dart';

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

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query(Kind.sale.partyTable, where: '(isArchived IS NULL OR isArchived = 0) AND name LIKE ?', whereArgs: ['%$q%'], orderBy: 'name COLLATE NOCASE');
    final open = await openOrders(widget.kind);
    if (mounted) {
      setState(() {
        rows = r;
        waiting = open.length;
      });
    }
  }

  /// The official «تسجيل عميل جديد» screen of the customers section.
  Future<void> addClient() async {
    if (!await allowed(context, 'إضافة / تعديل العملاء') || !mounted) return;
    if (!await guard(context, 'lockClients') || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const PartyForm(kind: Kind.sale, stayOpen: true)));
    load();
  }

  /// The operations of this customer in the section.
  Future<void> openClient(Map<String, Object?> client) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ClientJobsScreen(kind: widget.kind, client: client)));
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
                final phone = '${client['phone'] ?? ''}';
                return TRow([
                  IconButton(
                    icon: const Icon(Icons.phone, size: 18, color: C.blue),
                    onPressed: phone.isEmpty ? null : () => launchUrl(Uri.parse('tel:$phone')),
                  ),
                  Text('${client['name']}', textAlign: TextAlign.center),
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
