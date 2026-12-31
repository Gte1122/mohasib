import 'package:flutter/material.dart';
import 'entry_actions.dart';
import '../db.dart';
import '../lock.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'employees_screen.dart';
import 'home_icons.dart';
import 'report_widgets.dart';

/// "تسجيل مصروف جديد" form + shortcuts, like the original.
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  final notes = TextEditingController();
  final amount = TextEditingController();
  DateTime date = DateTime.now();
  int method = 0;
  bool tried = false, busy = false;
  List<Map<String, Object?>> boxes = [];
  int? boxId;

  @override
  void initState() {
    super.initState();
    listBoxes().then((b) => mounted ? setState(() { boxes = b; boxId = b.isEmpty ? null : b.first['_id'] as int; }) : null);
  }

  Future<void> save() async {
    setState(() => tried = true);
    shakeRequired();
    final v = num0(amount.text).toDouble();
    if (busy || boxId == null || v <= 0 || notes.text.trim().isEmpty) return;
    busy = true;
    try {
      await Svc.addExpense(v, notes.text.trim(), boxId!, date: date, method: method);
      if (!mounted) return;
      notes.clear();
      amount.clear();
      setState(() {
        tried = false;
        date = DateTime.now();
      });
      toast(context, 'تم حفظ المصروف');
    } finally {
      busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final box = boxes.where((b) => b['_id'] == boxId).firstOrNull;
    final currency = box == null ? Prefs.currency : boxCurrency(box);
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    return AppPage(
      title: box == null ? 'المصروفات' : 'المصروفات ${box['name']}',
      actions: [
        if (boxes.length > 1)
          IconButton(tooltip: 'تغيير الصندوق', icon: const Icon(Icons.currency_exchange), onPressed: () => setState(() => boxId = boxes[(boxes.indexWhere((b) => b['_id'] == boxId) + 1) % boxes.length]['_id'] as int)),
      ],
      body: ListView(padding: const EdgeInsets.all(10), children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.card, border: Border.all(color: Colors.white10), borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Center(child: TileIcon('مصروف', size: 76)),
            const Center(child: Text('تسجيل مصروف جديد', style: TextStyle(fontWeight: FontWeight.bold))),
            const SizedBox(height: 8),
            Row(children: [
              const Text('خصم من : '),
              Expanded(child: boxPill(boxes, boxId, (v) => setState(() => boxId = v))),
            ]),
            WField(c: notes, label: 'البيان', hint: 'مثل: فاتورة كهرباء', error: tried && notes.text.trim().isEmpty, onChanged: (_) => setState(() {})),
            WField(c: amount, label: 'المبلغ', hint: 'المبلغ بال$currency', number: true, center: true, error: tried && num0(amount.text) <= 0, onChanged: (_) => setState(() {}), suffix: Padding(padding: const EdgeInsets.all(12), child: Text(currencySymbol(currency), style: const TextStyle(color: C.blue2)))),
            const SizedBox(height: 10),
            DateAndMethod(date: date, method: method, onDate: (v) => setState(() => date = v), onMethod: (v) => setState(() => method = v)),
            const SizedBox(height: 10),
            GradBtn('حفظ', height: 42, onTap: save),
          ]),
        ),
        const SizedBox(height: 12),
        GradBtn('تقرير بالمصروفات', height: 42, onTap: () => go(ExpensesReport(boxId: boxId))),
        const SizedBox(height: 8),
        GradBtn('شؤون الموظفين', height: 42, onTap: () async {
          if (await allowed(context, 'عرض الموظفين') && context.mounted && await guard(context, 'lockEmployeeView')) go(const EmployeesScreen());
        }),
      ]),
    );
  }
}

class ExpensesReport extends StatefulWidget {
  final int? boxId;
  const ExpensesReport({super.key, this.boxId});
  @override
  State<ExpensesReport> createState() => _ExpensesReportState();
}

class _ExpensesReportState extends State<ExpensesReport> {
  List<Map<String, Object?>> rows = [];
  List<Map<String, Object?>> boxes = [];
  late int? boxId = widget.boxId; // null = all boxes
  DateTimeRange? range;
  String q = '';

  Future<void> load() async {
    final d = await Db.get();
    final w = StringBuffer('(isArchived IS NULL OR isArchived = 0) AND notes LIKE ?');
    final args = <Object?>['%$q%'];
    if (boxId != null) {
      w.write(' AND boxId = ?');
      args.add(boxId);
    }
    if (range != null) {
      w.write(' AND time >= ? AND time < ?');
      args.addAll([range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()]);
    }
    final r = await d.query('expenses', where: w.toString(), whereArgs: args, orderBy: 'time DESC');
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    listBoxes(all: true).then((b) => mounted ? setState(() => boxes = b) : null);
    load();
  }

  String get title {
    final box = boxes.where((b) => b['_id'] == boxId).toList();
    return box.isEmpty ? 'تقرير بالمصروفات' : 'تقرير بمصروفات ${box.first['name']}';
  }

  void printDialog(double total) => printReport(
        context,
        () => ReportDoc('$title - الإجمالي ${moneyC(total)}', sections: [
          ReportSection(['التاريخ', 'البيان', 'المبلغ'], [
            for (final r in rows) [fmtDate('${r['time']}').substring(0, 10), '${r['notes']}', money(r['money'] as num)]
          ])
        ]),
        label: 'تقرير بالمصروفات',
      );

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (a, e) => a + (e['money'] as num).toDouble());
    return AppPage(
      title: title,
      actions: [
        PopupMenuButton<int>(
          tooltip: 'الصندوق',
          icon: const Icon(Icons.filter_alt),
          onSelected: (v) {
            setState(() => boxId = v == 0 ? null : v);
            load();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 0, child: Text('كل الصناديق')),
            for (final b in boxes) PopupMenuItem(value: b['_id'] as int, child: Text('${b['name']}')),
          ],
        ),
        IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: () => printDialog(total)),
      ],
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Text('الإجمالي: '),
          Container(
            margin: const EdgeInsets.all(6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Text(moneyC(total), style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: WField(hint: 'البحث بواسطة البيان', center: true, onChanged: (v) {
            q = v;
            load();
          }),
        ),
        PeriodBar(onChanged: (r) {
          range = r;
          load();
        }),
        const THead(['التاريخ', 'البيان', 'المبلغ']),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('لا توجد عمليات'))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => TRow([
                    Text(fmtDate('${rows[i]['time']}'), style: const TextStyle(fontSize: 11)),
                    Text('${rows[i]['notes']}'),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xFFF08A8A), borderRadius: BorderRadius.circular(8)),
                      child: Text(money(rows[i]['money'] as num)),
                    ),
                  ], index: i, onTap: () => openExpense(context, rows[i], load)),
                ),
        ),
      ]),
    );
  }
}
