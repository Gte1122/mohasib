import 'report_style.dart';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'money_words.dart';
import 'pdf_fonts.dart';
import 'prefs.dart';
import 'names.dart';
import 'thermal.dart';

/// A receipt or payment voucher: boxed form on A4, short slip on a 58/80 mm roll.
Future<Uint8List> voucherPdf({
  required String title,
  required int number,
  required DateTime date,
  required String account,
  required String box,
  required double amount,
  required String currency,
  required String statement,
  required double balance,
  bool roll = false,
}) async {
  title = rn(title);
  final (regular, bold) = await PdfFontService.chosen(roll: roll);
  final shop = Prefs.s('shopName', 'المحاسب المالي');
  final day = '${date.day}-${date.month}-${date.year}';
  final money = amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2);
  final owed = '${balance.abs().toStringAsFixed(0)} $currency';
  final owedLabel = balance >= 0 ? 'الرصيد عليكم' : 'الرصيد لكم';
  final teal = ReportStyle.color('titleFill'), dark = ReportStyle.color('h1');

  pw.Widget cell(String text, {PdfColor? fill, double size = 10}) => pw.Container(
        margin: const pw.EdgeInsets.all(2),
        padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(color: fill, border: fill == null ? pw.Border.all() : null, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Text(text, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: size, color: fill == null ? (roll ? PdfColors.black : ReportStyle.color('text')) : PdfColors.white)),
      );
  // children are listed right to left
  pw.Widget row(List<(int, pw.Widget)> cells) => pw.Row(children: [for (final (flex, w) in cells) pw.Expanded(flex: flex, child: w)]);

  final List<pw.Widget> body = roll
      ? [
          cell('التاريخ $day'),
          pw.Text(shop, textAlign: pw.TextAlign.center),
          pw.Text(title, textAlign: pw.TextAlign.center),
          pw.Text(statement, textAlign: pw.TextAlign.center),
          for (final (label, value) in [('رقم السند', '$number'), ('الحساب', account), ('المبلغ', '$money $currency'), (owedLabel, owed)])
            row([(2, pw.Text(label, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9))), (3, cell(value))]),
          pw.SizedBox(height: 4),
          pw.Text('طُبع بواسطة : ${Prefs.cashier}', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9)),
        ]
      : [
          pw.Text(shop, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 10),
          pw.Container(height: 24, decoration: pw.BoxDecoration(color: dark, borderRadius: pw.BorderRadius.circular(10))),
          pw.SizedBox(height: 10),
          row([(2, cell('رقم السند : $number', fill: teal)), (4, cell(title, fill: dark, size: 16)), (2, cell('التاريخ : $day', fill: teal))]),
          row([(2, cell('الحساب')), (5, cell(account)), (2, cell('الصندوق :')), (2, cell(box))]),
          cell('نفيدكم بأننا قيدنا المبلغ في حسابكم حسب التفاصيل التالية'),
          row([(1, cell('المبلغ')), (1, cell('عملة الحساب'))]),
          row([(1, cell(money)), (1, cell(currency))]),
          cell('${moneyWords(amount)} $currency لا غير'),
          cell('البيان'),
          cell(statement),
          row([(1, cell('إجمالي $owedLabel')), (1, cell(owed))]),
          pw.SizedBox(height: 12),
          row([(2, cell('طُبع بواسطة : ${Prefs.cashier}', fill: dark, size: 8)), (3, cell('هذا الإشعار آلي ولا يحتاج ختم أو توقيع', fill: dark, size: 8)), (2, cell(day, fill: dark, size: 8))]),
        ];

  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: roll ? ReportStyle.roll(Thermal.wide ? 80 : 58) : PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    textDirection: pw.TextDirection.rtl,
    margin: roll ? null : const pw.EdgeInsets.all(28),
    build: (_) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: body),
  ));
  return doc.save();
}
