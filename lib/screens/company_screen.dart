import 'package:flutter/material.dart';
import '../db.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../stat_cards.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'report_widgets.dart';

/// حركة الشركة: overall performance for a period.
class CompanyScreen extends StatefulWidget {
  const CompanyScreen({super.key});
  @override
  State<CompanyScreen> createState() => _CompanyScreenState();
}

class _CompanyScreenState extends State<CompanyScreen> {
  Map<String, double> s = {};
  List<Map<String, Object?>> boxes = [];
  int? boxId; // the box of the report; the default one first
  DateTimeRange? range;

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) {
      if (!mounted) return;
      boxes = b;
      boxId = b.isEmpty ? null : b.first['_id'] as int;
      load();
    });
    load();
  }

  Future<void> load() async {
    final r = await Svc.summary(range?.start ?? DateTime(2000), range?.end ?? DateTime(2100), boxId: boxId);
    if (mounted) setState(() => s = r);
  }

  Map<String, Object?>? get box => boxes.where((b) => b['_id'] == boxId).firstOrNull;
  String get title => box == null ? 'حركة الشركة' : 'حركة ${box!['name']}';

  String _fmt(double? v, {String none = 'لا يوجد'}) => v == null || v.abs() < 1e-9 ? none : '${money(v)} ${currencySymbol(Prefs.currency)}';

  /// The cards of the report, in the order of the original: title, value, picture.
  List<(String, String, String)> cards(Map<String, double> m, double cash) => [
        ('إجمالي المبيعات', _fmt(m['sales']), ReportIcons.salesTotal),
        ('تكلفة المبيعات', _fmt(m['salesCost']), ReportIcons.priceTag),
        ('إجمالي المشتريات', _fmt(m['buys']), ReportIcons.purchasing),
        ('إجمالي الايرادات', _fmt(m['grossProfit']), ReportIcons.economy),
        ('إجمالي الصندوق', _fmt(cash), ReportIcons.cashier),
        ('إجمالي المصروفات', _fmt(m['expenses']), ReportIcons.pay),
        if (Prefs.b('sec_maintenance')) ('إجمالي إيرادات الصيانة', _fmt(m['maintenance']), 'maintenance.png'),
        ('صافي الأرباح', _fmt(m['netProfit']), ReportIcons.budget),
        ('الديون علينا (المتبقي للموردين)', _fmt(m['forSuppliers'], none: 'لا توجد ديون'), ReportIcons.priceTag),
        ('الديون لنا (المتبقي عند العملاء)', _fmt(m['onClients'], none: 'لا توجد ديون'), ReportIcons.priceTag),
        ('مردود المبيعات', _fmt(m['saleReturns'], none: 'لا يوجد مردود مبيعات'), ReportIcons.saleReturn),
        ('مردود المشتريات', _fmt(m['buyReturns'], none: 'لا يوجد مردود مشتريات'), ReportIcons.invoiceReturned),
      ];

  double get cash => box == null ? 0 : ((box!['total'] as num?) ?? 0).toDouble();

  Future<void> allBoxes({required bool preview}) async {
    final m = await Svc.summary(range?.start ?? DateTime(2000), range?.end ?? DateTime(2100));
    final total = boxes.fold<double>(0, (t, b) => t + ((b['total'] as num?) ?? 0).toDouble());
    await PdfService.report('حركة الشركة - جميع الصناديق', ['المبلغ', 'البند'], [for (final c in cards(m, total)) [c.$2, c.$1]], preview: preview);
  }

  Future<void> printDialog() async {
    String? all;
    await printReport(
      context,
      () => ReportDoc(title, stats: [for (final c in cards(s, cash)) (c.$1, c.$2)]),
      label: 'تقرير ${title == 'حركة الشركة' ? 'حركة الشركة' : title}',
      header: box == null ? null : Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('الصندوق المحدد: ${box!['name']}', style: const TextStyle(color: Colors.white70, fontSize: 13))),
      footer: Builder(
        builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 10),
          const Text('جميع الصناديق', style: TextStyle(color: Colors.white70, fontSize: 13)),
          Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn('فتح', height: 38, onTap: () {
              all = 'open';
              Navigator.pop(c);
            }))),
            Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn('مشاركة', height: 38, onTap: () {
              all = 'share';
              Navigator.pop(c);
            }))),
          ]),
        ]),
      ),
    );
    if (all != null) await allBoxes(preview: all == 'open');
  }

  @override
  Widget build(BuildContext context) {
    final list = cards(s, cash);
    return AppPage(
      title: title,
      actions: [
        if (boxes.length > 1)
          PopupMenuButton<int>(
            tooltip: 'تغيير الصندوق',
            icon: const Icon(Icons.currency_exchange),
            color: C.blue2,
            onSelected: (v) {
              boxId = v;
              load();
            },
            itemBuilder: (_) => [for (final b in boxes) CheckedPopupMenuItem(value: b['_id'] as int, checked: b['_id'] == boxId, child: Text('${b['name']}'))],
          ),
        IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: printDialog),
      ],
      body: Column(children: [
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(0, 8, 0, 12), children: [
            for (final c in list) StatCard(label: c.$1, value: c.$2, icon: c.$3, big: true, inset: 5),
          ]),
        ),
      ]),
    );
  }
}
