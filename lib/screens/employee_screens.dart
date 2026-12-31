import '../voucher_pdf.dart';
import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../names.dart';
import '../notify.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import '../stat_cards.dart';
import 'report_widgets.dart';

String currencyOfEmployee(Map<String, Object?> e) => '${e['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${e['currency']}';

/// An employee who checked in cannot be marked absent that day.
Future<bool> attendedOn(int empId, DateTime day) async =>
    (await (await Db.get()).query('attendance', where: 'employeeId = ? AND day = ?', whereArgs: [empId, day.toIso8601String().substring(0, 10)], limit: 1)).isNotEmpty;

/// The check-in that is still open, and how long ago it was.
const minStay = Duration(minutes: 1);

String _clock(DateTime t) => '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';
String _day(DateTime t) => '${t.day}-${t.month}-${t.year}';

/// «16-12-2026» over «أمس 9:10 م» / «قبل 3 ساعة» / the clock.
String whenText(DateTime t) {
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  final ago = now.difference(t);
  final rel = days == 0 && !ago.isNegative ? (ago.inMinutes < 1 ? 'الآن' : ago.inHours > 0 ? 'قبل ${ago.inHours} ساعة' : 'قبل ${ago.inMinutes} دقيقة') : days == 1 ? 'أمس ${_clock(t)}' : _clock(t);
  return '${_day(t)}\n$rel';
}

/// «سند صرف» and «سند قبض» of one employee. True when saved.
Future<bool> employeeVoucher(BuildContext context, Map<String, Object?> emp, {required bool receipt}) async {
  if (!await allowed(context, 'إضافة سندات الموظفين') || !context.mounted) return false;
  if (!await guard(context, 'lockEmployeeVoucher') || !context.mounted) return false;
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
  final ok = await navyDialog(
    context,
    receipt ? 'قبض مبلغ من الموظف: ${emp['name']}' : 'سند صرف للموظف: ${emp['name']}',
    cancel: 'إلغاء',
    content: StatefulBuilder(
      builder: (c, set) => SizedBox(
        width: 300,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Text(receipt ? 'إضافة إلى :  ' : 'صرف من :  '), Expanded(child: boxPill(boxes, box, (v) => set(() => box = v)))]),
            const SizedBox(height: 8),
            WField(c: amount, hint: 'المبلغ بال$currency', number: true, center: true, suffix: Padding(padding: const EdgeInsets.all(10), child: symbolBadge(currency))),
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
    ids.clear();
    for (final r in trans) {
      final t = DateTime.parse('${r['time']}');
      ids[t] = r['_id'] as int;
      boxOf[t] = r['boxId'] as int?;
      final m = ((r['money'] as num?) ?? 0).toDouble();
      if (t.year == now.year && t.month == now.month) sum += m;
      final note = '${r['notes'] ?? ''}';
      all.add((time: t, money: m, color: null, text: r['isAbsent'] == 1 ? 'غياب${note.isEmpty ? '' : ' : $note'}' : note.isNotEmpty ? note : (m < 0 ? 'سند قبض' : 'سند صرف')));
    }
    for (final r in att) {
      all.add((time: DateTime.parse('${r['inTime']}'), text: 'تسجيل حضور', money: 0, color: Colors.green));
      if (r['outTime'] != null) all.add((time: DateTime.parse('${r['outTime']}'), text: 'تسجيل انصراف', money: 0, color: Colors.orange));
    }
    // accounts saved before the creation date was kept: the oldest movement stands for it
    var created = DateTime.tryParse('${emp['created'] ?? ''}');
    for (final l in all) {
      if (emp['created'] == null && (created == null || l.time.isBefore(created))) created = l.time;
    }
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
    final ok = await navyDialog(
      context,
      'تغييب الموظف ${emp['name']}',
      cancel: 'رجوع',
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('في حال غياب الموظف عن العمل في هذا اليوم ادخل سبب الغياب ثم تأكيد', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 13)),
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
    if (!ok || !mounted) return;
    if (await attendedOn(emp['_id'] as int, date)) {
      if (mounted) blockToast(context, 'لا يمكن تغييب ${emp['name']} لأنه سجّل حضوره في هذا اليوم');
      return;
    }
    await Svc.employeeAbsent(emp['_id'] as int, notes: reason.text.trim(), deduction: num0(cut.text).toDouble(), date: date);
    load();
  }

  Future<void> printStatement() async {
    var report = false;
    await printReport(
      context,
      () => ReportDoc('كشف حساب ${emp['name']}', sections: [
        ReportSection(['التاريخ', 'البيان', term('employee_for'), term('employee_on')], [
          for (final l in shown) ['${_day(l.time)} ${_clock(l.time)}', l.text, l.money < 0 ? money(-l.money) : '', l.money > 0 ? money(l.money) : '']
        ])
      ]),
      label: 'كشف الحساب',
      footer: Builder(
        builder: (c) => Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          const Text('تقرير بحركة الموظف', style: TextStyle(color: Colors.white54, fontSize: 12)),
          GradBtn('تقرير بحركة الموظف', height: 40, width: double.infinity, onTap: () {
            report = true;
            Navigator.pop(c);
          }),
        ]),
      ),
    );
    if (report && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeReport(emp: emp)));
  }

  /// Movement numbers by time, to name the voucher and its file.
  final ids = <DateTime, int>{};
  final boxOf = <DateTime, int?>{};

  void printVoucher(_Line l) => printReport(
        context,
        () => ReportDoc('${l.money == 0 ? l.text : l.money < 0 ? 'سند قبض' : 'سند صرف'} ${ids[l.time] ?? 0} ${emp['name']}', pdf: (roll) => voucherPdf(
              title: l.money > 0 ? 'سند صرف' : 'سند قبض',
              number: ids[l.time] ?? 0,
              date: l.time,
              account: '${emp['name']}',
              box: '${boxOf[l.time] ?? '-'}',
              amount: l.money.abs().toDouble(),
              currency: '${emp['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${emp['currency']}',
              statement: l.text,
              balance: lines.where((x) => !x.time.isAfter(l.time)).fold<double>(0, (t, x) => t + x.money),
              roll: roll,
            ), sections: [
          ReportSection(['البيان', 'القيمة'], [
            ['التاريخ', '${_day(l.time)} ${_clock(l.time)}'],
            ['الحساب', '${emp['name']}'],
            ['المبلغ', '${money(l.money.abs())} ${currencyOfEmployee(emp)}'],
            ['البيان', l.text],
          ])
        ]),
        label: 'مستند A4',
        header: Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('طباعة السند ${money(l.money.abs())}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16))),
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
        if (isEmp) IconButton(tooltip: 'تغييب', icon: const Icon(Icons.bookmark), onPressed: absence),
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
              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(currencySymbol(currencyOfEmployee(emp)), style: const TextStyle(color: C.blue2, fontWeight: FontWeight.bold)), const SizedBox(width: 6), Text(money(due), style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold))]),
            ),
          ]),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: WField(hint: 'البحث بالبيان/الرقم', center: true, onChanged: (v) => setState(() => q = v))),
        PeriodBar(onChanged: (r) => setState(() => range = r)),
        THead(['التاريخ', 'البيان', term('employee_for'), term('employee_on')]),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => MediaQuery(data: MediaQuery.of(context).copyWith(boldText: false, textScaler: TextScaler.noScaling), child: TRow([
              Text(whenText(list[i].time), style: const TextStyle(fontSize: 10)),
              Text(list[i].text, style: TextStyle(fontSize: 12, color: list[i].color)),
              amount(list[i].money, list[i].money < 0, const Color(0xFF8EE08E)),
              amount(list[i].money, list[i].money > 0, const Color(0xFFF4A7A0)),
            ], index: i, divider: true, onTap: () => printVoucher(list[i]))),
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
    final out = last != null && last['outTime'] == null && time.difference(DateTime.parse('${last['inTime']}')).inHours < 24;
    if (out && time.difference(DateTime.parse('${last!['inTime']}')) < minStay) {
      return toast(context, 'تم تسجيل حضور ${widget.emp['name']} مسبقًا الساعة ${_clock(DateTime.parse('${last['inTime']}'))}');
    }
    busy = true;
    final d = await Db.get();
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
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  static const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  static const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  String full(DateTime t) => '${_days[t.weekday - 1]}، ${t.day} ${_months[t.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final time = picked ?? DateTime.now();
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final mine = rows.where((r) => r['day'] == today).toList();
    final last = rows.isEmpty ? null : rows.last;
    final here = last != null && last['outTime'] == null && DateTime.now().difference(DateTime.parse('${last['inTime']}')).inHours < 24;
    final name = '${widget.emp['name']}';
    final moves = [
      for (final r in mine) ...[
        ('حضور', DateTime.parse('${r['inTime']}')),
        if (r['outTime'] != null) ('انصراف', DateTime.parse('${r['outTime']}')),
      ]
    ];
    const dark = TextStyle(color: Colors.black87);
    return AppPage(
      title: 'دوام $name',
      body: ListView(padding: const EdgeInsets.all(10), children: [
        Container(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const CircleAvatar(backgroundColor: Colors.white12, child: Icon(Icons.edit_calendar, color: Colors.white)),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('تسجيل يدوي بسيط وآمن', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text('اختر الوقت، وسيحدد النظام حضورًا أو انصرافًا تلقائيًا', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Text(_clock(DateTime.now()), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20)),
          ]),
        ),
        card([
          const Text('تاريخ ووقت الحركة', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: pick,
            icon: const Icon(Icons.event, size: 18, color: Colors.black87),
            label: Text('${full(time)}، ${_clock(time)}', style: dark),
            style: OutlinedButton.styleFrom(shape: const StadiumBorder(), side: const BorderSide(color: Colors.black87)),
          ),
          TextButton.icon(onPressed: () => setState(() => picked = null), icon: const Icon(Icons.refresh, size: 16, color: Colors.black54), label: const Text('استخدام الوقت الحالي', style: TextStyle(color: Colors.black54))),
          FilledButton.icon(
            onPressed: record,
            icon: const Icon(Icons.how_to_reg, size: 18),
            label: const Text('تسجيل حركة الدوام'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0B2A4A), minimumSize: const Size.fromHeight(44), shape: const StadiumBorder()),
          ),
          const SizedBox(height: 6),
          const Text('حفاظًا على ترتيب السجل، يجب أن يكون الوقت بعد آخر حركة محفوظة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black45, fontSize: 11)),
        ]),
        card([
          Row(children: [
            CircleAvatar(backgroundColor: const Color(0xFFE6F4E8), child: Text(name.isEmpty ? '' : name.characters.first, style: const TextStyle(color: Color(0xFF2E9D46)))),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 16)),
                Text(here ? 'حاضر منذ ${_clock(DateTime.parse('${last!['inTime']}'))} · الفترة ${last['shift']}' : 'لم يسجل اليوم', style: TextStyle(color: here ? const Color(0xFF2E9D46) : Colors.black45, fontSize: 12)),
              ]),
            ),
          ]),
        ]),
        card([
          Text('حركات ${full(DateTime.now())}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          if (moves.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('لا توجد حركات في هذا اليوم', textAlign: TextAlign.center, style: TextStyle(color: Colors.black45))),
          for (final (label, t) in moves) ListTile(dense: true, leading: Icon(label == 'حضور' ? Icons.login : Icons.logout, color: label == 'حضور' ? const Color(0xFF2E9D46) : Colors.orange), title: Text(label, style: dark), trailing: Text(_clock(t), style: const TextStyle(color: Colors.black45))),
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
    if (!await guard(context, 'lockEmployeeVoucher') || !mounted) return;
    final currencies = {for (final e in list) currencyOfEmployee(e)};
    if (currencies.length > 1) return toast(context, 'اختر موظفين بعملة واحدة في كل عملية صرف');
    final boxes = [for (final b in await listBoxes()) if (boxCurrency(b) == currencies.first) b];
    if (!mounted) return;
    if (boxes.isEmpty) return toast(context, 'لا يوجد صندوق بعملة ${currencies.first}');
    var box = boxes.first['_id'] as int;
    final ok = await navyDialog(
      context,
      'تأكيد صرف المبالغ ؟',
      ok: 'متابعة',
      cancel: 'رجوع',
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [const Text('صرف من :  '), Expanded(child: boxPill(boxes, box, (v) => set(() => box = v)))]),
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
  final ok = await navyDialog(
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
            title: Text('تحديد جميع الموظفين : ${picked.length}'),
            onChanged: (v) => set(() => v == true ? picked.addAll(staff.map((e) => e['_id'])) : picked.clear()),
          ),
          WField(hint: 'البحث باسم الموظف', center: true, onChanged: (v) => set(() => q = v)),
          Expanded(
            child: ListView(children: [
              for (final e in staff.where((e) => '${e['name']}'.contains(q)))
                CheckboxListTile(
                  dense: true,
                  value: picked.contains(e['_id']),
                  title: Text('${e['name']}'),
                  onChanged: (v) => set(() => v == true ? picked.add(e['_id']) : picked.remove(e['_id'])),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
  if (!ok || picked.isEmpty) return;
  var done = 0, skipped = <String>[];
  for (final id in picked) {
    if (await attendedOn(id as int, DateTime.now())) {
      skipped.add('${staff.firstWhere((e) => e['_id'] == id)['name']}');
    } else {
      await Svc.employeeAbsent(id);
      done++;
    }
  }
  if (context.mounted) toast(context, skipped.isEmpty ? 'تم تسجيل غياب اليوم لعدد $done' : 'تم تغييب $done، وتعذّر تغييب ${skipped.join('، ')} لأنهم سجّلوا حضورهم اليوم');
}

/// «تقرير الموظف»: what the employee sold and bought, found by the cashier name on the invoices.
class EmployeeReport extends StatefulWidget {
  final Map<String, Object?> emp;
  const EmployeeReport({super.key, required this.emp});
  @override
  State<EmployeeReport> createState() => _EmployeeReportState();
}

class _EmployeeReportState extends State<EmployeeReport> {
  int tab = 0, sub = 0; // tab: statistics, sales, purchases
  DateTimeRange? range;
  final pct = TextEditingController();
  List<Map<String, Object?>> sales = [], buys = [];
  List<Map<String, Object?>> saleItems = [], buyItems = [];
  List<Map<String, Object?>> boxes = [];
  int? boxId; // the report is of one money box at a time

  @override
  void initState() {
    super.initState();
    listBoxes().then((b) {
      if (!mounted) return;
      boxes = b;
      boxId = b.isEmpty ? null : b.first['_id'] as int;
      load();
    });
  }

  Future<(List<Map<String, Object?>>, List<Map<String, Object?>>)> fetch(Kind k) async {
    final d = await Db.get();
    final where = ['cashier = ?', '(isArchived IS NULL OR isArchived = 0)'];
    final args = <Object?>['${widget.emp['name']}'];
    if (boxId != null) {
      where.add('(boxId = ? OR boxId IS NULL)'); // credit invoices may carry no box
      args.add(boxId);
    }
    if (range != null) {
      where.add('time >= ? AND time < ?');
      args.addAll([range!.start.toIso8601String(), range!.end.add(const Duration(days: 1)).toIso8601String()]);
    }
    final inv = await d.query(k.invTable, where: where.join(' AND '), whereArgs: args, orderBy: 'time DESC');
    if (inv.isEmpty) return (inv, <Map<String, Object?>>[]);
    final ids = inv.map((r) => r['_id']).join(',');
    final items = await d.rawQuery('SELECT brandname n, SUM(quantity) q, SUM(total) t FROM ${k.transTable} WHERE invoice_id IN ($ids) AND returnedinvoice = 0 GROUP BY brandname ORDER BY t DESC');
    return (inv, items);
  }

  Future<void> load() async {
    final s = await fetch(Kind.sale), b = await fetch(Kind.buy);
    if (!mounted) return;
    setState(() {
      sales = s.$1;
      saleItems = s.$2;
      buys = b.$1;
      buyItems = b.$2;
    });
  }

  double sum(List<Map<String, Object?>> rows, String col, {bool? paid, bool returns = false}) => rows.fold<double>(0, (t, r) {
        if ((r['returnedinvoice'] == 1) != returns) return t;
        if (paid != null && (r['type'] == 1) != paid) return t;
        return t + ((r[col] as num?) ?? 0);
      });

  double net(List<Map<String, Object?>> rows, String col, {bool? paid}) => sum(rows, col, paid: paid) - sum(rows, col, paid: paid, returns: true);
  int count(List<Map<String, Object?>> rows, bool paid) => rows.where((r) => r['returnedinvoice'] != 1 && (r['type'] == 1) == paid).length;

  Widget stat(String label, String value, IconData icon, Color color) => StatCard(label: label, value: value, inset: 16);

  String v(double x) => x == 0 ? 'لا يوجد' : '${money(x)} ${currencySymbol(Prefs.currency)}';

  List<Widget> statistics() {
    final p = num0(pct.text).toDouble();
    final salesTotal = net(sales, 'total');
    return [
      Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 0), child: WField(c: pct, hint: 'أدخل نسبة الموظف %', number: true, center: true, onChanged: (_) => setState(() {}))),
      stat('المبيعات نقدًا', v(net(sales, 'total', paid: true)), Icons.payments, Colors.lightBlueAccent),
      stat('المبيعات بالأجل', v(net(sales, 'total', paid: false)), Icons.schedule, Colors.blueGrey),
      stat('إجمالي الأرباح', v(net(sales, 'profit')), Icons.trending_up, Colors.amber),
      stat('الخصومات الممنوحة', v(sum(sales, 'discount')), Icons.sell, Colors.amber),
      stat('عدد فواتير المبيعات النقدية', count(sales, true) == 0 ? 'لا يوجد' : '${count(sales, true)}', Icons.receipt_long, Colors.lightBlueAccent),
      stat('عدد فواتير المبيعات الآجلة', count(sales, false) == 0 ? 'لا يوجد' : '${count(sales, false)}', Icons.receipt, Colors.lightBlueAccent),
      stat('إجمالي المشتريات', v(net(buys, 'total')), Icons.shopping_cart, Colors.amber),
      stat('عدد فواتير المشتريات النقدية', count(buys, true) == 0 ? 'لا يوجد' : '${count(buys, true)}', Icons.receipt_long, Colors.lightBlueAccent),
      stat('عدد فواتير المشتريات الآجلة', count(buys, false) == 0 ? 'لا يوجد' : '${count(buys, false)}', Icons.receipt, Colors.lightBlueAccent),
      if (p > 0) stat('نسبة الموظف من المبيعات', v(salesTotal * p / 100), Icons.percent, Colors.greenAccent),
    ];
  }

  Widget invoices(List<Map<String, Object?>> rows, List<Map<String, Object?>> items, bool sale) {
    final p = num0(pct.text).toDouble();
    final names = sale ? ['الفواتير', 'الأصناف المباعة'] : ['الفواتير', 'الأصناف المشتراة'];
    return Column(children: [
      Row(children: [for (final (i, n) in names.indexed) Expanded(child: Padding(padding: const EdgeInsets.all(4), child: GradBtn(n, height: 34, outlined: true, on: sub == i, onTap: () => setState(() => sub = i))))]),
      if (sub == 0) THead(['التاريخ', 'النوع', 'الإجمالي', if (sale && p > 0) 'النسبة']) else const THead(['الصنف', 'الكمية', 'الإجمالي']),
      Expanded(
        child: (sub == 0 ? rows.isEmpty : items.isEmpty)
            ? Center(child: Text(sub == 0 ? 'لا توجد فواتير' : 'لا توجد أصناف'))
            : ListView.builder(
                itemCount: sub == 0 ? rows.length : items.length,
                itemBuilder: (_, i) {
                  if (sub == 1) return TRow([Text('${items[i]['n']}'), Text(money(items[i]['q'] as num)), Text(money(items[i]['t'] as num))], index: i);
                  final r = rows[i];
                  final total = ((r['total'] as num?) ?? 0).toDouble();
                  final ret = r['returnedinvoice'] == 1;
                  return TRow([
                    Text(fmtDate('${r['time']}'), style: const TextStyle(fontSize: 11)),
                    Text(ret ? 'مردود' : r['type'] == 1 ? 'نقدًا' : 'آجل'),
                    Text(money(total)),
                    if (sale && p > 0) Text(money((ret ? -total : total) * p / 100)),
                  ], index: i);
                },
              ),
      ),
    ]);
  }

  void printIt() => printReport(
        context,
        () => ReportDoc('تقرير الموظف ${widget.emp['name']}', sections: [
          ReportSection(['البند', 'القيمة'], [
            ['المبيعات نقدًا', money(net(sales, 'total', paid: true))],
            ['المبيعات بالأجل', money(net(sales, 'total', paid: false))],
            ['إجمالي الأرباح', money(net(sales, 'profit'))],
            ['الخصومات الممنوحة', money(sum(sales, 'discount'))],
            ['إجمالي المشتريات', money(net(buys, 'total'))],
          ])
        ]),
        label: 'طباعة التقرير',
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تقرير الموظف ${widget.emp['name']}${boxes.where((b) => b['_id'] == boxId).isEmpty ? '' : ' - ${boxes.firstWhere((b) => b['_id'] == boxId)['name']}'}',
        actions: [
          if (boxes.length > 1)
            PopupMenuButton<int>(
              tooltip: 'تغيير الصندوق',
              icon: const Icon(Icons.currency_exchange),
              color: C.blue2,
              onSelected: (id) {
                boxId = id;
                load();
              },
              itemBuilder: (_) => [for (final b in boxes) CheckedPopupMenuItem(value: b['_id'] as int, checked: b['_id'] == boxId, child: Text('${b['name']}'))],
            ),
          IconButton(tooltip: 'شرح', icon: const Icon(Icons.help_outline), onPressed: () => info(context, 'تقرير الموظف\nيعرض إحصائيات مبيعات ومشتريات الموظف مع إمكانية احتساب نسبته من إجمالي المبيعات والنسبة من كل عملية بعد كتابتها في حقل النسبة.')),
          IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: printIt),
        ],
        body: Column(children: [
          Row(children: [
            for (final (i, n) in const ['الإحصائيات', 'فواتير المبيعات', 'فواتير المشتريات'].indexed)
              Expanded(child: Padding(padding: const EdgeInsets.all(4), child: GradBtn(n, height: 36, outlined: true, on: tab == i, onTap: () => setState(() {
                    tab = i;
                    sub = 0;
                  })))),
          ]),
          PeriodBar(onChanged: (r) {
            range = r;
            load();
          }),
          Expanded(child: tab == 0 ? ListView(children: statistics()) : tab == 1 ? invoices(sales, saleItems, true) : invoices(buys, buyItems, false)),
        ]),
      );
}
