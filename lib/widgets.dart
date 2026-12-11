import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'prefs.dart';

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

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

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
