import 'package:share_plus/share_plus.dart';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'db.dart';
import 'prefs.dart';
import 'services.dart';
import 'widgets.dart';

/// Builds an A4 invoice PDF. Arabic font is fetched via `printing` (needs internet on first use).
class PdfService {
  /// A4 by default, or a 58mm receipt when [roll] is set.
  static Future<Uint8List> invoice(Kind kind, int invId, {bool roll = false}) async {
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
    final font = await PdfGoogleFonts.cairoRegular();
    final bold = await PdfGoogleFonts.cairoBold();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: bold));
    final sale = kind == Kind.sale;
    final ret = inv['returnedinvoice'] == 1;
    final title = '${ret ? 'مردود ' : 'فاتورة '}${kind.title} رقم ${inv['invoiceNum']}';
    final total = (inv['total'] as num).toDouble();
    final paid = (inv['prepayment'] as num).toDouble();

    pw.Widget cell(String t, {bool head = false}) => pw.Padding(
          padding: pw.EdgeInsets.all(roll ? 2 : 5),
          child: pw.Text(t, style: pw.TextStyle(fontSize: roll ? 7 : null, fontWeight: head ? pw.FontWeight.bold : null)),
        );
    String qty(Map<String, Object?> l) =>
        '${money(l['quantity'] as num)}${((l['bonus'] as num?) ?? 0) > 0 ? ' +${money(l['bonus'] as num)}' : ''} ${l['unitName'] ?? ''}';

    List<pw.Widget> body() => [
          pw.Center(child: pw.Text(Prefs.shopName, style: pw.TextStyle(fontSize: roll ? 12 : 22, fontWeight: pw.FontWeight.bold))),
          if (Prefs.shopPhone.isNotEmpty) pw.Center(child: pw.Text('هاتف: ${Prefs.shopPhone}')),
          if (Prefs.taxNumber.isNotEmpty) pw.Center(child: pw.Text('الرقم الضريبي: ${Prefs.taxNumber}')),
          pw.SizedBox(height: 8),
          pw.Text(title, style: pw.TextStyle(fontSize: roll ? 10 : 16, fontWeight: pw.FontWeight.bold)),
          pw.Text('التاريخ: ${fmtDate('${inv['time']}')}'),
          if ((inv['name'] ?? '').toString().isNotEmpty) pw.Text('${kind.partyLabel}: ${inv['name']}'),
          if (sale && Prefs.b('printClientPhone') && party != null) ...[
            if ('${party['phone'] ?? ''}'.isNotEmpty) pw.Text('الهاتف: ${party['phone']}'),
            if ('${party['address'] ?? ''}'.isNotEmpty) pw.Text('العنوان: ${party['address']}'),
          ],
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey600),
            columnWidths: {0: pw.FlexColumnWidth(roll ? 2.4 : 4), 1: const pw.FlexColumnWidth(1.2), 2: const pw.FlexColumnWidth(1.5), 3: const pw.FlexColumnWidth(1.7), if (showStore) 4: const pw.FlexColumnWidth(2)},
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: PdfColors.grey300), children: [
                cell('الصنف', head: true), cell('الكمية', head: true), cell('السعر', head: true), cell('الإجمالي', head: true),
                if (showStore) cell('المخزن', head: true),
              ]),
              for (final l in lines)
                pw.TableRow(children: [
                  cell('${l['brandname']}'), cell(qty(l)), cell(money(l['price'] as num)), cell(money(l['total'] as num)),
                  if (showStore) cell('${stores[l['product_id']] ?? ''}'),
                ]),
            ],
          ),
          pw.SizedBox(height: 8),
          if (((inv['discount'] as num?) ?? 0) > 0) pw.Text('الخصم: ${moneyC(inv['discount'] as num)}'),
          if (((inv['tax'] as num?) ?? 0) > 0) pw.Text('الضريبة: ${moneyC(inv['tax'] as num)}'),
          pw.Text('إجمالي الفاتورة: ${moneyC(total)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: roll ? 10 : 14)),
          pw.Text('المدفوع: ${moneyC(paid)}'),
          if (total - paid > 0.001) pw.Text('المتبقي: ${moneyC(total - paid)}'),
          if (Prefs.b('printDebt') && party != null)
            pw.Text('${sale ? 'المديونية على العميل' : 'الرصيد للمورد'}: ${moneyC((party['totalremainOne'] as num?) ?? 0)}'),
          if ((inv['notes'] ?? '').toString().isNotEmpty) pw.Text('ملاحظات: ${inv['notes']}'),
          if ((inv['cashier'] ?? '').toString().isNotEmpty) pw.Text('الكاشير: ${inv['cashier']}'),
          if (sale && Prefs.b('showSeller')) ...[
            pw.SizedBox(height: roll ? 14 : 30),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [pw.Text('توقيع البائع: ........'), pw.Text('توقيع المستلم: ........')]),
            pw.SizedBox(height: 10),
          ],
        ];

    final copies = sale && Prefs.b('printTwo') ? 2 : 1;
    for (var i = 0; i < copies; i++) {
      if (roll) {
        doc.addPage(pw.Page(
          pageFormat: const PdfPageFormat(58 * PdfPageFormat.mm, double.infinity, marginAll: 2 * PdfPageFormat.mm),
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: font, bold: bold).copyWith(defaultTextStyle: pw.TextStyle(font: font, fontBold: bold, fontSize: 8)),
          build: (_) => pw.Column(mainAxisSize: pw.MainAxisSize.min, crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: body()),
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
    await Printing.sharePdf(bytes: bytes, filename: 'invoice_$invId.pdf');
  }

  static Future<void> print(Kind kind, int invId, {bool roll = false}) async {
    await Printing.layoutPdf(onLayout: (_) => invoice(kind, invId, roll: roll));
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

  /// Generic table report as PDF (used by the report screens).
  static Future<void> report(String title, List<String> head, List<List<String>> rows, {required bool preview, bool image = false}) async {
    final font = await PdfGoogleFonts.cairoRegular();
    final bold = await PdfGoogleFonts.cairoBold();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: bold));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Column(children: [
        pw.Center(child: pw.Text(Prefs.shopName, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
        pw.Center(child: pw.Text(title)),
        pw.SizedBox(height: 6),
      ]),
      footer: (c) => pw.Text('تاريخ التقرير: ${fmtDate(DateTime.now().toIso8601String())}   ${c.pageNumber}/${c.pagesCount}', style: const pw.TextStyle(fontSize: 9)),
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: head,
          data: rows,
          cellAlignment: pw.Alignment.center,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.lightBlue100),
        ),
      ],
    ));
    final bytes = await doc.save();
    if (image) {
      await for (final page in Printing.raster(bytes, pages: [0], dpi: 150)) {
        final png = await page.toPng();
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(png, mimeType: 'image/png')], fileNameOverrides: ['report.png']));
        break;
      }
    } else if (preview) {
      await Printing.layoutPdf(onLayout: (_) async => bytes);
    } else {
      await Printing.sharePdf(bytes: bytes, filename: 'report.pdf');
    }
  }

  /// Barcode stickers, laid out with the sizes chosen in the barcode settings.
  static Future<void> barcodeLabels(Map<String, Object?> p, int copies) async {
    final font = await PdfGoogleFonts.cairoRegular();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: font));
    final w = Prefs.i('bc_width', 50).toDouble(), h = Prefs.i('bc_height', 30).toDouble();
    final top = Prefs.i('bc_gapTop', 0).toDouble(), bottom = Prefs.i('bc_gapBottom', 0).toDouble(), between = Prefs.i('bc_gapBetween', 0).toDouble();
    final code = '${p['barcode'] ?? ''}';
    pw.Widget label() => pw.Container(
          margin: pw.EdgeInsets.only(bottom: between),
          child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
            pw.SizedBox(height: top),
            pw.BarcodeWidget(barcode: pw.Barcode.code128(), data: code, width: w * PdfPageFormat.mm, height: h * PdfPageFormat.mm, drawText: false),
            if (Prefs.b('bc_num')) pw.Text(code, style: const pw.TextStyle(fontSize: 8)),
            if (Prefs.b('bc_name')) pw.Text('${p['name']}  ${money(p['price'] as num?)}', textDirection: pw.TextDirection.rtl, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: bottom),
          ]),
        );
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(20),
      build: (_) => [pw.Wrap(spacing: 6, runSpacing: 6, children: [for (var i = 0; i < copies; i++) label()])],
    ));
    await Printing.layoutPdf(onLayout: (_) async => doc.save());
  }
}
