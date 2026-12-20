import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'sound_service.dart';
import 'package:intl/intl.dart';
import 'prefs.dart';
import 'ui.dart';

String money(num? v) {
  final d = Prefs.i('decimals', 2).clamp(0, 6);
  return NumberFormat(d == 0 ? '#,##0' : '#,##0.${'#' * d}', 'en').format(v ?? 0);
}
String moneyC(num? v) => '${money(v)} ${Prefs.currency}';
String fmtDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso);
  return d == null ? iso : DateFormat('yyyy-MM-dd HH:mm', 'en').format(d);
}

double num0(String s) => double.tryParse(s.trim().replaceAll(',', '').replaceAll('٫', '.')) ?? 0;

void _card(BuildContext c, String title, String m, Color color, {IconData? icon, bool hide = false}) {
  final messenger = ScaffoldMessenger.of(c);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(22, 0, 22, 18),
    backgroundColor: color,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    content: Row(children: [
      if (icon != null) ...[Icon(icon, color: Colors.white), const SizedBox(width: 10)],
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: AppTheme.uiFamily)),
          Text(m, style: TextStyle(color: Colors.white, fontSize: 13, fontFamily: AppTheme.uiFamily)),
        ]),
      ),
    ]),
    action: hide ? SnackBarAction(label: 'إخفاء', textColor: Colors.white, backgroundColor: C.blue2, onPressed: messenger.hideCurrentSnackBar) : null,
  ));
}

/// "تنبيه": green when something was done, otherwise a navy card with "إخفاء".
void toast(BuildContext c, String m) {
  final done = m.startsWith('تم');
  _card(c, 'تنبيه', m, done ? const Color(0xF2388E46) : const Color(0xF22C4A66), icon: done ? Icons.check_circle : null, hide: !done);
}

/// "فشل": the red card for something that could not be done.
void fail(BuildContext c, String m) => _card(c, 'فشل', m, const Color(0xF2D23B2A), icon: Icons.cancel);

Future<bool> confirm(BuildContext c, String msg) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (_) => AlertDialog(
      content: Text(msg),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تأكيد')),
      ],
    ),
  );
  return r ?? false;
}

Widget field(TextEditingController c, String label,
    {bool number = false, int lines = 1, void Function(String)? onChanged, bool readOnly = false}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextField(
      controller: c,
      readOnly: readOnly,
      maxLines: lines,
      onChanged: onChanged,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
    ),
  );
}

Future<DateTimeRange?> pickRange(BuildContext c, DateTimeRange init) => showDateRangePicker(
      context: c,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: init,
      locale: const Locale('ar'),
    );

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const StatCard(this.label, this.value, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: color)),
          ]),
        ),
      );
}

/// A refusal that is not an error (no permission, wrong code): a message with the soft block sound.
void blockToast(BuildContext context, String message) {
  SoundService.softBlock();
  toast(context, message);
}
