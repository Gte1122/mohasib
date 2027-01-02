import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'money_words.dart';
import 'pdf_fonts.dart';
import 'pdf_service.dart';
import 'prefs.dart';
import 'report_style.dart';

/// One service operation, as its invoice words it.
class ServiceDoc {
  final String noun, name, phone, notes, symbol, currencyWord; // noun: صيانة | برمجة | خياطة | إيجار
  final int number;
  final DateTime date;
  final double amount;
  const ServiceDoc({required this.noun, required this.number, required this.date, required this.name, required this.phone, required this.amount, required this.notes, required this.symbol, required this.currencyWord});

  String get title => 'فاتورة $noun';
  String get amountText => '${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)} $symbol';
  String get words => '${moneyWords(amount)} $currencyWord لا غير';
  String get day => '${date.day}-${date.month}-${date.year}';
  String get clock => '${date.hour % 12 == 0 ? 12 : date.hour % 12}:${'${date.minute}'.padLeft(2, '0')} ${date.hour < 12 ? 'ص' : 'م'}';
  List<List<String>> get sheet => [
        [title],
        ['رقم السند', 'التاريخ', 'العميل', 'رقم الهاتف', 'المبلغ', 'البيان'],
        ['$number', day, name, phone, amountText, notes],
      ];
}

pw.Widget _cell(String text, {PdfColor? fill, PdfColor? color, double size = 9}) => pw.Container(
      margin: const pw.EdgeInsets.all(1.5),
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: fill, borderRadius: pw.BorderRadius.circular(6), border: fill == null ? pw.Border.all(width: .7) : null),
      child: pw.Text(text, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: size, color: color)),
    );

/// Cells listed right to left.
pw.Widget _row(List<(int, pw.Widget)> cells) => pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [for (final c in cells) pw.Expanded(flex: c.$1, child: c.$2)]);

Future<Uint8List> serviceA4Pdf(ServiceDoc s) async {
  final (regular, bold) = await PdfFontService.chosen();
  final dark = ReportStyle.color('h1'), light = ReportStyle.color('titleFill'), white = ReportStyle.color('titleText');
  final doc = pw.Document(theme: PdfFontService.theme(regular, bold));
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(28),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      PdfService.letterhead(),
      pw.SizedBox(height: 6),
      _row([(2, _cell('رقم السند:  ${s.number}', fill: light, color: white)), (4, _cell(s.title, fill: dark, color: white, size: 14)), (2, _cell('تاريخ الاستلام:  ${s.day}', fill: light, color: white))]),
      _row([(2, _cell('العميل')), (5, _cell(s.name)), (2, _cell('رقم الهاتف :')), (2, _cell(s.phone.isEmpty ? '-' : s.phone))]),
      _cell('نود إشعاركم أننا قيدنا عليكم مبلغ ${s.title} حسب التفاصيل التالية'),
      _row([(1, _cell('المبلغ')), (1, _cell('المبلغ كتابة'))]),
      _row([(1, _cell(s.amountText)), (1, _cell("'${s.words}'"))]),
      _cell('البيان'),
      _cell(s.notes.isEmpty ? '-' : s.notes),
      pw.SizedBox(height: 14),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        _cell('طبع بواسطة : ${Prefs.cashier.isEmpty ? 'المدير' : Prefs.cashier}', fill: dark, color: white, size: 8),
        _cell('هذا الإشعار آلي ولا يحتاج ختم أو توقيع', fill: dark, color: white, size: 8),
        _cell('${s.day}   ${s.clock}', fill: dark, color: white, size: 8),
      ]),
    ]),
  ));
  return doc.save();
}

Future<Uint8List> serviceThermalPdf(ServiceDoc s) async {
  final (regular, bold) = await PdfFontService.chosen(roll: true);
  pw.Widget line(String label, String value) => _row([(2, pw.Text(label, style: const pw.TextStyle(fontSize: 10))), (3, _cell(value, size: 11))]);
  pw.Widget center(String text, double size) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Center(child: pw.Text(text, style: pw.TextStyle(fontSize: size))));
  final doc = pw.Document(theme: PdfFontService.theme(regular, bold));
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80.copyWith(marginLeft: 6, marginRight: 6, marginTop: 6, marginBottom: 12),
    textDirection: pw.TextDirection.rtl,
    build: (_) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      _cell('التاريخ ${s.day} - ${s.clock}', size: 11),
      center(Prefs.shopName, 11),
      center(s.title, 11),
      if (s.notes.isNotEmpty) center(s.notes, 10),
      line('العميل', s.name),
      line('رقم الهاتف', s.phone.isEmpty ? '-' : s.phone),
      line('مبلغ ال${s.noun}', s.amountText),
      line('تاريخ التسليم', s.day),
    ]),
  ));
  return doc.save();
}
