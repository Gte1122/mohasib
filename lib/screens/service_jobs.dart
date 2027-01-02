import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_assets.dart';
import '../db.dart';
import '../lock.dart';
import '../money_words.dart';
import '../notify.dart';
import '../open_file.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../service_pdf.dart';
import '../services.dart';
import '../thermal.dart';
import '../ui.dart';
import '../widgets.dart';
import '../xlsx.dart';
import 'boxes_screen.dart';
import 'parties_screen.dart' show whatsappMark;
import 'report_widgets.dart' show ago, dayOf;

/// The words each section uses.
class JobKind {
  final String noun, add, report, running, done, dateHead, amountHead, doneHead;
  const JobKind(this.noun, this.add, this.report, this.running, this.done, this.dateHead, this.amountHead, this.doneHead);
  static const all = {
    'maintenance': JobKind('صيانة', 'إضافة صيانة', 'الصيانة', 'غير مكتملة', 'انتهت', 'موعد الصيانة', 'المبلغ', 'إنتهت'),
    'tailoring': JobKind('خياطة', 'إضافة خياطة', 'الخياطة', 'جارية', 'انتهت', 'موعد التسليم', 'المبلغ المحصل', 'انتهت'),
    'rental': JobKind('إيجار', 'إضافة تأجير', 'الإيجار', 'جاري', 'انتهى', 'موعد الاستلام', 'المبلغ المحصل', 'انتهى'),
  };
}

bool jobDone(Map<String, Object?> o) => const ['منتهي', 'سُلّم'].contains(o['status']);

String _amount(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// «تقرير الصيانة للعميل»: the operations of one customer in one section.
class ClientJobsScreen extends StatefulWidget {
  final String kind;
  final Map<String, Object?> client;
  const ClientJobsScreen({super.key, required this.kind, required this.client});
  @override
  State<ClientJobsScreen> createState() => _ClientJobsScreenState();
}

class _ClientJobsScreenState extends State<ClientJobsScreen> {
  static const flex = [1, 3, 3, 3, 2];
  List<Map<String, Object?>> rows = [];
  bool loaded = false;

  JobKind get words => JobKind.all[widget.kind]!;
  String get name => '${widget.client['name']}';
  String get phone => '${widget.client['phone'] ?? ''}';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await (await Db.get()).query('service_orders',
        where: 'kind = ? AND clientId = ? AND COALESCE(isArchived,0) = 0', whereArgs: [widget.kind, widget.client['_id']], orderBy: 'time DESC');
    if (mounted) {
      setState(() {
        rows = r;
        loaded = true;
      });
    }
  }

  Future<void> open([Map<String, Object?>? job]) async {
    if (job == null && widget.kind == 'maintenance' && (!await allowed(context, 'إنشاء طلب صيانة') || !mounted)) return;
    final boxes = await listBoxes();
    final first = await maintenanceBoxId();
    if (!mounted) return;
    if (boxes.isEmpty || first == null) return blockToast(context, 'أضف صندوقاً أولاً');
    final saved = await showDialog<bool>(context: context, builder: (_) => JobDialog(kind: widget.kind, client: widget.client, job: job, boxes: boxes, firstBox: first));
    if (saved != true || !mounted) return;
    toast(context, 'تمت العملية بنجاح');
    load();
  }

  void message(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return AppPage(
      title: 'تقرير ${words.report} للعميل $name',
      fab: GradBtn(words.add, height: 40, width: 130, onTap: () => open()),
      body: Column(children: [
        Container(
          margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            IconButton(icon: const Icon(Icons.phone, color: Colors.white), onPressed: digits.isEmpty ? null : () => message(Uri.parse('tel:$phone'))),
            Expanded(child: Text(name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15))),
            IconButton(icon: const Icon(Icons.sms, color: Colors.amber), onPressed: digits.isEmpty ? null : () => message(Uri.parse('sms:$phone'))),
            IconButton(icon: whatsappMark, onPressed: digits.isEmpty ? null : () => message(Uri.parse('https://wa.me/$digits'))),
          ]),
        ),
        THead(['العدد', words.dateHead, words.amountHead, 'البيان', words.doneHead], flex: flex),
        Expanded(
          child: loaded && rows.isEmpty
              ? const Center(child: Text('لا توجد عمليات لهذا العميل', style: TextStyle(color: Colors.white70)))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final o = rows[i];
                    final v = (o['amount'] as num?)?.toDouble() ?? 0;
                    return TRow([
                      Text('${i + 1}'),
                      Text('${dayOf(o['time'])}\n${ago('${o['time']}')}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFEDEDED), borderRadius: BorderRadius.circular(6)),
                        child: Text('${_amount(v)} ${currencySymbol('${o['currency'] ?? Prefs.currency}')}', textAlign: TextAlign.center),
                      ),
                      Text('${o['notes'] ?? ''}', textAlign: TextAlign.center),
                      Icon(jobDone(o) ? Icons.check_circle_outline : Icons.cancel_outlined, color: jobDone(o) ? Colors.green : Colors.red, size: 20),
                    ], flex: flex, index: i, onTap: () => open(o));
                  },
                ),
        ),
      ]),
    );
  }
}

/// Adding, editing or (once finished) only printing one operation.
class JobDialog extends StatefulWidget {
  final String kind;
  final Map<String, Object?> client;
  final Map<String, Object?>? job;
  final List<Map<String, Object?>> boxes;
  final int firstBox;
  const JobDialog({super.key, required this.kind, required this.client, required this.job, required this.boxes, required this.firstBox});
  @override
  State<JobDialog> createState() => _JobDialogState();
}

class _JobDialogState extends State<JobDialog> {
  late final amount = TextEditingController(text: _initialAmount());
  late final notes = TextEditingController(text: '${widget.job?['notes'] ?? ''}');
  late String type = '${widget.job?['type'] ?? 'صيانة'}';
  late bool done = widget.job != null && jobDone(widget.job!);
  late DateTime when = DateTime.tryParse('${widget.job?['time'] ?? ''}') ?? DateTime.now();
  late int box = _initialBox();
  bool saving = false;

  JobKind get words => JobKind.all[widget.kind]!;
  bool get locked => widget.job != null && jobDone(widget.job!);
  bool get programming => widget.kind == 'maintenance' && Prefs.b('sec_programming');
  String get noun => widget.kind == 'maintenance' ? type : words.noun;

  String _initialAmount() {
    final v = (widget.job?['amount'] as num?)?.toDouble() ?? 0;
    return v == 0 ? '' : _amount(v);
  }

  int _initialBox() {
    final saved = widget.job?['boxId'];
    return widget.boxes.any((b) => b['_id'] == saved) ? saved as int : widget.firstBox;
  }

  String get currency => boxCurrency(widget.boxes.firstWhere((b) => b['_id'] == box));
  String boxLabel(Map<String, Object?> b) => '${b['name']}  ${currencySymbol(boxCurrency(b))}';

  Future<void> pickWhen() async {
    final d = await showDatePicker(context: context, initialDate: when, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(when));
    if (!mounted) return;
    setState(() => when = DateTime(d.year, d.month, d.day, t?.hour ?? when.hour, t?.minute ?? when.minute));
  }

  Future<void> print() async {
    var number = (widget.job?['_id'] as int?) ?? 0;
    if (number == 0) {
      final r = await (await Db.get()).rawQuery('SELECT COALESCE(MAX(_id),0)+1 n FROM service_orders');
      number = (r.first['n'] as num).toInt();
    }
    if (!mounted) return;
    await printJob(
        context,
        ServiceDoc(
            noun: noun,
            number: number,
            date: when,
            name: '${widget.client['name']}',
            phone: '${widget.client['phone'] ?? ''}',
            amount: num0(amount.text),
            notes: notes.text.trim(),
            symbol: currencySymbol(currency),
            currencyWord: currency.split(' ').first));
  }

  Future<void> save() async {
    if (locked) return blockToast(context, 'لا يمكن تعديل الحالة بعد الانتهاء من العملية');
    if (saving) return;
    saving = true;
    final value = num0(amount.text);
    final c = widget.client;
    await Svc.saveServiceJob(widget.job, {
      'kind': widget.kind,
      'clientId': c['_id'],
      'name': c['name'],
      'phone': c['phone'],
      'address': c['address'],
      'notes': notes.text.trim(),
      'notifyVia': c['notifyVia'] ?? 'whatsapp',
      'status': done ? 'منتهي' : 'جديد',
      'time': when.toIso8601String(),
      'dueDate': when.toIso8601String(),
      'type': programming || widget.job?['type'] != null ? type : null,
      'currency': currency,
    }, value, box);
    // the customer hears once, when a repair is first marked finished
    if (done && widget.kind == 'maintenance') await notifyServiceDone({'name': c['name'], 'phone': c['phone'], 'notifyVia': c['notifyVia']});
    if (mounted) Navigator.pop(context, true);
  }

  Widget choice(String label, bool on, VoidCallback? tap) => Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn(label, height: 34, outlined: true, on: on, onTap: tap)));

  Widget line(String label, Widget field) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [SizedBox(width: 72, child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 12))), Expanded(child: field)]),
      );

  @override
  Widget build(BuildContext context) {
    final value = num0(amount.text);
    final title = locked ? 'للطباعة فقط' : (widget.job == null ? 'إضافة $noun' : 'تعديل $noun');
    return BlurDialog(
      title: title,
      actions: [
        GradBtn('إلغاء', red: true, width: 90, onTap: () => Navigator.pop(context, false)),
        GradBtn('حفظ', width: 90, onTap: save),
      ],
      children: [
        if (widget.job == null && programming)
          Row(children: [for (final t in const ['صيانة', 'برمجة']) choice(t, type == t, () => setState(() => type = t))])
        else if (widget.job != null && widget.kind == 'maintenance')
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('نوع العملية : $type', style: const TextStyle(color: Colors.white))),
        Row(children: [
          if (!locked) choice(words.running, !done, () => setState(() => done = false)),
          choice(words.done, done, locked ? null : () => setState(() => done = true)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: GradBtn('${dayOf(when.toIso8601String())}   ${TimeOfDay.fromDateTime(when).format(context)}', height: 34, onTap: locked ? null : pickWhen)),
          IconButton(icon: Image.asset(AppAssets.printer, width: 30, height: 30), onPressed: print),
        ]),
        if (!locked)
          line('إضافة لـ :', PillDrop(
              value: boxLabel(widget.boxes.firstWhere((b) => b['_id'] == box)),
              items: [for (final b in widget.boxes) boxLabel(b)],
              onChanged: (v) => setState(() => box = widget.boxes.firstWhere((b) => boxLabel(b) == v)['_id'] as int))),
        line('المبلغ', WField(c: amount, hint: 'المبلغ بالـ$currency', number: true, center: true, onChanged: (_) => setState(() {}))),
        if (value > 0) Text("'${moneyWords(value)} ${currency.split(' ').first}'", style: const TextStyle(color: Colors.white70, fontSize: 11)),
        line('البيان', WField(c: notes, center: true)),
      ],
    );
  }
}

/// «طباعة السند»: the A4 document and the thermal receipt of one operation.
Future<void> printJob(BuildContext context, ServiceDoc doc) {
  var excel = false;
  Future<void> run(bool thermal, String what) async {
    final file = '${doc.noun}_للعميل_${doc.name}';
    if (excel) {
      final bytes = xlsxBytes(doc.sheet);
      if (what == 'open') return openWithApp(bytes, PdfService.fileName(file, 'xlsx'), xlsxMime);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: xlsxMime)], fileNameOverrides: [PdfService.fileName(file, 'xlsx')]));
      return;
    }
    final Uint8List pdf = await (thermal ? serviceThermalPdf(doc) : serviceA4Pdf(doc));
    if (what == 'open') return openWithApp(pdf, PdfService.fileName(file, 'pdf'), pdfMime);
    if (what == 'print') {
      try {
        await Thermal.printPdf(pdf);
      } catch (_) {
        await Printing.layoutPdf(onLayout: (_) async => pdf); // no receipt printer: the phone's printing
      }
      return;
    }
    if (what == 'image') {
      await for (final page in Printing.raster(pdf, dpi: 200)) {
        await Printing.sharePdf(bytes: await page.toPng(), filename: PdfService.fileName(file, 'png'));
      }
      return;
    }
    await Printing.sharePdf(bytes: pdf, filename: PdfService.fileName(file, 'pdf'));
  }

  Widget row(String title, bool thermal) => Column(children: [
        const SizedBox(height: 10),
        Text(title, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: GradBtn('فتح', height: 38, onTap: () => run(thermal, 'open'))),
          const SizedBox(width: 5),
          Expanded(child: GradBtn('مشاركة', height: 38, onTap: () => run(thermal, 'share'))),
          if (!excel) const SizedBox(width: 5),
          if (!excel) Expanded(child: GradBtn('مشاركة كصورة', height: 38, onTap: () => run(thermal, 'image'))),
        ]),
      ]);

  return showDialog(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (c, set) => BlurDialog(title: 'طباعة السند', children: [
        Row(children: [
          Expanded(child: GradBtn('PDF', icon: Icons.picture_as_pdf, height: 38, outlined: true, on: !excel, onTap: () => set(() => excel = false))),
          const SizedBox(width: 6),
          Expanded(child: GradBtn('إكسل', icon: Icons.calculate_outlined, height: 38, outlined: true, on: excel, onTap: () => set(() => excel = true))),
        ]),
        row(excel ? 'ملف إكسل' : 'مستند A4', false),
        if (!excel) row('مستند للطابعة الحرارية', true),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(iconSize: 34, icon: whatsappMark, onPressed: () => run(false, 'share')),
          const SizedBox(width: 18),
          IconButton(iconSize: 34, icon: Image.asset(AppAssets.printer, width: 34, height: 34), onPressed: () => run(true, 'print')),
        ]),
      ]),
    ),
  );
}
