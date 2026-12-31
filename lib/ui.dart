import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'names.dart';
import 'prefs.dart';
import 'app_theme.dart';

/// Design tokens sampled from frames of the original app.
class C {
  static const bg = Color(0xFF0C2038);
  // docs/ui_reference_spec.md: family V (vivid tiles and buttons)
  static const tileA = Color(0xFF047CA8);
  static const tileB = Color(0xFF004C78);
  static const tileBorder = Color(0xFF4A8DB8);
  static const btnA = Color(0xFF00769C);
  static const btnB = Color(0xFF004D7A);
  static const selected = Color(0xFFD3FBFF);
  static const outline = Color(0xFF0680AD);
  // family M (muted rows, panels and cards)
  static const panelTop = Color(0xFF224164);
  static const panelBottom = Color(0xFF273C5F);
  static const panelBorder = Color(0xFF4F6A88);
  static const rowRight = Color(0xFF1E4560);
  static const rowLeft = Color(0xFF0F2B42);
  static const rowBorder = Color(0xFF2B4760);
  static const fab = Color(0xFF009CD2);
  static const bg2 = Color(0xFF06101A);
  static const card = Color(0xFF0E2E48);
  static const blue = Color(0xFF04507E);
  static const blue2 = Color(0xFF0573A4);
  static const hl = Color(0xFFBDD8F0);
  static const red = Color(0xFFE53935);
  static const red2 = Color(0xFFB71C1C);
  static const field = Color(0xFFEEF1F2);
  static const thead = Color(0xFF004E7C);
  static const maroon = Color(0xFF6B2D3E);
  static const teal = Color(0xFF1AA7D0);
  static const green = Color(0xFF43A047);
}

ThemeData appTheme() => ThemeData(
      // the few fields not built with WField get the same short, rounded shape
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(22)),
      ),
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppTheme.uiFamily,
      scaffoldBackgroundColor: C.bg,
      floatingActionButtonTheme: FloatingActionButtonThemeData(backgroundColor: C.fab, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF0393D4) : const Color(0xFF46586B)),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      colorScheme: ColorScheme.fromSeed(seedColor: C.blue, brightness: Brightness.dark, surface: C.bg),
      appBarTheme: AppBarTheme(
        backgroundColor: C.bg,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: TextStyle(fontFamily: AppTheme.uiFamily, fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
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
        appBar: AppBar(title: Text(rn(title)), actions: actions, leading: leading),
        floatingActionButton: fab,
        body: body,
        bottomNavigationBar: bottom,
      );
}

class GradBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool red, green;
  /// Border only; [on] marks an enabled option with a white border.
  final bool outlined, on;
  final IconData? icon;
  final double? width;
  final double height;
  const GradBtn(this.label, {super.key, this.onTap, this.red = false, this.green = false, this.outlined = false, this.on = false, this.icon, this.width, this.height = 40});
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height < 32 ? 10 : 12);
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: outlined && !on ? null : const [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 3))],
          border: outlined ? Border.all(color: on ? C.selected : C.outline, width: on ? 1.7 : 1.2) : null,
          gradient: outlined && !on
              ? null
              : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: red ? [const Color(0xFFD84334), const Color(0xFFD84334)] : (green ? [C.green, C.green] : [C.btnA, C.btnB])),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (icon != null) ...[Icon(icon, size: 18, color: Colors.white), const SizedBox(width: 6)],
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(rn(label), maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Family V: diagonal gradient from the top-left, a light rim, a dark blue shadow underneath.
BoxDecoration vSurface({double radius = 14, bool shadow = true}) => BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.tileA, C.tileB], stops: [0, .62]),
      border: Border.all(color: C.tileBorder, width: 1.7),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: shadow ? const [BoxShadow(color: Color(0x66001A2E), blurRadius: 8, offset: Offset(0, 4))] : null,
    );

/// Family M: a muted horizontal gradient (lighter at the start side) with a thin rim and a soft shadow.
BoxDecoration mSurface({double radius = 29, double borderWidth = 1.5}) => BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.centerRight, end: Alignment.centerLeft, colors: [C.rowRight, C.rowLeft]),
      border: Border.all(color: C.rowBorder, width: borderWidth),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [BoxShadow(color: Color(0xAA071B2B), blurRadius: 6, offset: Offset(0, 3))],
    );

/// The soft light line just under the top rim of a family V surface.
class TopSheen extends StatelessWidget {
  final double radius;
  const TopSheen({super.key, this.radius = 14});
  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        left: radius * .6,
        right: radius * .6,
        height: 9,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x44FFFFFF), Color(0x00FFFFFF)]),
              borderRadius: BorderRadius.vertical(top: Radius.circular(radius)),
            ),
          ),
        ),
      );
}

/// The blue pill drop-down with white text.
class PillDrop extends StatelessWidget {
  final String? value;
  final List<String> items;
  final void Function(String) onChanged;
  final String hint;
  const PillDrop({super.key, required this.value, required this.items, required this.onChanged, this.hint = 'فارغ'});
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        color: C.blue2,
        position: PopupMenuPosition.under,
        onSelected: onChanged,
        itemBuilder: (_) => [for (final i in items) PopupMenuItem(value: i, child: Center(child: Text(i, style: const TextStyle(color: Colors.white))))],
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white38)),
          child: Row(children: [
            Expanded(child: Text(value == null || value!.isEmpty ? hint : value!, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700))),
            const Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white),
          ]),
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
  /// A required field left empty: red border and red hint.
  final bool error;
  /// Green outline: the value was checked and is free to use.
  final bool ok;
  final VoidCallback? onTap;
  /// Short field with bold text.
  final bool dense;
  const WField({super.key, this.dense = true, this.onTap, this.c, this.hint, this.label, this.number = false, this.center = false, this.readOnly = false, this.lines = 1, this.prefix, this.suffix, this.onChanged, this.onSubmitted, this.fill = C.field, this.focus, this.autofocus = false, this.error = false, this.ok = false});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null) Padding(padding: const EdgeInsets.only(bottom: 4, top: 8), child: Text(label!, style: const TextStyle(fontSize: 12, color: Colors.white70))),
        Shake(
          on: error,
          child: TextField(
              onTap: onTap,
          controller: c,
          focusNode: focus,
          autofocus: autofocus,
          readOnly: readOnly,
          maxLines: lines,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textAlign: center ? TextAlign.center : TextAlign.start,
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          style: TextStyle(color: Colors.black87, fontSize: 14, fontWeight: dense ? FontWeight.bold : FontWeight.normal),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: error ? C.red : Colors.black38, fontSize: 13),
            enabledBorder: error || ok ? OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: error ? C.red : C.green, width: 2)) : null,
            focusedBorder: error || ok ? OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: error ? C.red : C.green, width: 2)) : null,
            filled: true,
            fillColor: fill,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 7 : 11),
            suffixIconConstraints: dense ? const BoxConstraints(minHeight: 30, minWidth: 36) : null,
            prefixIcon: prefix,
            suffixIcon: suffix,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
          ),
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
  DateTime from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime to = DateTime(DateTime.now().year, DateTime.now().month + 1, 0);

  String dmy(DateTime d) => '${d.day}-${d.month}-${d.year}';

  Future<DateTime?> askDate(DateTime initial) => showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));

  Future<void> pickDay() async {
    final d = await askDate(day);
    if (d == null || !mounted) return;
    setState(() => day = d);
    emit();
  }

  Future<void> pickMonth() async {
    var year = day.year;
    final d = await showDialog<DateTime>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Dialog(
          backgroundColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(icon: const Icon(Icons.chevron_right, color: Colors.white), onPressed: () => set(() => year--)),
                Text('$year', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                IconButton(icon: const Icon(Icons.chevron_left, color: Colors.white), onPressed: () => set(() => year++)),
              ]),
              for (var r = 0; r < 4; r++)
                Row(children: [
                  for (var m = r * 3; m < r * 3 + 3; m++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: GradBtn(monthNames[m], outlined: !(year == day.year && m + 1 == day.month), on: year == day.year && m + 1 == day.month, onTap: () => Navigator.pop(c, DateTime(year, m + 1, 1))),
                      ),
                    ),
                ]),
            ]),
          ),
        ),
      ),
    );
    if (d == null || !mounted) return;
    setState(() => day = d);
    emit();
  }

  Future<void> pickRange(bool start) async {
    final d = await askDate(start ? from : to);
    if (d == null || !mounted) return;
    setState(() {
      // keep from <= to
      if (start) {
        from = d;
        if (to.isBefore(d)) to = d;
      } else {
        to = d;
        if (from.isAfter(d)) from = d;
      }
    });
    emit();
  }

  void emit() {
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
        widget.onChanged(DateTimeRange(start: from, end: to));
    }
  }

  void select(int i) {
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
                  decoration: BoxDecoration(color: tab == i ? C.thead : Colors.transparent, borderRadius: BorderRadius.circular(18)),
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
          GradBtn(tab == 1 ? '${dmy(day)}${dmy(day) == dmy(DateTime.now()) ? ' (اليوم)' : ''}' : '${monthNames[day.month - 1]} ${day.year}', onTap: tab == 1 ? pickDay : pickMonth),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              setState(() => day = tab == 1 ? day.add(const Duration(days: 1)) : DateTime(day.year, day.month + 1, 1));
              emit();
            },
          ),
        ]),
      if (tab == 3)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: [
            Expanded(child: GradBtn(dmy(from), onTap: () => pickRange(true))),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('إلى', style: TextStyle(color: Colors.white))),
            Expanded(child: GradBtn(dmy(to), onTap: () => pickRange(false))),
          ]),
        ),
    ]);
  }
}

class THead extends StatelessWidget {
  final List<String> cols;
  final List<int>? flex;
  const THead(this.cols, {super.key, this.flex});
  @override
  Widget build(BuildContext context) => _tableText(context, Container(
        color: C.thead,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(children: [
          for (var i = 0; i < cols.length; i++)
            Expanded(flex: flex?[i] ?? 1, child: Text(rn(cols[i]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
      ));
}

class TRow extends StatelessWidget {
  final List<Widget> cells;
  final List<int>? flex;
  final int index;
  final VoidCallback? onTap;
  /// A dark line under the row.
  final bool divider;
  const TRow(this.cells, {super.key, this.flex, this.index = 0, this.onTap, this.divider = false});
  @override
  Widget build(BuildContext context) => _tableText(context, InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(color: index.isEven ? C.hl : Colors.white, border: divider ? const Border(bottom: BorderSide(color: Colors.black87)) : null),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          child: DefaultTextStyle(
            style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(color: Colors.black87, fontSize: 13),
            textAlign: TextAlign.center,
            child: Row(children: [for (var i = 0; i < cells.length; i++) Expanded(flex: flex?[i] ?? 1, child: Center(child: cells[i]))]),
          ),
        ),
      ));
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

/// A card of «إعدادات النظام»: the title with its «؟», the text under it and the control on the far side.
class SystemCard extends StatelessWidget {
  final String title, sub;
  final Widget control;
  const SystemCard(this.title, this.sub, this.control, {super.key});

  /// The same card with an on/off switch.
  SystemCard.toggle(this.title, this.sub, bool value, ValueChanged<bool> onChanged, {super.key})
      : control = Switch(
          value: value,
          activeTrackColor: C.blue2,
          activeThumbColor: Colors.white,
          inactiveTrackColor: const Color(0xFF2B2F36),
          inactiveThumbColor: Colors.black,
          onChanged: onChanged,
        );

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(6, 8, 6, 0),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF11314B), Color(0xFF163957)]),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () => showDialog(context: context, builder: (_) => BlurDialog(title: title, children: [Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.6))])),
                  child: const Icon(Icons.help_outline, color: Colors.white70, size: 17),
                ),
              ]),
              const SizedBox(height: 4),
              Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 12),
          control,
        ]),
      );
}

/// «حجم نص الجداول»: the choices, and the factor each one gives the text of the rows.
const tableTextSizes = <(String, double)>[('عادي', 1), ('كبير', 1.15), ('كبير جدًا', 1.3)];
int get tableTextSize => Prefs.i('tableText', 0).clamp(0, tableTextSizes.length - 1).toInt();

Widget _tableText(BuildContext context, Widget child) {
  final mq = MediaQuery.of(context);
  return MediaQuery(data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(1) * tableTextSizes[tableTextSize].$2)), child: child);
}

class SettingNav extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  const SettingNav(this.title, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        height: 58,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        decoration: mSurface(),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(29),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(children: [
                Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700))),
                const Icon(Icons.chevron_left, color: Color(0xFF3C8FD6)),
              ]),
            ),
          ),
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

/// The navy dialog: "رجوع" in red on the right, the confirming button on the left.
Future<bool> navyDialog(BuildContext context, String title, {Widget? content, String? ok = 'تأكيد', String cancel = 'رجوع'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: C.bg,
      surfaceTintColor: C.bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
      content: content == null ? null : SizedBox(width: 320, child: SingleChildScrollView(child: content)),
      actionsAlignment: MainAxisAlignment.spaceEvenly,
      actions: ok == null
          ? null
          : [
              GradBtn(cancel, red: true, width: 100, onTap: () => Navigator.pop(c, false)),
              GradBtn(ok, width: 100, onTap: () => Navigator.pop(c, true)),
            ],
    ),
  );
  return r ?? false;
}

/// The original's popup: blurred page, rounded navy card, centred title.
class BlurDialog extends StatelessWidget {
  final String title;
  final List<Widget> children, actions;
  const BlurDialog({super.key, required this.title, required this.children, this.actions = const []});
  @override
  Widget build(BuildContext context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Dialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          insetPadding: const EdgeInsets.symmetric(horizontal: 35, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 19)),
              const SizedBox(height: 18),
              Flexible(child: SingleChildScrollView(child: Column(children: children))),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: actions),
              ],
            ]),
          ),
        ),
      );
}

/// Bumped by a save that found a required field empty.
final requiredPulse = ValueNotifier<int>(0);

/// Call after marking the form as tried: every red field shakes and the phone buzzes.
void shakeRequired() => requiredPulse.value++;

/// Shakes its child sideways while [on] is true and a save is refused.
/// Every [WField] with `error:` has it; wrap other required inputs in it too.
class Shake extends StatefulWidget {
  final bool on;
  final Widget child;
  const Shake({super.key, required this.on, required this.child});
  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    requiredPulse.addListener(pulse);
  }

  /// After the frame, so [Shake.on] already reflects the refused save.
  void pulse() => WidgetsBinding.instance.addPostFrameCallback((_) => go());

  void go() {
    if (!mounted || !widget.on || ctl.isAnimating) return;
    HapticFeedback.vibrate();
    ctl.forward(from: 0);
  }

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on) pulse();
  }

  @override
  void dispose() {
    requiredPulse.removeListener(pulse);
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: ctl,
        child: widget.child,
        // four swings that die out
        builder: (_, child) {
          final t = ctl.value;
          final x = 8 * (1 - t) * math.sin(t * math.pi * 8);
          return Transform.translate(offset: Offset(ctl.isAnimating ? x : 0, 0), child: child);
        },
      );
}
