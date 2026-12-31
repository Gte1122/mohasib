import 'report_style.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'names.dart';
import 'open_file.dart';
import 'pdf_fonts.dart';
import 'pdf_service.dart';
import 'prefs.dart';

PdfColor get _teal => ReportStyle.color('thFill');
PdfColor get _light => ReportStyle.color('row1');

String _day(DateTime t) => '${'${t.day}'.padLeft(2, '0')}-${'${t.month}'.padLeft(2, '0')}-${t.year}';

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

/// The shared page: letterhead, title band, and who printed it and when.
Future<void> _deliver(String title, String file, List<pw.Widget> body, {required bool preview, required bool image}) async {
  final (regular, bold) = await PdfFontService.chosen();
  final doc = pw.Document(theme: PdfFontService.theme(regular, bold));
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    textDirection: pw.TextDirection.rtl,
    margin: const pw.EdgeInsets.all(28),
    maxPages: 200,
    header: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [PdfService.letterhead(), PdfService.titleBand(title)]),
    footer: PdfService.footer,
    build: (_) => body,
  ));
  final bytes = await doc.save();
  if (image) {
    await for (final page in Printing.raster(bytes, dpi: 160)) {
      await Printing.sharePdf(bytes: await page.toPng(), filename: PdfService.fileName(file, 'png'));
    }
  } else if (preview) {
    await openWithApp(bytes, PdfService.fileName(file, 'pdf'), pdfMime);
  } else {
    await Printing.sharePdf(bytes: bytes, filename: PdfService.fileName(file, 'pdf'));
  }
}

/// The filled box above the table: the account on the right, the period on the left.
pw.Widget _info(String who, String name, String currencies, String type, String from, String to) {
  final style = pw.TextStyle(fontSize: 9, color: ReportStyle.color('titleText'));
  pw.Widget line(String text) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2), child: pw.Text(text, style: style));
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 6),
    padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 10),
    decoration: pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.circular(8)),
    child: pw.Row(children: [
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [line('اسم $who :'), line(name), line('العملة : $currencies')])),
      pw.Container(width: 1, height: 34, margin: const pw.EdgeInsets.symmetric(horizontal: 12), color: PdfColors.white),
      pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [line('نوع العملية :   $type'), line('بداية من تاريخ :   $from'), line('حتى تاريخ :   $to')])),
    ]),
  );
}

/// A total: its name on the right, the value in a filled pill.
pw.Widget _total(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(children: [
        pw.Expanded(flex: 1, child: pw.Center(child: pw.Text(label, style: const pw.TextStyle(fontSize: 9)))),
        pw.Expanded(
          flex: 2,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(color: _teal, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text(value, style: pw.TextStyle(fontSize: 9, color: ReportStyle.color('titleText'))),
          ),
        ),
      ]),
    );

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
  final side = who == 'العميل' ? 'client' : 'supplier';
  final sorted = [...entries]..sort((a, b) => '${a['time']}'.compareTo('${b['time']}'));
  DateTime at(Map<String, Object?> e) => DateTime.tryParse('${e['time']}') ?? DateTime.now();
  const flex = [3, 2, 5, 2, 2, 2];
  final run = <String, double>{}, owed = <String, double>{}, paid = <String, double>{};
  final lines = <pw.Widget>[];
  for (var i = 0; i < sorted.length; i++) {
    final e = sorted[i], c = cur(e);
    owed[c] = (owed[c] ?? 0) + n(e['onHim']);
    paid[c] = (paid[c] ?? 0) + n(e['forHim']);
    run[c] = (run[c] ?? 0) + n(e['onHim']) - n(e['forHim']);
    final fill = i.isEven ? _light : null;
    lines.add(_row([_day(at(e)), '${e['billnum'] ?? '-'}', describe(e), n(e['forHim']) == 0 ? '-' : m(n(e['forHim'])), n(e['onHim']) == 0 ? '-' : m(n(e['onHim'])), '${m(run[c]!)}${run.length > 1 ? ' $c' : ''}'], flex, fill: fill));
    for (final line in items[e['inv_id']] ?? const <String>[]) {
      lines.add(_row([line], const [1], size: 8));
    }
  }
  final today = _day(DateTime.now());
  if (sorted.isEmpty) {
    lines.add(_row([today, '-', 'رصيد افتتاحي', '-', '-', '0'], flex, fill: _light));
    run[Prefs.currency] = owed[Prefs.currency] = paid[Prefs.currency] = 0;
  }
  final title = rn('كشف حساب $who');
  await _deliver(
      title,
      'كشف_حساب_$who-$name',
      [
        _info(rn(who), name, run.keys.join(' ، '), type, sorted.isEmpty ? today : _day(at(sorted.first)), sorted.isEmpty ? today : _day(at(sorted.last))),
        _row(['التاريخ', 'الرقم', 'البيان', term('${side}_for'), term('${side}_on'), term('${side}_balance')], flex, fill: _teal, color: ReportStyle.color('thText')),
        ...lines,
        pw.SizedBox(height: 12),
        for (final c in run.keys) ...[
          _total('إجمالي ${term('${side}_on')}', '${m(owed[c]!)} $c'),
          _total('إجمالي ${term('${side}_for')}', '${m(paid[c]!)} $c'),
          _total('${term('${side}_balance')} الحالي (${run[c]! >= 0 ? term('${side}_on') : term('${side}_for')})', '${m(run[c]!.abs())} $c'),
        ],
      ],
      preview: preview,
      image: image);
}

/// «الاثنين ٢١ / ١٢ / ٢٠٢٦ م», as the letter writes its date.
String _longDay(DateTime t) {
  const days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  String ar(int v) => '$v'.split('').map((c) => '٠١٢٣٤٥٦٧٨٩'[int.parse(c)]).join();
  return '${days[t.weekday - 1]} ${ar(t.day)} / ${ar(t.month)} / ${ar(t.year)} م';
}

/// Balance confirmation letter. [rows] are amount, currency, and who owes.
Future<void> confirmationPdf({required String who, required String name, required List<List<String>> rows, required bool preview, bool image = false}) {
  pw.Widget say(String text) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 3), child: pw.Text(text, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 10)));
  pw.Widget sign(String title, {bool strong = false}) => pw.Container(
        width: 170,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Center(child: pw.Text(title, style: pw.TextStyle(fontSize: strong ? 12 : 9, fontWeight: strong ? pw.FontWeight.bold : null))),
          pw.SizedBox(height: 8),
          say('الاسم : ................................'),
          say('التوقيع : ..............................'),
        ]),
      );
  // the letter keeps three table lines even for one currency
  final table = [...rows, for (var i = rows.length; i < 3; i++) ['0', '', '']];
  return _deliver(
      'مصادقة الأرصدة',
      'مصادقة_الحساب_${who}_$name',
      [
        pw.SizedBox(height: 6),
        pw.Text('${rn(who)}: $name', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 14),
        say('تحية طيبة وبعد'),
        say('نرجو منكم مطابقة ومصادقة الأرصدة أدناه وذلك كجزء من إجراءاتنا وحساباتنا مع كافة العملاء ولما فيه من مصلحة الجميع ولما تتطلبه الحسابات القانونية'),
        pw.SizedBox(height: 6),
        say('وأرصدتكم لدينا حتى يوم ${_longDay(DateTime.now())} هي كالتالي'),
        pw.SizedBox(height: 18),
        _row(const ['المبلغ', 'العملة', 'البيان'], const [1, 1, 1], fill: _teal, color: ReportStyle.color('thText')),
        for (var i = 0; i < table.length; i++) _row(table[i], const [1, 1, 1], fill: i.isEven ? _light : null),
        pw.SizedBox(height: 30),
        say('مع العلم أنه لا يوجد في دفاترنا أي أرصدة أخرى أو مسؤولية، خلاف الأمور المذكورة أعلاه'),
        pw.SizedBox(height: 6),
        say('الرجاء مصادقة الرصيد وموافاتنا بالرد كتابة، مع الشكر'),
        say('علمًا بأن الرصيد صحيح إذا لم تتم المراجعة خلال خمسة عشر يومًا من تاريخه'),
        pw.SizedBox(height: 30),
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [sign('مدير الحسابات'), sign('عن $name', strong: true)]),
      ],
      preview: preview,
      image: image);
}
