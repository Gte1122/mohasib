import 'report_style.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'open_file.dart';
import 'pdf_fonts.dart';
import 'pdf_service.dart';
import 'prefs.dart';

PdfColor get _teal => ReportStyle.color('thFill');
PdfColor get _dark => ReportStyle.color('h1');
PdfColor get _light => ReportStyle.color('row1');

String _day(DateTime t) => '${t.day}-${t.month}-${t.year}';

/// One table line; cells are listed right to left.
pw.Widget _row(List<String> cells, List<int> flex, {PdfColor? fill, PdfColor color = PdfColors.black, double size = 9}) => pw.Row(children: [
      for (var i = 0; i < cells.length; i++)
        pw.Expanded(
          flex: flex[i],
          child: pw.Container(
            margin: const pw.EdgeInsets.all(.6),
            padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
            alignment: pw.Alignment.center,
            color: fill,
            child: pw.Text(cells[i], textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: size, color: color)),
          ),
        ),
    ]);

pw.Widget _band(String text) => pw.Container(
      margin: const pw.EdgeInsets.symmetric(vertical: 4),
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Text(text, style: pw.TextStyle(fontSize: 13, color: ReportStyle.color('titleText'))),
    );

/// The shared page: shop name, dark strip, title band, and who printed it and when.
Future<void> _deliver(String title, List<pw.Widget> body, {required bool preview, required bool image}) async {
  final (regular, bold) = await PdfFontService.chosen();
  final now = DateTime.now();
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(28),
    maxPages: 200,
    header: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Text(Prefs.s('shopName', 'المحاسب المالي'), style: pw.TextStyle(fontSize: 14, color: ReportStyle.color('nameAr'))),
      pw.SizedBox(height: 6),
      pw.Container(height: 18, decoration: pw.BoxDecoration(color: _dark, borderRadius: pw.BorderRadius.circular(8))),
      _band(title),
    ]),
    footer: (c) => _row(['طُبع بواسطة : ${Prefs.cashier}', '${c.pageNumber}/${c.pagesCount}', 'تاريخ التقرير : ${_day(now)}'], const [1, 1, 1], size: 8),
    build: (_) => body,
  ));
  final bytes = await doc.save();
  if (image) {
    await for (final page in Printing.raster(bytes, dpi: 160)) {
      await Printing.sharePdf(bytes: await page.toPng(), filename: PdfService.fileName(title, 'png'));
    }
  } else if (preview) {
    await openWithApp(bytes, PdfService.fileName(title, 'pdf'), pdfMime);
  } else {
    await Printing.sharePdf(bytes: bytes, filename: PdfService.fileName(title, 'pdf'));
  }
}

/// Account statement. [entries] are ledger rows, [describe] words each one.
Future<void> statementPdf({
  required String who,
  required String name,
  required List<Map<String, Object?>> entries,
  required String Function(Map<String, Object?>) describe,
  required Map<int, List<String>> items,
  required String type,
  required bool preview,
  bool image = false,
}) async {
  double n(Object? v) => ((v as num?) ?? 0).toDouble();
  String cur(Map<String, Object?> e) => '${e['currency'] ?? Prefs.currency}';
  String m(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  final sorted = [...entries]..sort((a, b) => '${a['time']}'.compareTo('${b['time']}'));
  DateTime at(Map<String, Object?> e) => DateTime.tryParse('${e['time']}') ?? DateTime.now();
  const flex = [2, 3, 5, 2, 2, 3];
  final run = <String, double>{}, owed = <String, double>{}, paid = <String, double>{};
  final lines = <pw.Widget>[];
  for (var i = 0; i < sorted.length; i++) {
    final e = sorted[i], c = cur(e);
    owed[c] = (owed[c] ?? 0) + n(e['onHim']);
    paid[c] = (paid[c] ?? 0) + n(e['forHim']);
    run[c] = (run[c] ?? 0) + n(e['onHim']) - n(e['forHim']);
    final fill = i.isEven ? _light : null;
    lines.add(_row(['${e['billnum'] ?? '-'}', _day(at(e)), describe(e), n(e['forHim']) == 0 ? '-' : m(n(e['forHim'])), n(e['onHim']) == 0 ? '-' : m(n(e['onHim'])), '${m(run[c]!)}${run.length > 1 ? ' $c' : ''}'], flex, fill: fill));
    for (final line in items[e['inv_id']] ?? const <String>[]) {
      lines.add(_row([line], const [1], size: 8));
    }
  }
  await _deliver(
      'كشف حساب $who $name',
      [
        _row(['نوع العملية : $type', 'بداية من تاريخ : ${sorted.isEmpty ? '-' : _day(at(sorted.first))}', 'حتى تاريخ : ${sorted.isEmpty ? '-' : _day(at(sorted.last))}'], const [1, 1, 1], fill: _light),
        pw.SizedBox(height: 6),
        _row(const ['الرقم', 'التاريخ', 'البيان', 'له', 'عليه', 'الرصيد'], flex, fill: _teal, color: ReportStyle.color('thText')),
        ...lines,
        pw.SizedBox(height: 10),
        for (final c in run.keys) ...[
          _row(['إجمالي عليه', '${m(owed[c]!)} $c'], const [1, 2], fill: _light),
          _row(['إجمالي له', '${m(paid[c]!)} $c'], const [1, 2], fill: _light),
          _row(['الرصيد الحالي (${run[c]! >= 0 ? 'عليه' : 'له'})', '${m(run[c]!.abs())} $c'], const [1, 2], fill: _teal, color: ReportStyle.color('thText')),
        ],
      ],
      preview: preview,
      image: image);
}

/// Balance confirmation letter. [rows] are amount, currency, and who owes.
Future<void> confirmationPdf({required String who, required String name, required List<List<String>> rows, required bool preview, bool image = false}) {
  pw.Widget say(String text) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Text(text, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10)));
  pw.Widget sign(String title) => pw.Expanded(
        child: pw.Column(children: [say(title), say('الاسم : ........................'), say('التوقيع : ........................')]),
      );
  return _deliver(
      'مصادقة الأرصدة $who $name',
      [
        pw.Text('$who : $name', style: const pw.TextStyle(fontSize: 12)),
        pw.SizedBox(height: 10),
        say('تحية طيبة وبعد،'),
        say('ضمن إجراءاتنا المحاسبية نرجو منكم مطابقة ومصادقة الرصيد المسجل لديكم في دفاترنا.'),
        say('وأرصدتكم لدينا حتى يوم ${_day(DateTime.now())} هي كالتالي :'),
        pw.SizedBox(height: 10),
        _row(const ['المبلغ', 'العملة', 'البيان'], const [1, 1, 1], fill: _teal, color: ReportStyle.color('thText')),
        for (var i = 0; i < rows.length; i++) _row(rows[i], const [1, 1, 1], fill: i.isEven ? _light : null),
        pw.SizedBox(height: 18),
        say('مع العلم أنه لا توجد في دفاترنا أي أرصدة أو مسؤولية أخرى خلاف المذكور أعلاه.'),
        say('الرجاء مصادقة الرصيد وموافاتنا بالرد كتابة، مع الشكر.'),
        say('ويعد الرصيد صحيحا إذا لم تصلنا المراجعة خلال خمسة عشر يوما من تاريخه.'),
        pw.SizedBox(height: 24),
        pw.Row(children: [sign('مدير الحسابات'), sign('عن $name')]),
      ],
      preview: preview,
      image: image);
}
