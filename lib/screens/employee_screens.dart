import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'report_widgets.dart';

String currencyOfEmployee(Map<String, Object?> e) => '${e['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${e['currency']}';

String _clock(DateTime t) => '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
String _day(DateTime t) => '${t.day}-${t.month}-${t.year}';

/// «سند صرف» and «سند قبض» of one employee. True when saved.
Future<bool> employeeVoucher(BuildContext context, Map<String, Object?> emp, {required bool receipt}) async {
  if (!await allowed(context, 'إضافة سندات الموظفين') || !context.mounted) return false;
  final currency = currencyOfEmployee(emp);
  // only boxes of the account's currency, so money is never mixed
  final boxes = [for (final b in await listBoxes()) if (boxCurrency(b) == currency) b];
  if (!context.mounted) return false;
  if (boxes.isEmpty) {
    toast(context, 'لا يوجد صندوق بعملة $currency');
    return false;
  }
  var box = boxes.first['_id'] as int;
  var date = DateTime.now();
  final amount = TextEditingController(), notes = TextEditingController();
  final ok = await appDialog(
    context,
    receipt ? 'قبض مبلغ من الموظف: ${emp['name']}' : 'صرف مبلغ للموظف: ${emp['name']}',
    cancel: 'إلغاء',
    content: StatefulBuilder(
      builder: (c, set) => SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(receipt ? 'إضافة إلى :' : 'صرف من :', style: const TextStyle(color: Colors.blueGrey)),
            boxPill(boxes, box, (v) => set(() => box = v)),
            const SizedBox(height: 8),
            WField(c: amount, hint: 'المبلغ بال$currency', number: true, center: true),
            const SizedBox(height: 6),
            WField(c: notes, hint: 'البيان', center: true),
            const SizedBox(height: 8),
            GradBtn('${_clock(date)}  ${_day(date)}', height: 32, onTap: () async {
              final v = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
              if (v != null) set(() => date = DateTime(v.year, v.month, v.day, date.hour, date.minute));
            }),
          ]),
        ),
      ),
    ),
  );
  final v = num0(amount.text).toDouble();
  if (!ok) return false;
  if (v <= 0) {
    if (context.mounted) toast(context, 'ادخل المبلغ!');
    return false;
  }
  await Svc.employeePay(emp['_id'] as int, receipt ? -v : v, box, notes.text.trim(), date: date);
  if (context.mounted) toast(context, 'تمت العملية بنجاح');
  if (!receipt) await notifyEmployeePay(emp, v);
  return true;
}

/// «كشف حساب».
class EmployeeDetail extends StatefulWidget {
  final Map<String, Object?> emp;
  const EmployeeDetail({super.key, required this.emp});
  @override
  State<EmployeeDetail> createState() => _EmployeeDetailState();
}

typedef _Line = ({DateTime time, String text, double money, Color? color});

class _EmployeeDetailState extends State<EmployeeDetail> {
  late Map<String, Object?> emp = widget.emp;
  List<_Line> lines = [];
  double taken = 0; // this month: paid and deducted, less received
  DateTimeRange? range;
  String q = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final id = emp['_id'];
    final trans = await d.query('employeeTrans', where: 'employeeId = ?', whereArgs: [id]);
    final att = await d.query('attendance', where: 'employeeId = ?', whereArgs: [id]);
    final now = DateTime.now();
    var sum = 0.0;
    final all = <_Line>[];
    for (final r in trans) {
      final t = DateTime.parse('${r['time']}');
      final m = ((r['money'] as num?) ?? 0).toDouble();
      if (t.year == now.year && t.month == now.month) sum += m;
      final note = '${r['notes'] ?? ''}';
      all.add((time: t, money: m, color: null, text: r['isAbsent'] == 1 ? 'غياب${note.isEmpty ? '' : ' : $note'}' : note.isNotEmpty ? note : (m < 0 ? 'سند قبض' : 'سند صرف')));
    }
    for (final r in att) {
      all.add((time: DateTime.parse('${r['inTime']}'), text: 'تسجيل حضور', money: 0, color: Colors.green));
      if (r['outTime'] != null) all.add((time: DateTime.parse('${r['outTime']}'), text: 'تسجيل انصراف', money: 0, color: Colors.orange));
    }
    final created = DateTime.tryParse('${emp['created'] ?? ''}');
    if (created != null) all.add((time: created, text: 'تم إضافة الحساب', money: 0, color: null));
    all.sort((a, b) => b.time.compareTo(a.time));
    if (mounted) {
      setState(() {
        taken = sum;
        lines = all;
      });
    }
  }

  List<_Line> get shown => [
        for (final l in lines)
          if (l.text.contains(q) && (range == null || (!l.time.isBefore(range!.start) && l.time.isBefore(range!.end.add(const Duration(days: 1)))))) l
      ];

  Future<void> voucher(bool receipt) async {
    if (await employeeVoucher(context, emp, receipt: receipt)) load();
  }

  Future<void> absence() async {
    final reason = TextEditingController(), cut = TextEditingController();
    var date = DateTime.now();
    final ok = await appDialog(
      context,
      'تغييب الموظف ${emp['name']}',
      cancel: 'رجوع',
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('في حال غياب الموظف عن العمل في هذا اليوم ادخل سبب الغياب ثم تأكيد', textAlign: TextAlign.center, style: TextStyle(color: Colors.blueGrey, fontSize: 13)),
              const SizedBox(height: 8),
              WField(c: reason, hint: 'سبب الغياب', center: true),
              const SizedBox(height: 6),
              WField(c: cut, hint: 'خصم مبلغ (اختياري)', number: true, center: true),
              const SizedBox(height: 8),
              GradBtn(_day(date), height: 32, onTap: () async {
                final v = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                if (v != null) set(() => date = v);
              }),
            ]),
          ),
        ),
      ),
    );
    if (!ok) return;
    await Svc.employeeAbsent(emp['_id'] as int, notes: reason.text.trim(), deduction: num0(cut.text).toDouble(), date: date);
    load();
  }

  void printStatement() => printReport(
        context,
        () => ReportDoc('كشف حساب ${emp['name']}', sections: [
          ReportSection(['التاريخ', 'البيان', 'له', 'عليه'], [
            for (final l in shown) ['${_day(l.time)} ${_clock(l.time)}', l.text, l.money < 0 ? money(-l.money) : '', l.money > 0 ? money(l.money) : '']
          ])
        ]),
        label: 'كشف الحساب',
      );

  Widget amount(double v, bool show, Color color) => !show
      ? const SizedBox.shrink()
      : Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
          child: Text(money(v.abs())),
        );

  @override
  Widget build(BuildContext context) {
    final isEmp = emp['isEmp'] != 0;
    final due = ((emp['salary'] as num?)?.toDouble() ?? 0) - taken;
    final list = shown;
    return AppPage(
      title: 'كشف حساب ${emp['name']}',
      actions: [
        if (isEmp) IconButton(tooltip: 'الدوام', icon: const Icon(Icons.how_to_reg), onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => ManualAttendance(emp: emp)));
          load();
        }),
        if (isEmp) IconButton(tooltip: 'تغييب', icon: const Icon(Icons.bookmark_remove), onPressed: absence),
        IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: printStatement),
      ],
      bottom: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [GradBtn('سند قبض', height: 40, width: 110, onTap: () => voucher(true))]),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            GradBtn('سند صرف', height: 34, width: 100, onTap: () => voucher(false)),
            const Spacer(),
            const Text('الراتب المستحق: '),
            Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Text('${money(due)} ${currencySymbol(currencyOfEmployee(emp))}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: WField(hint: 'البحث بالبيان', center: true, onChanged: (v) => setState(() => q = v))),
        PeriodBar(onChanged: (r) => setState(() => range = r)),
        const THead(['التاريخ', 'البيان', 'له', 'عليه']),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => TRow([
              Text('${_day(list[i].time)}\n${_clock(list[i].time)}', style: const TextStyle(fontSize: 10)),
              Text(list[i].text, style: TextStyle(fontSize: 12, color: list[i].color)),
              amount(list[i].money, list[i].money < 0, const Color(0xFF8EE08E)),
              amount(list[i].money, list[i].money > 0, const Color(0xFFF4A7A0)),
            ], index: i),
          ),
        ),
      ]),
    );
  }
}

/// «دوام»: an attendance movement entered by hand.
class ManualAttendance extends StatefulWidget {
  final Map<String, Object?> emp;
  const ManualAttendance({super.key, required this.emp});
  @override
  State<ManualAttendance> createState() => _ManualAttendanceState();
}

class _ManualAttendanceState extends State<ManualAttendance> {
  List<Map<String, Object?>> rows = [];
  DateTime? picked; // null: the current time
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await (await Db.get()).query('attendance', where: 'employeeId = ?', whereArgs: [widget.emp['_id']], orderBy: '_id');
    if (mounted) setState(() => rows = r);
  }

  Future<void> pick() async {
    final now = picked ?? DateTime.now();
    final day = await showDatePicker(context: context, initialDate: now, firstDate: DateTime(2000), lastDate: DateTime.now(), locale: const Locale('ar'));
    if (day == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now));
    if (t != null) setState(() => picked = DateTime(day.year, day.month, day.day, t.hour, t.minute));
  }

  Future<void> record() async {
    if (busy) return;
    final time = picked ?? DateTime.now();
    final last = rows.isEmpty ? null : rows.last;
    final lastTime = last == null ? null : DateTime.parse('${last['outTime'] ?? last['inTime']}');
    if (lastTime != null && !time.isAfter(lastTime)) return toast(context, 'يجب أن يكون الوقت بعد آخر حركة محفوظة');
    busy = true;
    final d = await Db.get();
    final out = last != null && last['outTime'] == null && time.difference(DateTime.parse('${last['inTime']}')).inHours < 24;
    final day = time.toIso8601String().substring(0, 10);
    if (out) {
      await d.update('attendance', {'outTime': time.toIso8601String()}, where: '_id = ?', whereArgs: [last!['_id']]);
    } else {
      await d.insert('attendance', {'employeeId': widget.emp['_id'], 'day': day, 'inTime': time.toIso8601String(), 'shift': last != null && last['day'] == day ? (last['shift'] as int) + 1 : 1});
    }
    await load();
    busy = false;
    if (mounted) toast(context, 'تم تسجيل ${out ? 'انصراف' : 'حضور'} ${widget.emp['name']} الساعة ${_clock(time)}');
  }

  Widget card(List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  @override
  Widget build(BuildContext context) {
    final time = picked ?? DateTime.now();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final moves = [
      for (final r in rows.where((r) => r['day'] == today)) ...[
        ('حضور', DateTime.parse('${r['inTime']}')),
        if (r['outTime'] != null) ('انصراف', DateTime.parse('${r['outTime']}')),
      ]
    ];
    return AppPage(
      title: 'دوام ${widget.emp['name']}',
      body: ListView(padding: const EdgeInsets.all(10), children: [
        card(const [
          Text('تسجيل يدوي بسيط وآمن', style: TextStyle(fontWeight: FontWeight.bold)),
          Text('اختر الوقت وسيحدد النظام حضورًا أو انصرافًا تلقائيًا', style: TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
        card([
          const Text('تاريخ ووقت الحركة'),
          const SizedBox(height: 8),
          GradBtn('${_day(time)}  ${_clock(time)}', height: 36, outlined: true, onTap: pick),
          TextButton(onPressed: () => setState(() => picked = null), child: const Text('استخدام الوقت الحالي')),
          GradBtn('تسجيل حركة الدوام', height: 42, onTap: record),
          const SizedBox(height: 6),
          const Text('حفاظًا على ترتيب السجل يجب أن يكون الوقت بعد آخر حركة محفوظة.', style: TextStyle(color: Colors.white54, fontSize: 11)),
        ]),
        card([
          const Text('حركات اليوم', style: TextStyle(fontWeight: FontWeight.bold)),
          if (moves.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد حركات في هذا اليوم', textAlign: TextAlign.center)),
          for (final (label, t) in moves) ListTile(dense: true, leading: Icon(label == 'حضور' ? Icons.login : Icons.logout), title: Text(label), trailing: Text(_clock(t))),
        ]),
      ]),
    );
  }
}

/// «صرف مبلغ لمجموعة من الموظفين»: an amount and a note for each one.
class MultiPay extends StatefulWidget {
  final List<Map<String, Object?>> staff;
  const MultiPay({super.key, required this.staff});
  @override
  State<MultiPay> createState() => _MultiPayState();
}

class _MultiPayState extends State<MultiPay> {
  late final amounts = {for (final e in widget.staff) e['_id']: TextEditingController()};
  late final notes = {for (final e in widget.staff) e['_id']: TextEditingController()};
  String q = '';
  bool busy = false;

  List<Map<String, Object?>> get chosen => [for (final e in widget.staff) if (num0(amounts[e['_id']]!.text) > 0) e];

  Future<void> submit() async {
    if (busy) return;
    final list = chosen;
    if (list.isEmpty) return toast(context, 'ادخل المبلغ!');
    if (!await allowed(context, 'إضافة سندات الموظفين') || !mounted) return;
    final currencies = {for (final e in list) currencyOfEmployee(e)};
    if (currencies.length > 1) return toast(context, 'اختر موظفين بعملة واحدة في كل عملية صرف');
    final boxes = [for (final b in await listBoxes()) if (boxCurrency(b) == currencies.first) b];
    if (!mounted) return;
    if (boxes.isEmpty) return toast(context, 'لا يوجد صندوق بعملة ${currencies.first}');
    var box = boxes.first['_id'] as int;
    final ok = await appDialog(
      context,
      'تأكيد صرف المبالغ ؟',
      ok: 'متابعة',
      cancel: 'رجوع',
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('صرف من :', style: TextStyle(color: Colors.blueGrey)),
          boxPill(boxes, box, (v) => set(() => box = v)),
        ])),
      ),
    );
    if (!ok || busy || !mounted) return;
    busy = true;
    for (final e in list) {
      await Svc.employeePay(e['_id'] as int, num0(amounts[e['_id']]!.text).toDouble(), box, notes[e['_id']]!.text.trim());
    }
    if (!mounted) return;
    toast(context, 'تم صرف المبالغ للموظفين');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'صرف مبلغ لمجموعة من الموظفين',
        actions: [IconButton(tooltip: 'صرف', icon: const Icon(Icons.arrow_circle_up), onPressed: submit)],
        body: Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: WField(hint: 'البحث باسم الموظف', center: true, onChanged: (v) => setState(() => q = v))),
          Text('عدد الموظفين المصروف لهم: ${chosen.length}'),
          const THead(['اسم الموظف', 'المبلغ', 'البيان']),
          Expanded(
            child: ListView(children: [
              for (final (i, e) in widget.staff.where((e) => '${e['name']}'.contains(q)).indexed)
                TRow([
                  Text('${e['name']}'),
                  WField(key: ValueKey('a${e['_id']}'), c: amounts[e['_id']], hint: 'المبلغ ${currencySymbol(currencyOfEmployee(e))}', number: true, center: true, onChanged: (_) => setState(() {})),
                  WField(key: ValueKey('n${e['_id']}'), c: notes[e['_id']], hint: 'البيان', center: true),
                ], index: i),
            ]),
          ),
        ]),
      );
}

/// «اختر الموظفين المراد تغييبهم».
Future<void> absentMany(BuildContext context, List<Map<String, Object?>> staff) async {
  final picked = <Object?>{};
  var q = '';
  final ok = await appDialog(
    context,
    'اختر الموظفين المراد تغييبهم',
    ok: 'تغييب',
    cancel: 'رجوع',
    content: StatefulBuilder(
      builder: (c, set) => SizedBox(
        width: 300,
        height: 360,
        child: Column(children: [
          CheckboxListTile(
            dense: true,
            value: staff.isNotEmpty && picked.length == staff.length,
            title: Text('تحديد جميع الموظفين : ${picked.length}', style: const TextStyle(color: Colors.black87)),
            onChanged: (v) => set(() => v == true ? picked.addAll(staff.map((e) => e['_id'])) : picked.clear()),
          ),
          WField(hint: 'البحث باسم الموظف', center: true, onChanged: (v) => set(() => q = v)),
          Expanded(
            child: ListView(children: [
              for (final e in staff.where((e) => '${e['name']}'.contains(q)))
                CheckboxListTile(
                  dense: true,
                  value: picked.contains(e['_id']),
                  title: Text('${e['name']}', style: const TextStyle(color: Colors.black87)),
                  onChanged: (v) => set(() => v == true ? picked.add(e['_id']) : picked.remove(e['_id'])),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (!ok || picked.isEmpty) return;
  for (final id in picked) {
    await Svc.employeeAbsent(id as int);
  }
  if (context.mounted) toast(context, 'تم تسجيل غياب اليوم لعدد ${picked.length}');
}
