import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../open_file.dart';
import '../pdf_service.dart';
import '../ui.dart';
import '../widgets.dart';
import '../xlsx.dart';

/// One table of a report. [head] and [rows] are in reading order (right to left).
class ReportSection {
  final String? title;
  final List<String> head;
  final List<List<String>> rows;
  ReportSection(this.head, this.rows, {this.title});
}

class ReportDoc {
  final String title;
  final List<(String, String)> stats;
  final List<ReportSection> sections;
  ReportDoc(this.title, {this.stats = const [], this.sections = const []});

  List<List<String>> get asSheet => [
        [title],
        for (final s in stats) [s.$1, s.$2],
        for (final s in sections) ...[
          if (stats.isNotEmpty || sections.length > 1) <String>[],
          if (s.title != null) [s.title!],
          s.head,
          ...s.rows,
        ],
      ];
}

/// "طباعة التقرير": PDF or Excel, open / share / share as image.
Future<void> printReport(BuildContext context, ReportDoc Function() build, {Widget? header, Widget? footer, String? label}) async {
  var excel = false;
  final action = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        backgroundColor: C.bg,
        insetPadding: const EdgeInsets.all(14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: header != null ? null : const Text('طباعة التقرير', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (header != null) header,
              ExportChoices(excel: excel, onExcel: (v) => set(() => excel = v), label: label ?? (excel ? 'تقرير إكسل' : 'تقرير PDF'), onAction: (a) => Navigator.pop(c, a)),
              if (footer != null) footer,
            ]),
          ),
        ),
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      backgroundColor: Colors.white,
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(),
        SizedBox(height: 12),
        Text('جاري تجهيز التقرير', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        SizedBox(height: 6),
        Text('يتم الآن إنشاء ملف التقرير\nقد يستغرق التقرير الكبير بعض الوقت حسب كمية البيانات\nيرجى عدم إغلاق التطبيق', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontSize: 12)),
      ]),
    ),
  );
  var loading = true;
  void done() {
    if (loading && context.mounted) Navigator.of(context, rootNavigator: true).pop();
    loading = false;
  }

  try {
    final doc = build();
    if (excel) {
      final bytes = xlsxBytes(doc.asSheet);
      done();
      if (action == 'open') {
        await openWithApp(bytes, 'report.xlsx', xlsxMime);
      } else {
        await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: xlsxMime)], fileNameOverrides: ['report.xlsx']));
      }
    } else {
      final bytes = await PdfService.sections(doc.title, doc.stats, [for (final s in doc.sections) (s.title, s.head, s.rows)]);
      if (action == 'image') {
        final files = <XFile>[];
        await for (final page in Printing.raster(bytes, dpi: 130)) {
          files.add(XFile.fromData(await page.toPng(), mimeType: 'image/png'));
        }
        done();
        await SharePlus.instance.share(ShareParams(files: files, fileNameOverrides: [for (var i = 0; i < files.length; i++) 'report_${i + 1}.png']));
      } else {
        done();
        if (action == 'open') {
          await openWithApp(bytes, 'report.pdf', pdfMime);
        } else {
          await Printing.sharePdf(bytes: bytes, filename: 'report.pdf');
        }
      }
    }
  } catch (e) {
    done();
    if (context.mounted) toast(context, 'تعذر إنشاء التقرير: $e');
  }
}

/// PDF | إكسل, then فتح / مشاركة / مشاركة كصورة in one row.
class ExportChoices extends StatelessWidget {
  final bool excel;
  final void Function(bool) onExcel;
  final String label;
  final void Function(String) onAction;
  const ExportChoices({super.key, required this.excel, required this.onExcel, required this.label, required this.onAction});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(child: GradBtn('PDF', icon: Icons.picture_as_pdf, outlined: true, on: !excel, onTap: () => onExcel(false))),
          const SizedBox(width: 10),
          Expanded(child: GradBtn('إكسل', icon: Icons.table_chart, outlined: true, on: excel, onTap: () => onExcel(true))),
        ]),
        Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12))),
        Row(children: [
          Expanded(child: GradBtn('فتح', height: 44, onTap: () => onAction('open'))),
          const SizedBox(width: 8),
          Expanded(child: GradBtn('مشاركة', height: 44, onTap: () => onAction('share'))),
          if (!excel) ...[
            const SizedBox(width: 8),
            Expanded(child: GradBtn('مشاركة كصورة', height: 44, onTap: () => onAction('image'))),
          ],
        ]),
      ]);
}

/// Every report screen: title, "?" help, extra buttons, print.
class ReportPage extends StatelessWidget {
  final String title;
  final String? help;
  final List<Widget> actions;
  final ReportDoc Function()? doc;
  final Widget body;
  const ReportPage({super.key, required this.title, this.help, this.actions = const [], this.doc, required this.body});

  @override
  Widget build(BuildContext context) => AppPage(
        title: title,
        actions: [
          if (help != null)
            IconButton(
              tooltip: 'شرح',
              icon: const Icon(Icons.help_outline),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  backgroundColor: C.card,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                  title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                  content: Text(help!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.7)),
                ),
              ),
            ),
          ...actions,
          if (doc != null) IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: () => printReport(context, doc!)),
        ],
        body: body,
      );
}

/// A row of equal tabs, the chosen one filled.
class Segments extends StatelessWidget {
  final List<String> labels;
  final int value;
  final void Function(int) onChanged;
  const Segments(this.labels, this.value, this.onChanged, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
                  decoration: BoxDecoration(color: i == value ? C.thead : Colors.transparent, borderRadius: BorderRadius.circular(18)),
                  child: Text(labels[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: i == value ? Colors.white : Colors.white60)),
                ),
              ),
            ),
        ]),
      );
}

/// Statistic cards, one per row: icon, label, value. Zero shows as "لا يوجد".
class StatGrid extends StatelessWidget {
  final List<(String, String)> stats;
  const StatGrid(this.stats, {super.key});

  static (IconData, Color) _icon(String l) {
    if (l.contains('عدد')) return (Icons.receipt_long, const Color(0xFF3FA7E0));
    if (l.contains('أرباح') || l.contains('الأرباح')) return (Icons.trending_up, const Color(0xFFF2B233));
    if (l.contains('خصم') || l.contains('الخصومات')) return (Icons.percent, const Color(0xFFEF7C3C));
    if (l.contains('آجل')) return (Icons.toll, const Color(0xFF7E8CF0));
    if (l.contains('مشتريات') || l.contains('الشراء')) return (Icons.shopping_bag, const Color(0xFFF2A23A));
    return (Icons.sell, const Color(0xFF43B77A));
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(10), children: [
        for (final s in stats)
          Container(
            margin: const EdgeInsets.only(bottom: 9),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white10)),
            child: Row(children: [
              Container(
                width: 38,
                height: 34,
                decoration: BoxDecoration(color: _icon(s.$1).$2.withValues(alpha: .22), borderRadius: BorderRadius.circular(11)),
                child: Icon(_icon(s.$1).$1, size: 21, color: _icon(s.$1).$2),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(s.$1, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: s.$2 == 'لا يوجد' ? .04 : .12), borderRadius: BorderRadius.circular(12)),
                child: Text(s.$2, textAlign: TextAlign.center, style: TextStyle(color: s.$2 == 'لا يوجد' ? Colors.white38 : Colors.white, fontSize: s.$2 == 'لا يوجد' ? 11 : 14, fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
      ]);
}

/// Zero or nothing reads "لا يوجد".
String orNone(num? v) => v == null || v.abs() < 1e-9 ? 'لا يوجد' : money(v);

Widget chip(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black87)),
    );

const chipGreen = Color(0xFFBDEBBD), chipRed = Color(0xFFF6B8B8);

/// The table under a report's filters, with a message when it is empty.
class ReportTable extends StatelessWidget {
  final List<String> head;
  final List<int>? flex;
  final int count;
  final String empty;
  final List<Widget> Function(int i) cells;
  final void Function(int i)? onTap;
  const ReportTable({super.key, required this.head, this.flex, required this.count, required this.cells, this.onTap, this.empty = 'لا توجد بيانات'});

  @override
  Widget build(BuildContext context) => Column(children: [
        THead(head, flex: flex),
        Expanded(
          child: count == 0
              ? Center(child: Text(empty, style: const TextStyle(color: Colors.white54)))
              : ListView.builder(itemCount: count, itemBuilder: (_, i) => TRow(cells(i), flex: flex, index: i, onTap: onTap == null ? null : () => onTap!(i))),
        ),
      ]);
}

/// The outlined search box of the report screens.
Widget searchField(String hint, void Function(String) onChanged) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: TextField(
        onChanged: onChanged,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Colors.white60, fontSize: 13),
          isDense: true,
          filled: true,
          fillColor: C.card,
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.white30)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: C.teal)),
        ),
      ),
    );

Widget pickList(String value, List<String> options, void Function(String) onChanged) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: PillDrop(value: options.contains(value) ? value : options.first, items: options, onChanged: onChanged),
    );

/// "قبل 6 ساعات"
String ago(String iso, [DateTime? now]) {
  final t = DateTime.tryParse(iso);
  if (t == null) return '';
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'الآن';
  if (d.inHours < 1) return 'قبل ${d.inMinutes} دقيقة';
  if (d.inDays < 1) return 'قبل ${d.inHours} ساعة';
  return 'قبل ${d.inDays} يوم';
}

String dayOf(Object? iso) {
  final d = DateTime.tryParse('$iso');
  return d == null ? '' : '${d.day}-${d.month}-${d.year}';
}

/// Adds the period to a WHERE clause on [col].
void inPeriod(List<String> where, List<Object?> args, DateTimeRange? range, [String col = 'time']) {
  if (range == null) return;
  where.add('$col >= ? AND $col < ?');
  args.addAll([range.start.toIso8601String(), range.end.add(const Duration(days: 1)).toIso8601String()]);
}
