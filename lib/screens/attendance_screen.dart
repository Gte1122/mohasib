import 'package:flutter/material.dart';
import '../db.dart';
import '../ui.dart';
import '../widgets.dart';

const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

String _clock(DateTime t) => '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'ص' : 'م'}';

/// «الحضور والانصراف»: pick your name, enter your code.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<Map<String, Object?>> staff = [];
  Map<int, Map<String, Object?>> last = {}; // latest record of each employee
  String q = '';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final e = await d.query('employee', where: 'isEmp != 0', orderBy: 'name');
    final a = await d.query('attendance', orderBy: '_id');
    if (!mounted) return;
    setState(() {
      staff = e;
      last = {for (final r in a) r['employeeId'] as int: r};
    });
  }

  /// Checked in and not yet out; a day-old open record counts as forgotten.
  bool present(Map<String, Object?>? r) => r != null && r['outTime'] == null && DateTime.now().difference(DateTime.parse('${r['inTime']}')).inHours < 24;

  Future<bool> ask(String title, List<Widget> body, String ok, {Color? color}) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: color, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: body)),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            GradBtn('رجوع', red: true, width: 100, onTap: () => Navigator.pop(c, false)),
            color == null
                ? GradBtn(ok, width: 120, onTap: () => Navigator.pop(c, true))
                : FilledButton(style: FilledButton.styleFrom(backgroundColor: color), onPressed: () => Navigator.pop(c, true), child: Text(ok, style: const TextStyle(color: Colors.white))),
          ],
        ),
      ) ==
      true;

  Future<void> record(Map<String, Object?> emp) async {
    if (busy) return;
    busy = true;
    try {
      final name = '${emp['name']}';
      final saved = '${emp['empCode'] ?? ''}';
      if (saved.isEmpty) return toast(context, 'لم يُضبط رمز لهذا الموظف، أضفه من شاشة الموظفين');
      final code = TextEditingController();
      final go = await ask('مرحبًا $name', [
        const Icon(Icons.lock_person, size: 44, color: Colors.white),
        const SizedBox(height: 8),
        const Text('أدخل رمز الموظف لتسجيل حركة الدوام', textAlign: TextAlign.center),
        const SizedBox(height: 10),
        WField(c: code, hint: 'رمز الموظف', number: true, center: true, autofocus: true),
      ], 'متابعة');
      if (!go || !mounted) return;
      if (code.text.trim() != saved) return blockToast(context, 'رمز الموظف غير صحيح');
      final r = last[emp['_id'] as int];
      final out = present(r);
      final now = DateTime.now();
      // a minute must pass after checking in before checking out
      if (out && now.difference(DateTime.parse('${r!['inTime']}')) < const Duration(minutes: 1)) {
        return toast(context, 'تم تسجيل حضور $name مسبقًا الساعة ${_clock(DateTime.parse('${r['inTime']}'))}');
      }
      final minutes = out ? now.difference(DateTime.parse('${r!['inTime']}')).inMinutes : 0;
      final sure = await ask(out ? 'تسجيل الانصراف' : 'تسجيل الحضور', [
        if (out) ...[
          Text('تم تسجيل حضور $name الساعة ${_clock(DateTime.parse('${r!['inTime']}'))}.', textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Text('مدة الدوام حتى الآن: ${minutes < 60 ? '$minutes دقائق' : '${minutes ~/ 60} ساعة و ${minutes % 60} دقيقة'}.'),
          const SizedBox(height: 14),
        ],
        Text('هل تريد تسجيل ${out ? 'الانصراف' : 'الحضور'} الآن؟'),
      ], out ? 'تسجيل الانصراف' : 'تسجيل الحضور', color: out ? const Color(0xFFE07A2E) : const Color(0xFF2E9D46));
      if (!sure) return;
      final d = await Db.get();
      final day = now.toIso8601String().substring(0, 10);
      if (out) {
        await d.update('attendance', {'outTime': now.toIso8601String()}, where: '_id = ?', whereArgs: [r!['_id']]);
      } else {
        await d.insert('attendance', {'employeeId': emp['_id'], 'day': day, 'inTime': now.toIso8601String(), 'shift': r != null && r['day'] == day ? (r['shift'] as int) + 1 : 1});
      }
      await load();
      if (mounted) toast(context, 'تم تسجيل ${out ? 'انصراف' : 'حضور'} $name الساعة ${_clock(now)}');
    } finally {
      busy = false;
    }
  }

  Widget card(Map<String, Object?> emp) {
    final r = last[emp['_id'] as int];
    final name = '${emp['name']}';
    final today = r != null && r['day'] == DateTime.now().toIso8601String().substring(0, 10);
    final (status, color) = present(r)
        ? ('حاضر منذ ${_clock(DateTime.parse('${r!['inTime']}'))} · الفترة ${r['shift']}', const Color(0xFF2E9D46))
        : today && r!['outTime'] != null
            ? ('انصرف ${_clock(DateTime.parse('${r!['outTime']}'))} · الفترة ${r!['shift']}', const Color(0xFFE07A2E))
            : ('لم يسجل حضوره اليوم', Colors.black45);
    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        onTap: () => record(emp),
        leading: CircleAvatar(backgroundColor: color.withAlpha(30), child: Text(name.isEmpty ? '' : name.characters.first, style: TextStyle(color: color, fontWeight: FontWeight.bold))),
        title: Text(name, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        subtitle: Text(status, style: TextStyle(color: color, fontSize: 12)),
        trailing: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: present(r) ? const Color(0xFFE07A2E) : const Color(0xFF2E9D46)),
          onPressed: () => record(emp),
          child: Text(present(r) ? 'انصراف' : 'حضور', style: const TextStyle(color: Colors.white)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return AppPage(
      title: 'الحضور والانصراف',
      body: ListView(padding: const EdgeInsets.all(10), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            const CircleAvatar(backgroundColor: Colors.white12, child: Icon(Icons.access_time_filled, color: Colors.white)),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('سجّل دوامك بخطوتين', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text('اختر اسمك ثم أدخل رمز الموظف', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            Column(children: [
              Text(_clock(now), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              Text('${_days[now.weekday - 1]}، ${now.day} ${_months[now.month - 1]}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ]),
        ),
        const SizedBox(height: 8),
        WField(hint: 'ابحث عن اسمك', center: true, prefix: const Icon(Icons.search, color: Colors.black38, size: 18), onChanged: (v) => setState(() => q = v.trim())),
        for (final e in staff.where((e) => '${e['name']}'.contains(q))) card(e),
        if (staff.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Text('لا يوجد موظفون', textAlign: TextAlign.center)),
      ]),
    );
  }
}
