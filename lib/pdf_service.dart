import 'report_style.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart' show PlatformException;
import 'package:share_plus/share_plus.dart';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'db.dart';
import 'label_settings.dart';
import 'open_file.dart';
import 'pdf_fonts.dart';
import 'prefs.dart';
import 'services.dart';
import 'names.dart';
import 'thermal.dart';
import 'widgets.dart';

/// Builds an A4 invoice PDF. Arabic font is fetched via `printing` (needs internet on first use).
class PdfService {
  // ---------- report format (chosen in "تنسيق تقارير PDF") ----------
  /// Thermal printers print black only; set by each builder.
  static bool _mono = false;
  static PdfColor get _accent => _mono ? PdfColors.black : ReportStyle.color('thFill');
  static PdfColor get _tint {
    if (_mono) return PdfColors.white;
    return ReportStyle.color('row1');
  }

  static pw.BoxDecoration? get _headFill => Prefs.b('pdfFillHeader', true) ? pw.BoxDecoration(color: _accent) : null;
  static PdfColor get _headText => _mono ? PdfColors.black : Prefs.b('pdfFillHeader', true) ? ReportStyle.color('thText') : _accent;
  static pw.TableBorder get _border => Prefs.b('pdfLines')
      ? pw.TableBorder.all(color: PdfColors.grey600)
      : pw.TableBorder(top: pw.BorderSide(color: _accent), bottom: pw.BorderSide(color: _accent));

  /// The shop identity from "إعدادات الفواتير": Arabic on the right, logo, English on the left.
  static pw.Widget letterhead({bool roll = false}) {
    final path = Prefs.s('logo');
    final logo = path.isNotEmpty && File(path).existsSync() ? pw.MemoryImage(File(path).readAsBytesSync()) : null;
    pw.Widget side(List<String> lines, pw.TextDirection dir) => pw.Column(children: [
          for (var i = 0; i < lines.length; i++)
            if (lines[i].isNotEmpty)
              pw.Text(lines[i],
                  textDirection: dir,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: i == 0 ? (roll ? 11 : 16) : null, fontWeight: i == 0 ? pw.FontWeight.bold : null)),
        ]);
    final ar = side([Prefs.shopName, Prefs.shopPhone, Prefs.s('address'), if (Prefs.taxNumber.isNotEmpty) 'الرقم الضريبي: ${Prefs.taxNumber}', if (!const ['', '0'].contains(Prefs.s('commercialNo'))) 'السجل التجاري: ${Prefs.s('commercialNo')}'], pw.TextDirection.rtl);
    final enLines = [Prefs.s('shopNameEn'), Prefs.s('shopPhoneEn'), Prefs.s('addressEn')];
    final en = enLines.every((e) => e.isEmpty) ? null : side(enLines, pw.TextDirection.ltr);
    final image = logo == null ? null : pw.Image(logo, width: roll ? 50 : 70, height: roll ? 50 : 70, fit: pw.BoxFit.contain);
    if (roll) {
      return pw.Column(children: [if (image != null) image, ar, if (en != null) en]);
    }
    pw.Widget name(String text, String color, double size) => pw.Text(text, style: pw.TextStyle(fontSize: size, color: ReportStyle.color(color), fontWeight: pw.FontWeight.bold));
    final filled = Prefs.b('pdfFillHeader', true);
    pw.Widget end(String phone) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(phone.isEmpty ? '-' : phone, textDirection: pw.TextDirection.ltr, style: pw.TextStyle(fontSize: 10, color: ReportStyle.color(filled ? 'hText' : 'h1'))));
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            name(Prefs.shopName, 'nameAr', 15),
            if (Prefs.s('shopNameEn').isNotEmpty) name(Prefs.s('shopNameEn'), 'nameEn', 11),
            for (final line in [Prefs.s('address'), if (Prefs.taxNumber.isNotEmpty) 'الرقم الضريبي: ${Prefs.taxNumber}', if (!const ['', '0'].contains(Prefs.s('commercialNo'))) 'السجل التجاري: ${Prefs.s('commercialNo')}'])
              if (line.isNotEmpty) pw.Text(line, style: const pw.TextStyle(fontSize: 9)),
          ]),
        ),
        if (image != null) image,
      ]),
      pw.SizedBox(height: 6),
      pw.Container(
        height: 30,
        padding: const pw.EdgeInsets.symmetric(horizontal: 10),
        decoration: pw.BoxDecoration(color: filled ? ReportStyle.color('h1') : null, border: pw.Border.all(color: ReportStyle.color('h1')), borderRadius: pw.BorderRadius.circular(10)),
        child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          end(Prefs.shopPhone),
          pw.Container(width: 130, height: 20, decoration: pw.BoxDecoration(color: ReportStyle.color('h2'), borderRadius: const pw.BorderRadius.vertical(bottom: pw.Radius.circular(12)))),
          end(Prefs.s('shopPhoneEn')),
        ]),
      ),
      pw.SizedBox(height: 4),
    ]);
  }

  /// The rounded band that names the report, under the letterhead.
  static pw.Widget titleBand(String text, {bool mono = false}) => pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.symmetric(vertical: 4),
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        alignment: pw.Alignment.center,
        decoration: mono ? null : pw.BoxDecoration(color: ReportStyle.color('titleFill'), borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Text(text, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: mono ? PdfColors.black : ReportStyle.color('titleText'))),
      );

  /// Who printed, the page, and when: the last line of every report.
  static pw.Widget footer(pw.Context c) {
    final now = DateTime.now();
    String two(int v) => '$v'.padLeft(2, '0');
    final time = '${now.hour % 12 == 0 ? 12 : now.hour % 12}:${two(now.minute)} ${now.hour < 12 ? 'ص' : 'م'}';
    final style = pw.TextStyle(fontSize: 8, color: ReportStyle.color('h1'));
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 6),
      padding: const pw.EdgeInsets.only(top: 5),
      decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: ReportStyle.color('h1')))),
      child: pw.Row(children: [
        pw.Expanded(child: pw.Text('طبع بواسطة : ${Prefs.cashier.isEmpty ? 'المدير' : Prefs.cashier}', style: style)),
        pw.Expanded(child: pw.Center(child: pw.Text('${c.pageNumber}/${c.pagesCount}', style: style))),
        pw.Expanded(child: pw.Align(alignment: pw.Alignment.centerLeft, child: pw.Text('تاريخ التقرير : ${two(now.day)}/${two(now.month)}/${now.year}   $time', style: style))),
      ]),
    );
  }

  /// ZATCA simplified invoice code: seller, tax number, time, total, tax as TLV in base64.
  static String taxQr(String seller, String number, String time, double total, double tax) {
    final out = <int>[];
    for (final (i, v) in [seller, number, time, total.toStringAsFixed(2), tax.toStringAsFixed(2)].indexed) {
      final b = utf8.encode(v);
      out
        ..add(i + 1)
        ..add(b.length > 255 ? 255 : b.length)
        ..addAll(b.take(255));
    }
    return base64Encode(out);
  }

  /// A4 by default, or a 58mm receipt when [roll] is set.
  static Future<Uint8List> invoice(Kind kind, int invId, {bool roll = false, double? rollMm, bool dispatch = false}) async {
    _mono = roll;
    final d = await Db.get();
    final inv = (await d.query(kind.invTable, where: '_id = ?', whereArgs: [invId])).first;
    final lines = await d.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [invId]);
    final partyId = inv['client_id'];
    final found = partyId == null ? const <Map<String, Object?>>[] : await d.query(kind.partyTable, where: '_id = ?', whereArgs: [partyId]);
    final party = found.isEmpty ? null : found.first;
    final stores = <Object?, Object?>{};
    final showStore = !roll && Prefs.b('printStoreName');
    if (showStore) {
      for (final p in await d.query('products', columns: ['_id', 'storageN'])) {
        stores[p['_id']] = p['storageN'];
      }
    }
    final (font, bold) = await PdfFontService.chosen(roll: roll);
    final doc = pw.Document(theme: PdfFontService.theme(font, bold));
    final sale = kind == Kind.sale;
    final ret = inv['returnedinvoice'] == 1;
    final title = dispatch ? 'أمر صرف رقم ${inv['invoiceNum']}' : '${ret ? 'مردود ' : 'فاتورة '}${kind.title} رقم ${inv['invoiceNum']}';
    final total = (inv['total'] as num).toDouble();
    final paid = (inv['prepayment'] as num).toDouble();

    pw.Widget cell(String t, {bool head = false}) => pw.Padding(
          padding: pw.EdgeInsets.all(roll ? 2 : 5),
          child: pw.Text(t, style: pw.TextStyle(fontSize: roll ? 7 : null, fontWeight: head ? pw.FontWeight.bold : null, color: head ? _headText : (_mono ? null : ReportStyle.color('cellText')))),
        );
    String qty(Map<String, Object?> l) =>
        '${money(l['quantity'] as num)}${((l['bonus'] as num?) ?? 0) > 0 ? ' +${money(l['bonus'] as num)}' : ''} ${l['unitName'] ?? ''}';

    List<pw.Widget> taxRows() {
      if (!sale && kind != Kind.buy) return const [];
      final tax = ((inv['tax'] as num?) ?? 0).toDouble();
      if (!Prefs.b('taxLines') || tax <= 0) return const [];
      final sum = lines.fold<double>(0, (t, l) => t + ((l['total'] as num?) ?? 0));
      if (sum <= 0) return const [];
      pw.Widget row(List<String> v, {bool head = false}) => pw.Row(children: [
            for (var i = 0; i < v.length; i++)
              pw.Expanded(flex: i == 0 ? 3 : 2, child: pw.Text(v[i], textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, fontWeight: head ? pw.FontWeight.bold : null))),
          ]);
      final included = Prefs.b('taxIncluded');
      return [
        pw.SizedBox(height: 6),
        pw.Text('بنود الضريبة', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 9)),
        row(['الصنف', 'بدون ضريبة', 'الضريبة', 'المجموع'], head: true),
        for (final l in lines)
          () {
            final value = ((l['total'] as num?) ?? 0).toDouble();
            final share = tax * value / sum;
            final net = included ? value - share : value;
            return row(['${l['brandname']}', net.toStringAsFixed(2), share.toStringAsFixed(2), (net + share).toStringAsFixed(2)]);
          }(),
      ];
    }

    List<pw.Widget> body() => [
          letterhead(roll: roll),
          pw.SizedBox(height: 8),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            color: Prefs.b('pdfFillTitle', true) ? (_mono ? PdfColors.black : ReportStyle.color('titleFill')) : null,
            child: pw.Text(title,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: roll ? 10 : 16, fontWeight: pw.FontWeight.bold, color: _mono ? (Prefs.b('pdfFillTitle', true) ? PdfColors.white : PdfColors.black) : ReportStyle.color(Prefs.b('pdfFillTitle', true) ? 'titleText' : 'docTitle'))),
          ),
          pw.Text('التاريخ: ${fmtDate('${inv['time']}')}'),
          if ((inv['name'] ?? '').toString().isNotEmpty) pw.Text('${kind.partyLabel}: ${inv['name']}'),
          if (sale && Prefs.b('printClientPhone') && party != null) ...[
            if ('${party['phone'] ?? ''}'.isNotEmpty) pw.Text('الهاتف: ${party['phone']}'),
            if ('${party['address'] ?? ''}'.isNotEmpty) pw.Text('العنوان: ${party['address']}'),
          ],
          pw.SizedBox(height: 8),
          if (dispatch)
            pw.TableHelper.fromTextArray(headers: ['الكمية', 'الصنف'], data: [for (final l in lines) [qty(l), '${l['brandname']}']], cellAlignment: pw.Alignment.center, border: _border)
          else
          pw.Table(
            border: _border,
            columnWidths: {0: pw.FlexColumnWidth(roll ? 2.4 : 4), 1: const pw.FlexColumnWidth(1.2), 2: const pw.FlexColumnWidth(1.5), 3: const pw.FlexColumnWidth(1.7), if (showStore) 4: const pw.FlexColumnWidth(2)},
            children: [
              pw.TableRow(decoration: _headFill, children: [
                cell('الصنف', head: true), cell('الكمية', head: true), cell('السعر', head: true), cell('الإجمالي', head: true),
                if (showStore) cell('المخزن', head: true),
              ]),
              for (final (n, l) in lines.indexed)
                pw.TableRow(decoration: n.isOdd && Prefs.b('pdfZebra', true) ? pw.BoxDecoration(color: _tint) : null, children: [
                  cell('${l['brandname']}'), cell(qty(l)), cell(money(l['price'] as num)), cell(money(l['total'] as num)),
                  if (showStore) cell('${stores[l['product_id']] ?? ''}'),
                ]),
            ],
          ),
          pw.SizedBox(height: 8),
          if (!dispatch) ...[
          if (((inv['discount'] as num?) ?? 0) > 0) pw.Text('الخصم: ${moneyC(inv['discount'] as num)}'),
          if (((inv['tax'] as num?) ?? 0) > 0) pw.Text('الضريبة: ${moneyC(inv['tax'] as num)}'),
          pw.Text('إجمالي الفاتورة: ${moneyC(total)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: roll ? 10 : 14)),
          pw.Text('المدفوع: ${moneyC(paid)}'),
          ...taxRows(),
          if (sale && Prefs.b('taxQr') && ((inv['tax'] as num?) ?? 0) > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Center(
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: taxQr(Prefs.shopName, Prefs.taxNumber, '${inv['time']}', total, (inv['tax'] as num).toDouble()),
                  width: roll ? 80 : 100,
                  height: roll ? 80 : 100,
                ),
              ),
            ),
          if (total - paid > 0.001) pw.Text('المتبقي: ${moneyC(total - paid)}'),
          if (Prefs.b('printDebt') && party != null)
            pw.Text('${sale ? 'المديونية على العميل' : 'الرصيد للمورد'}: ${moneyC((party['totalremainOne'] as num?) ?? 0)}'),
          ],
          if ((inv['notes'] ?? '').toString().isNotEmpty) pw.Text('ملاحظات: ${inv['notes']}'),
          if ((inv['cashier'] ?? '').toString().isNotEmpty) pw.Text('الكاشير: ${inv['cashier']}'),
          if (Prefs.s('footerNote').isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: pw.Center(child: pw.Text(Prefs.s('footerNote'), textAlign: pw.TextAlign.center))),
          if (sale && Prefs.b('showSeller')) ...[
            pw.SizedBox(height: roll ? 14 : 30),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('توقيع البائع: ........'), pw.Text('توقيع المستلم: ........')]),
            pw.SizedBox(height: 10),
          ],
        ];

    // The small (thermal) sales/purchase receipt: boxed rows exactly like the original app.
    List<pw.Widget> rollBody() {
      pw.Widget box(String t, {bool bold = false}) => pw.Container(
            width: double.infinity,
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: .8), borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text(t, style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : null)),
          );
      pw.Widget labeled(String label, String value) => pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Row(children: [
              pw.SizedBox(width: 46, child: pw.Text(label, style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold))),
              pw.SizedBox(width: 3),
              pw.Expanded(child: box(value)),
            ]),
          );
      pw.Widget tc(String t, {bool head = false}) => pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 1),
            child: pw.Text(t, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: head ? 7.5 : 7, fontWeight: head ? pw.FontWeight.bold : null)),
          );
      final qtySum = lines.fold<double>(0, (a, l) => a + ((l['quantity'] as num?) ?? 0).toDouble());
      final tax = ((inv['tax'] as num?) ?? 0).toDouble();
      final disc = ((inv['discount'] as num?) ?? 0).toDouble();
      final sub = total - tax + disc;
      final taxPct = sub > 0 ? tax * 100 / sub : 0;
      final cash = inv['type'] == 1;
      final meth = ['دفع نقدي', 'بطاقة/شبكة', 'تحويل بنكي'][((inv['payMeth'] as num?)?.toInt() ?? 0).clamp(0, 2)];
      return [
        pw.Container(
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: .8), borderRadius: pw.BorderRadius.circular(10)),
          child: pw.Text('التاريخ: ${fmtDate('${inv['time']}')}', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 5),
        letterhead(roll: true),
        pw.SizedBox(height: 3),
        pw.Center(child: pw.Text('${ret ? 'مردود ' : 'فاتورة '}${kind.title}', style: const pw.TextStyle(fontSize: 9))),
        labeled('رقم الفاتورة', '${inv['invoiceNum']}'),
        if ((inv['name'] ?? '').toString().isNotEmpty) labeled(kind.partyLabel, '${inv['name']}'),
        pw.SizedBox(height: 5),
        pw.Table(
          border: pw.TableBorder.all(width: .6),
          columnWidths: {0: const pw.FlexColumnWidth(2.6), 1: const pw.FlexColumnWidth(1.3), 2: const pw.FlexColumnWidth(1.2), 3: const pw.FlexColumnWidth(1.4), 4: const pw.FlexColumnWidth(1.2)},
          children: [
            pw.TableRow(children: [tc('الصنف', head: true), tc('مستهلك', head: true), tc('السعر', head: true), tc('الكمية', head: true), tc('الإجمالي', head: true)]),
            for (final l in lines)
              pw.TableRow(children: [tc('${l['brandname']}'), tc('-'), tc(money(l['price'] as num)), tc(qty(l)), tc(money(l['total'] as num))]),
          ],
        ),
        pw.Divider(thickness: 1, height: 8),
        pw.Center(child: pw.Text('إجمالي الكمية : ${money(qtySum)}', style: const pw.TextStyle(fontSize: 8.5))),
        pw.SizedBox(height: 2),
        labeled('المجموع الفرعي', moneyC(sub)),
        if (disc > 0) labeled('الخصم', moneyC(disc)),
        labeled('الضريبة ${money(taxPct)}%', moneyC(tax)),
        labeled('الإجمالي', moneyC(total)),
        labeled(cash ? 'مدفوع نقداً' : 'مدفوع', moneyC(paid)),
        if (total - paid > 0.001) labeled('المتبقي', moneyC(total - paid)),
        labeled('طريقة الدفع', meth),
        labeled('شروط الدفع', cash ? 'نقداً' : 'آجل'),
        if (sale) pw.Padding(padding: const pw.EdgeInsets.only(top: 5), child: pw.Center(child: pw.Text('نسبة الربح من المستهلك 0%', style: const pw.TextStyle(fontSize: 8.5)))),
        ...taxRows(),
        if (sale && Prefs.b('taxQr') && tax > 0)
          pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Center(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: taxQr(Prefs.shopName, Prefs.taxNumber, '${inv['time']}', total, tax), width: 80, height: 80))),
        if ((inv['notes'] ?? '').toString().isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 4), child: pw.Text('ملاحظات: ${inv['notes']}')),
        if (Prefs.s('footerNote').isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Center(child: pw.Text(Prefs.s('footerNote'), textAlign: pw.TextAlign.center))),
        pw.SizedBox(height: 6),
        pw.Center(child: pw.Text('طُبع بواسطة : ${(inv['cashier'] ?? '').toString().isEmpty ? 'المدير' : inv['cashier']}', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold))),
        pw.SizedBox(height: 8),
      ];
    }

    final copies = sale && Prefs.b('printTwo') ? 2 : 1;
    for (var i = 0; i < copies; i++) {
      if (roll) {
        doc.addPage(pw.Page(
          pageFormat: ReportStyle.roll(rollMm ?? 58, side: rollMm == null ? 2 : 1),
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: font, bold: bold).copyWith(defaultTextStyle: pw.TextStyle(font: font, fontBold: bold, fontSize: 8)),
          build: (_) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: dispatch ? body() : rollBody()),
        ));
      } else {
        doc.addPage(pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => body(),
        ));
      }
    }
    return doc.save();
  }

  static Future<void> share(Kind kind, int invId) async {
    final bytes = await invoice(kind, invId);
    await Printing.sharePdf(bytes: bytes, filename: fileName('${kind == Kind.sale ? 'فاتورة_مبيعات' : 'فاتورة_مشتريات'} $invId', 'pdf'));
  }

  static Future<void> print(Kind kind, int invId, {bool roll = false}) async {
    if (Thermal.a4) {
      roll = false;
      final action = Prefs.s('a4Action', 'open');
      if (action == 'share') return share(kind, invId);
      if (action == 'image') {
        await for (final page in Printing.raster(await invoice(kind, invId), dpi: 150)) {
          await SharePlus.instance.share(ShareParams(files: [XFile.fromData(await page.toPng(), mimeType: 'image/png')], fileNameOverrides: [fileName('${kind == Kind.sale ? 'فاتورة_مبيعات' : 'فاتورة_مشتريات'} $invId', 'png')]));
        }
        return;
      }
    }
    if (roll && Thermal.ready) {
      try {
        return await Thermal.printPdf(await invoice(kind, invId, roll: true, rollMm: Thermal.widthMm));
      } on PlatformException catch (_) {
        // printer out of reach: fall through to the system print dialog
      }
    }
    // by default the file opens in a PDF app; the print screen only when chosen
    if (Prefs.s('pdfAction', 'open') == 'print') {
      await Printing.layoutPdf(onLayout: (_) => invoice(kind, invId, roll: roll));
      return;
    }
    await openWithApp(await invoice(kind, invId, roll: roll, rollMm: roll ? Thermal.widthMm : null), fileName('${kind == Kind.sale ? 'فاتورة_مبيعات' : 'فاتورة_مشتريات'} $invId', 'pdf'), pdfMime);
  }

  /// The newest sales invoice; false when there is none yet.
  static Future<bool> printLastSale() async {
    final d = await Db.get();
    final r = await d.query('saleinvoices',
        columns: ['_id'], where: 'returnedinvoice = 0 AND (isArchived IS NULL OR isArchived = 0)', orderBy: '_id DESC', limit: 1);
    if (r.isEmpty) return false;
    await print(Kind.sale, r.first['_id'] as int);
    return true;
  }

  static pw.Page _flow({required PdfPageFormat pageFormat, required pw.TextDirection textDirection, required pw.EdgeInsets margin, required int maxPages, required pw.BuildCallback header, required pw.BuildCallback footer, required pw.BuildListCallback build}) {
    if (pageFormat.width >= PdfPageFormat.a4.width) {
      return pw.MultiPage(pageFormat: pageFormat, textDirection: textDirection, margin: margin, maxPages: maxPages, header: header, footer: footer, build: build);
    }
    return pw.Page(
      pageFormat: ReportStyle.roll(pageFormat.width / PdfPageFormat.mm),
      textDirection: textDirection,
      margin: margin,
      build: (c) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [header(c), ...build(c), footer(c)]),
    );
  }

  /// The roll chosen on the home screen, for the thermal printer exports.
  static PdfPageFormat get rollPaper => PdfPageFormat((Thermal.wide ? 80 : 58) * PdfPageFormat.mm, 297 * PdfPageFormat.mm);

  /// A file name from a report's own title and number.
  static String fileName(String title, String ext) => '${title.trim().replaceAll(RegExp(r'[\\/:*?"<>|()\s]+'), '_')}.$ext';

  /// A report with statistic boxes and any number of tables. Cells are given right to left.
  static Future<Uint8List> sections(String title, List<(String, String)> stats, List<(String?, List<String>, List<List<String>>)> tables, {bool roll = false}) async {
    _mono = roll;
    final (font, bold) = await PdfFontService.chosen(roll: roll);
    final doc = pw.Document(theme: PdfFontService.theme(font, bold));
    doc.addPage(_flow(
      pageFormat: roll ? rollPaper : PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: pw.EdgeInsets.all(roll ? 6 : 24),
      maxPages: 1000,
      header: (_) => pw.Column(children: [
        letterhead(roll: _mono),
        titleBand(title, mono: _mono),
        pw.SizedBox(height: 6),
      ]),
      footer: footer,
      build: (_) => [
        if (stats.isNotEmpty)
          pw.Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in stats)
              pw.Container(
                width: 130,
                padding: const pw.EdgeInsets.all(6),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: _accent)),
                child: pw.Column(children: [pw.Text(s.$1, style: const pw.TextStyle(fontSize: 9)), pw.Text(s.$2, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))]),
              ),
          ]),
        for (final t in tables) ...[
          pw.SizedBox(height: 8),
          if (t.$1 != null) pw.Text(t.$1!, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
          // the pdf table is laid out left to right, so the columns go in reversed
          pw.TableHelper.fromTextArray(
            headers: t.$2.reversed.toList(),
            data: [for (final r in t.$3) r.reversed.toList()],
            cellAlignment: pw.Alignment.center,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: _headText),
            cellStyle: pw.TextStyle(fontSize: 9, color: _mono ? PdfColors.black : ReportStyle.color('cellText')),
            rowDecoration: _mono ? null : pw.BoxDecoration(color: ReportStyle.color('row2')),
            headerDecoration: _headFill,
            border: _border,
            oddRowDecoration: Prefs.b('pdfZebra', true) ? pw.BoxDecoration(color: _tint) : null,
          ),
        ],
      ],
    ));
    return doc.save();
  }

  /// Generic table report as PDF (used by the report screens).
  static Future<void> report(String title, List<String> head, List<List<String>> rows, {required bool preview, bool image = false, String note = '', bool roll = false, bool printer = false}) async {
    title = rn(title);
    head = [for (final h in head) rn(h)];
    _mono = roll;
    final (font, bold) = await PdfFontService.chosen(roll: roll);
    final doc = pw.Document(theme: PdfFontService.theme(font, bold));
    doc.addPage(_flow(
      pageFormat: roll ? rollPaper : PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: pw.EdgeInsets.all(roll ? 6 : 24),
      maxPages: 1000,
      header: (_) => pw.Column(children: [
        letterhead(roll: _mono),
        titleBand(title, mono: _mono),
        pw.SizedBox(height: 6),
      ]),
      footer: footer,
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: head,
          data: rows,
          cellAlignment: pw.Alignment.center,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10, color: _headText),
          cellStyle: pw.TextStyle(fontSize: 9, color: _mono ? PdfColors.black : ReportStyle.color('cellText')),
            rowDecoration: _mono ? null : pw.BoxDecoration(color: ReportStyle.color('row2')),
          headerDecoration: _headFill,
          border: _border,
          oddRowDecoration: Prefs.b('pdfZebra', true) ? pw.BoxDecoration(color: _tint) : null,
        ),
        if (note.isNotEmpty) pw.Padding(padding: const pw.EdgeInsets.only(top: 8), child: pw.Center(child: pw.Text(note, textAlign: pw.TextAlign.center))),
      ],
    ));
    final bytes = await doc.save();
    if (printer) {
      await Thermal.printPdf(bytes);
    } else if (image) {
      await for (final page in Printing.raster(bytes, pages: [0], dpi: 150)) {
        final png = await page.toPng();
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(png, mimeType: 'image/png')], fileNameOverrides: [fileName(title, 'png')]));
        break;
      }
    } else if (preview) {
      await openWithApp(bytes, fileName(title, 'pdf'), pdfMime);
    } else {
      await Printing.sharePdf(bytes: bytes, filename: fileName(title, 'pdf'));
    }
  }

  /// Barcode stickers, laid out with the sizes chosen in the barcode settings.
  static Future<void> barcodeLabels(Map<String, Object?> p, int copies) async {
    final (font, _) = await PdfFontService.cairo();
    final doc = pw.Document(theme: PdfFontService.theme(font, null));
    final (h, w) = LabelSettings.size;
    final code = '${p['barcode'] ?? ''}';
    // "PDF" off: the stickers go to the receipt printer, one under the other
    final thermal = !LabelSettings.pdf && Thermal.ready;
    final paper = Thermal.widthMm;
    final mm = PdfPageFormat.mm;
    final lw = thermal && !LabelSettings.grid && w > paper - 2 ? paper - 2 : w;
    final price = '${money(p['price'] as num?)}${LabelSettings.showCurrency ? ' ${Prefs.currency}' : ''}';
    pw.Widget label() => pw.SizedBox(
          width: (lw - (LabelSettings.grid ? 0.05 : 0)) * mm,
          height: (h - (LabelSettings.grid ? 0.05 : 0)) * mm,
          child: pw.Transform.translate(
            offset: PdfPoint(LabelSettings.offsetX * mm, -LabelSettings.offsetY * mm),
            child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
              if (LabelSettings.showName) pw.Text('${p['name']}', textDirection: pw.TextDirection.rtl, maxLines: 1, style: pw.TextStyle(fontSize: (h * 0.2).clamp(5, 12).toDouble())),
              pw.Expanded(
                child: pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 1),
                  child: pw.BarcodeWidget(barcode: LabelSettings.qr ? pw.Barcode.qrCode() : pw.Barcode.code128(), data: code, drawText: false),
                ),
              ),
              if (LabelSettings.showNumber && !LabelSettings.qr) pw.Text(code, style: pw.TextStyle(fontSize: (h * 0.16).clamp(5, 10).toDouble())),
              if (LabelSettings.showPrice) pw.Text(price, textDirection: pw.TextDirection.rtl, style: pw.TextStyle(fontSize: (h * 0.26).clamp(6, 14).toDouble(), fontWeight: pw.FontWeight.bold)),
            ]),
          ),
        );
    if (thermal) {
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(paper * PdfPageFormat.mm, double.infinity, marginAll: PdfPageFormat.mm),
        build: (_) => pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [for (var i = 0; i < copies; i++) label()]),
      ));
      final bytes = await doc.save();
      try {
        return await Thermal.printPdf(bytes);
      } on PlatformException catch (_) {
        // printer out of reach: fall back to the system print dialog
        await Printing.layoutPdf(onLayout: (_) async => bytes);
        return;
      }
    }
    if (LabelSettings.grid) {
      final per = LabelSettings.columns * LabelSettings.rows;
      for (var start = 0; start < copies; start += per) {
        final n = (copies - start).clamp(0, per);
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Wrap(children: [for (var i = 0; i < n; i++) label()]),
        ));
      }
    } else {
      for (var i = 0; i < copies; i++) {
        doc.addPage(pw.Page(pageFormat: PdfPageFormat(w * mm, h * mm, marginAll: 0), build: (_) => label()));
      }
    }
    await openWithApp(await doc.save(), 'barcode.pdf', pdfMime);
  }
}
