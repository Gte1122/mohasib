import 'package:flutter/material.dart';
import 'ui.dart';

/// The pack's report icons. The folder is the one declared in pubspec.yaml (assets/images/).
class ReportIcons {
  ReportIcons._();
  static const dir = 'assets/images/';
  static const priceTag = 'price-tag.png';
  static const earning = 'earning.png';
  static const purchasing = 'purchasing.png';
  static const invoices = 'invoices.png';
  static const budget = 'budget.png';
  static const quantity = 'quantity.png';
  static const orderSold = 'order_.png';
  static const order = 'order.png';
  static const economy = 'economy.png';
  static const cashier = 'cashier_1.png';
  static const pay = 'pay.png';
  static const salesTotal = 'order_.png';
  static const saleReturn = 'sale_re.png';
  static const invoiceReturned = 'invoiceReturned.png';
}

/// One figure of a report: the title, its value, and the picture of the subject.
/// [big] is the large centred card of the profit report; otherwise the compact row.
class StatCard extends StatelessWidget {
  final String label, value;
  final String? icon; // a file name from [ReportIcons]; chosen from the label when null
  final bool big;
  final double inset;
  const StatCard({super.key, required this.label, required this.value, this.icon, this.big = false, this.inset = 8});

  /// Which picture belongs to a title; the first rule that matches wins.
  static String iconFor(String l) {
    bool has(String s) => l.contains(s);
    if (has('عدد سند') || has('عدد سندات')) return ReportIcons.invoices;
    if (has('سند قبض')) return ReportIcons.earning;
    if (has('سند صرف')) return ReportIcons.purchasing;
    if (has('الخصم المكتسب')) return ReportIcons.priceTag;
    if (has('أرباح المبيعات')) return ReportIcons.budget;
    if (has('الكمية المشتراة')) return ReportIcons.quantity;
    if (has('الكمية المباعة')) return ReportIcons.orderSold;
    if (has('الكمية الحالية')) return ReportIcons.order;
    if (has('عدد') && (has('المشتريات') || ((has('الأجلة') || has('الآجلة')) && has('الفواتير') && !has('المبيعات')))) return ReportIcons.purchasing;
    if (has('عدد') || has('الخصومات')) return ReportIcons.invoices;
    if (has('بالآجل') || has('بالأجل') || has('آجل')) return ReportIcons.earning;
    if (has('الأرباح') || has('أرباح')) return ReportIcons.purchasing;
    if (has('المشتريات') && !has('نقد')) return ReportIcons.purchasing;
    return ReportIcons.priceTag;
  }

  static final _number = RegExp(r'^(-?[\d,.]+)\s*(.*)$');

  Widget _image(double size) => Image.asset(
        ReportIcons.dir + (icon ?? iconFor(label)),
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => Icon(Icons.insert_chart_outlined, size: size * .7, color: Colors.white54),
      );

  /// «لا يوجد» (or any «لا ...» sentence) is grey; a figure is the number with its unit in light blue.
  Widget _value(double fontSize) {
    final m = _number.firstMatch(value);
    if (value.startsWith('لا ') || m == null) {
      return Text(value, textAlign: TextAlign.center, style: TextStyle(color: value.startsWith('لا ') ? const Color(0xFF8EA0B2) : Colors.white, fontSize: fontSize - (big ? 2 : 1)));
    }
    final unit = m.group(2)!;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(m.group(1)!, style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: big ? FontWeight.w400 : FontWeight.w700)),
      if (unit.isNotEmpty) ...[
        const SizedBox(width: 6),
        Text(unit, style: TextStyle(color: const Color(0xFF27B3CF), fontSize: fontSize - 5)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (big) {
      return Container(
        margin: EdgeInsets.fromLTRB(inset, 0, inset, 10),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        constraints: const BoxConstraints(minHeight: 95),
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1B4160), Color(0xFF143650)]),
          border: Border.all(color: const Color(0xFF2C4F6B), width: 1.2),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: Color(0x66031526), blurRadius: 6, offset: Offset(0, 3))],
        ),
        child: Row(children: [
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              _value(19),
            ]),
          ),
          _image(68),
        ]),
      );
    }
    return Container(
      margin: EdgeInsets.fromLTRB(inset, 0, inset, 9),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
      constraints: const BoxConstraints(minHeight: 68),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [Color(0xFF173B56), Color(0xFF0E2C44)]),
        border: Border.all(color: const Color(0xFF2C485E), width: 1.2),
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [BoxShadow(color: Color(0xAA06192A), blurRadius: 5, offset: Offset(0, 3))],
      ),
      child: Row(children: [
        Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xFF2B4F68), borderRadius: BorderRadius.circular(10)),
          child: _image(31),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700))),
        const SizedBox(width: 8),
        _value(16),
      ]),
    );
  }
}
