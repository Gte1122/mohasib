import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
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
Future<void> printReport(BuildContext context, ReportDoc Function() build) async {
  var excel = false;
  final action = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('طباعة التقرير', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Segments(const ['PDF', 'إكسل'], excel ? 1 : 0, (i) => set(() => excel = i == 1), light: true),
          const SizedBox(height: 10),
          Text(excel ? 'تقرير إكسل' : 'تقرير PDF', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 13)),
          const SizedBox(height: 6),
          GradBtn('فتح', icon: Icons.visibility, onTap: () => Navigator.pop(c, 'open')),
          const SizedBox(height: 6),
          GradBtn('مشاركة', icon: Icons.share, onTap: () => Navigator.pop(c, 'share')),
          if (!excel) ...[
            const SizedBox(height: 6),
            GradBtn('مشاركة كصورة', icon: Icons.image, onTap: () => Navigator.pop(c, 'image')),
          ],
        ]),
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
      // no file-viewer plugin: "فتح" goes through the system sheet as well
      final bytes = xlsxBytes(doc.asSheet);
      done();
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], fileNameOverrides: ['report.xlsx']));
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
          await Printing.layoutPdf(onLayout: (_) async => bytes);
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
                  backgroundColor: Colors.white,
                  title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 15)),
                  content: Text(help!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 13)),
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
  final bool light;
  const Segments(this.labels, this.value, this.onChanged, {super.key, this.light = false});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: light ? const Color(0xFFE6E9EE) : C.card, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: i == value ? C.blue : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                  child: Text(labels[i], textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: i == value || !light ? Colors.white : Colors.black54)),
                ),
              ),
            ),
        ]),
      );
}

/// Statistic cards, two per row. Zero shows as "لا يوجد".
class StatGrid extends StatelessWidget {
  final List<(String, String)> stats;
  const StatGrid(this.stats, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, box) => SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in stats)
              Container(
                width: (box.maxWidth - 24) / 2,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: Column(children: [
                  Text(s.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(s.$2, textAlign: TextAlign.center, style: const TextStyle(color: C.blue, fontSize: 15, fontWeight: FontWeight.bold)),
                ]),
              ),
          ]),
        ),
      );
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

Widget searchField(String hint, void Function(String) onChanged) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: WField(hint: hint, fill: Colors.white, prefix: const Icon(Icons.search, color: Colors.black38, size: 18), onChanged: onChanged),
    );

Widget pickList(String value, List<String> options, void Function(String) onChanged) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: DropdownButton<String>(
        value: options.contains(value) ? value : options.first,
        isDense: true,
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o, style: const TextStyle(fontSize: 12)))],
        onChanged: (v) => onChanged(v!),
      ),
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
