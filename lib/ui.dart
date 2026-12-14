import 'package:flutter/material.dart';

/// Design tokens sampled from the original app's screenshots.
class C {
  static const bg = Color(0xFF0C2239);
  static const bg2 = Color(0xFF06101A);
  static const card = Color(0xFF132C42);
  static const blue = Color(0xFF306BAD);
  static const blue2 = Color(0xFF2B8AE8);
  static const hl = Color(0xFFB7D4F0);
  static const red = Color(0xFFE53935);
  static const red2 = Color(0xFFB71C1C);
  static const field = Color(0xFFEDEDED);
  static const thead = Color(0xFF0B3A6B);
  static const maroon = Color(0xFF6B2D3E);
}

ThemeData appTheme() => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: C.bg,
      colorScheme: ColorScheme.fromSeed(seedColor: C.blue, brightness: Brightness.dark, surface: C.bg),
      appBarTheme: const AppBarTheme(
        backgroundColor: C.bg,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: C.card, surfaceTintColor: C.card),
    );

class AppPage extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? fab;
  final Widget? bottom;
  final Widget? leading;
  const AppPage({super.key, required this.title, required this.body, this.actions, this.fab, this.bottom, this.leading});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: actions, leading: leading),
        floatingActionButton: fab,
        body: body,
        bottomNavigationBar: bottom,
      );
}

class GradBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool red;
  final IconData? icon;
  final double? width;
  final double height;
  const GradBtn(this.label, {super.key, this.onTap, this.red = false, this.icon, this.width, this.height = 38});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            gradient: LinearGradient(colors: red ? [C.red, C.red2] : [C.blue, C.blue2]),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (icon != null) ...[Icon(icon, size: 18, color: Colors.white), const SizedBox(width: 6)],
                  Flexible(child: Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                ]),
              ),
            ),
          ),
        ),
      );
}

class WField extends StatelessWidget {
  final TextEditingController? c;
  final String? hint;
  final String? label;
  final bool number;
  final bool center;
  final bool readOnly;
  final int lines;
  final Widget? prefix;
  final Widget? suffix;
  final void Function(String)? onChanged;
  final void Function(String)? onSubmitted;
  final Color fill;
  final FocusNode? focus;
  final bool autofocus;
  const WField({super.key, this.c, this.hint, this.label, this.number = false, this.center = false, this.readOnly = false, this.lines = 1, this.prefix, this.suffix, this.onChanged, this.onSubmitted, this.fill = C.field, this.focus, this.autofocus = false});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null) Padding(padding: const EdgeInsets.only(bottom: 4, top: 8), child: Text(label!, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        TextField(
          controller: c,
          focusNode: focus,
          autofocus: autofocus,
          readOnly: readOnly,
          maxLines: lines,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textAlign: center ? TextAlign.center : TextAlign.start,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          style: const TextStyle(color: Colors.black87, fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.black38, fontSize: 13),
            filled: true,
            fillColor: fill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            prefixIcon: prefix,
            suffixIcon: suffix,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          ),
        ),
      ]);
}

const monthNames = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

/// الكل / يومي / شهري / تخصيص
class PeriodBar extends StatefulWidget {
  final void Function(DateTimeRange? range) onChanged;
  const PeriodBar({super.key, required this.onChanged});
  @override
  State<PeriodBar> createState() => _PeriodBarState();
}

class _PeriodBarState extends State<PeriodBar> {
  int tab = 0;
  DateTime day = DateTime.now();

  void emit([DateTimeRange? custom]) {
    switch (tab) {
      case 0:
        widget.onChanged(null);
        break;
      case 1:
        widget.onChanged(DateTimeRange(start: DateTime(day.year, day.month, day.day), end: DateTime(day.year, day.month, day.day)));
        break;
      case 2:
        widget.onChanged(DateTimeRange(start: DateTime(day.year, day.month, 1), end: DateTime(day.year, day.month + 1, 0)));
        break;
      default:
        if (custom != null) widget.onChanged(custom);
    }
  }

  Future<void> select(int i) async {
    if (i == 3) {
      final r = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
      if (r == null) return;
      setState(() => tab = 3);
      emit(r);
      return;
    }
    setState(() => tab = i);
    emit();
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['الكل', 'يومي', 'شهري', 'تخصيص'];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => select(i),
                child: Container(
                  alignment: Alignment.center,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: tab == i ? C.blue : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                  child: Text(labels[i], style: TextStyle(color: tab == i ? Colors.white : Colors.white70, fontSize: 13)),
                ),
              ),
            ),
        ]),
      ),
      if (tab == 1 || tab == 2)
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              setState(() => day = tab == 1 ? day.subtract(const Duration(days: 1)) : DateTime(day.year, day.month - 1, 1));
              emit();
            },
          ),
          Text(tab == 1 ? '${day.day}-${day.month}-${day.year}' : "${day.month}-${day.year} '${monthNames[day.month - 1]}'", style: const TextStyle(fontSize: 14)),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              setState(() => day = tab == 1 ? day.add(const Duration(days: 1)) : DateTime(day.year, day.month + 1, 1));
              emit();
            },
          ),
          TextButton(
            onPressed: () {
              setState(() => day = DateTime.now());
              emit();
            },
            child: Text(tab == 1 ? 'اليوم' : 'هذا الشهر', style: const TextStyle(fontSize: 12)),
          ),
        ]),
    ]);
  }
}

class THead extends StatelessWidget {
  final List<String> cols;
  final List<int>? flex;
  const THead(this.cols, {super.key, this.flex});
  @override
  Widget build(BuildContext context) => Container(
        color: C.thead,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(children: [
          for (var i = 0; i < cols.length; i++)
            Expanded(flex: flex?[i] ?? 1, child: Text(cols[i], textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
      );
}

class TRow extends StatelessWidget {
  final List<Widget> cells;
  final List<int>? flex;
  final int index;
  final VoidCallback? onTap;
  const TRow(this.cells, {super.key, this.flex, this.index = 0, this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          color: index.isEven ? C.hl : Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.black87, fontSize: 12),
            textAlign: TextAlign.center,
            child: Row(children: [for (var i = 0; i < cells.length; i++) Expanded(flex: flex?[i] ?? 1, child: Center(child: cells[i]))]),
          ),
        ),
      );
}

class SettingToggle extends StatelessWidget {
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool> onChanged;
  const SettingToggle(this.title, this.sub, this.value, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: ListTile(
          dense: true,
          title: Text(title, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600, fontSize: 14)),
          subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: Colors.black54, fontSize: 11)),
          trailing: Switch(value: value, onChanged: onChanged),
        ),
      );
}

class SettingNav extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  const SettingNav(this.title, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: ListTile(
          dense: true,
          onTap: onTap,
          title: Text(title, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_left, color: Colors.black54),
        ),
      );
}

class NumSetting extends StatelessWidget {
  final String title;
  final String? sub;
  final TextEditingController c;
  final ValueChanged<String> onChanged;
  const NumSetting(this.title, this.sub, this.c, this.onChanged, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: ListTile(
          dense: true,
          title: Text(title, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
          subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: Colors.black54, fontSize: 11)),
          trailing: SizedBox(
            width: 70,
            child: TextField(
              controller: c,
              onChanged: onChanged,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.black87),
              decoration: const InputDecoration(isDense: true, filled: true, fillColor: C.field, border: InputBorder.none),
            ),
          ),
        ),
      );
}

/// White rounded dialog with blue "تأكيد" and red "إلغاء" buttons.
Future<bool> appDialog(BuildContext context, String title, {Widget? content, String ok = 'تأكيد', String cancel = 'إلغاء'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 16)),
      content: content == null ? null : DefaultTextStyle(style: const TextStyle(color: Colors.black87, fontSize: 13), child: SingleChildScrollView(child: content)),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: [
        GradBtn(cancel, red: true, onTap: () => Navigator.pop(c, false)),
        GradBtn(ok, onTap: () => Navigator.pop(c, true)),
      ],
    ),
  );
  return r ?? false;
}

/// Dark popup with a title and a list of blue wide buttons (e.g. print / share).
Future<void> menuDialog(BuildContext context, String title, List<(String, VoidCallback)> items) => showDialog(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                width: double.infinity,
                child: GradBtn(i.$1, onTap: () {
                  Navigator.pop(c);
                  i.$2();
                }),
              ),
            ),
        ]),
      ),
    );

void info(BuildContext c, String text) => showDialog(
      context: c,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        content: Text(text, style: const TextStyle(color: Colors.black87, fontSize: 13)),
      ),
    );

Widget chipToggle(String label, bool on, VoidCallback tap) => Expanded(
      child: GestureDetector(
        onTap: tap,
        child: Container(
          alignment: Alignment.center,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: on ? C.maroon : Colors.transparent,
            border: Border.all(color: on ? C.red : Colors.white54),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
        ),
      ),
    );
