import 'package:flutter/material.dart';
import '../prefs.dart';
import '../report_style.dart';
import '../thermal.dart';
import '../ui.dart';
import '../widgets.dart';

const _card = TextStyle(color: Colors.black87, fontSize: 12);
Color _c(String k) => Color(ReportStyle.value(k));

/// «تغيير تنسيق التقارير»
class ReportFormatScreen extends StatefulWidget {
  const ReportFormatScreen({super.key});
  @override
  State<ReportFormatScreen> createState() => _ReportFormatState();
}

class _ReportFormatState extends State<ReportFormatScreen> {
  Future<void> pick(String key) async {
    final before = ReportStyle.value(key);
    var chosen = before;
    Future<void> apply(int v) async {
      chosen = v;
      await Prefs.setI('rs_$key', v);
      if (mounted) setState(() {});
    }
    var accent = !Colors.primaries.any((m) => [for (final i in const [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]) m[i]!.toARGB32()].contains(before));
    var family = 0;
    final List<ColorSwatch<int>> first = accent ? Colors.accents : [...Colors.primaries, Colors.grey];
    for (var i = 0; i < first.length; i++) {
      if ([for (final n in const [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]) first[i][n]?.toARGB32()].contains(before)) family = i;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final List<ColorSwatch<int>> families = accent ? Colors.accents : [...Colors.primaries, Colors.grey];
          final open = families[family.clamp(0, families.length - 1)];
          final shades = [for (final i in accent ? const [100, 200, 400, 700] : const [50, 100, 200, 300, 400, 500, 600, 700, 800, 900]) if (open[i] != null) open[i]!, if (!accent) ...[Colors.white, Colors.black]];
          Widget square(Color x, bool on, VoidCallback tap) => GestureDetector(
                onTap: tap,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: x, border: Border.all(color: Colors.black12), borderRadius: BorderRadius.circular(8)),
                  child: on ? Icon(Icons.check, color: x.computeLuminance() > .5 ? Colors.black : Colors.white) : null,
                ),
              );
          Widget segment(String name, bool value) => Expanded(
                child: GestureDetector(
                  onTap: () => set(() {
                    accent = value;
                    family = 0;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: accent == value ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(8)),
                    child: Text(name, style: const TextStyle(color: Colors.black87, fontSize: 13)),
                  ),
                ),
              );
          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(10)), child: Row(textDirection: TextDirection.ltr, children: [segment('Accent', true), segment('Primary', false)])),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [for (var i = 0; i < families.length; i++) square(families[i], i == family, () => set(() {
                      family = i;
                      apply(families[i].toARGB32());
                    }))]),
                const SizedBox(height: 14),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final x in shades) square(x, chosen == x.toARGB32(), () => set(() {
                      apply(x.toARGB32());
                    }))]),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('الإلغاء', style: TextStyle(color: Colors.black87))),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حسنًا', style: TextStyle(color: Colors.black87))),
                ]),
              ]),
            ),
          );
        },
      ),
    );
    if (ok != true && chosen != before) await apply(before);
  }

  /// A caption over its numbered colour squares.
  Widget swatches(String title, List<(int, String)> keys) => Column(children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(title, textAlign: TextAlign.center, style: _card)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final (n, k) in keys)
            GestureDetector(
              onTap: () => pick(k),
              child: Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _c(k), border: Border.all(), borderRadius: BorderRadius.circular(6)),
                child: Text('$n', style: TextStyle(fontSize: 11, color: _c(k).computeLuminance() > .5 ? Colors.black : Colors.white)),
              ),
            ),
        ]),
      ]);

  Widget toggle(String key, String title, bool def) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Switch(
            value: Prefs.b(key, def),
            activeTrackColor: C.blue2,
            onChanged: (v) async {
              await Prefs.setB(key, v);
              if (mounted) setState(() {});
            }),
        Text(title, style: _card),
      ]);

  Widget white(List<Widget> children) => Container(
        margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget cells(List<String> v, String fill, String color) => Container(
        color: _c(fill),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        child: Row(children: [for (var i = 0; i < v.length; i++) Expanded(flex: i == 0 ? 3 : 2, child: Text(v[i], textAlign: TextAlign.center, style: TextStyle(color: _c(color), fontSize: 12, fontWeight: FontWeight.bold)))]),
      );

  Widget pill(String text, Color fill, Color color) => Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        width: 100,
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(8)),
        child: Text(text, textDirection: TextDirection.ltr, style: TextStyle(color: color, fontSize: 10)),
      );

  /// A sample invoice wearing the chosen colours.
  Widget preview() {
    final titled = Prefs.b('pdfFillTitle', true);
    final info = TextStyle(color: _c('hText'), fontSize: 11);
    return white([
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Prefs.shopName, style: TextStyle(color: _c('nameAr'), fontSize: 14)),
            Text('Shop name', style: TextStyle(color: _c('nameEn'), fontSize: 12)),
          ]),
        ),
        Column(children: [pill('777000000', _c('h1'), _c('hText')), pill('770000000', _c('h1'), _c('hText'))]),
      ]),
      const SizedBox(height: 4),
      Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: Prefs.b('pdfFillHeader', true) ? _c('h1') : Colors.transparent, border: Border.all(color: _c('h1')), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Text('-', style: TextStyle(color: _c('hText')))),
          Align(alignment: Alignment.topCenter, child: Container(width: 110, height: 28, decoration: BoxDecoration(color: _c('h2'), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18))))),
          Center(child: Text('-', style: TextStyle(color: _c('hText')))),
        ]),
      ),
      Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: titled ? _c('titleFill') : Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Text('فاتورة مبيعات نقدًا', textAlign: TextAlign.center, style: TextStyle(color: _c(titled ? 'titleText' : 'docTitle'), fontSize: 14, fontWeight: FontWeight.bold)),
      ),
      Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: _c('h2'), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(child: Text('طريقة الدفع : نقدًا\nالعملة : ريال', style: info)),
          Expanded(child: Text('رقم الفاتورة :\n10001', textAlign: TextAlign.center, style: info)),
          Expanded(child: Text('22 - 10 - 2022\nاسم العميل : عميل', textAlign: TextAlign.end, style: info)),
        ]),
      ),
      cells(const ['اسم الصنف', 'سعر الوحدة', 'الكمية'], 'thFill', 'thText'),
      for (var i = 1; i <= 3; i++) ...[
        cells(['صنف $i', '2,200', 'كرتون'], Prefs.b('pdfZebra', true) && i.isEven ? 'row2' : 'row1', 'cellText'),
        if (Prefs.b('pdfLines')) const Divider(height: 1, color: Colors.black54),
      ],
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Text('الإجمالي', textAlign: TextAlign.center, style: TextStyle(color: _c('text'), fontSize: 12, fontWeight: FontWeight.bold))),
        Expanded(flex: 2, child: Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: _c('thFill'), borderRadius: BorderRadius.circular(12)), child: Text('6,600 ريال', textAlign: TextAlign.center, style: TextStyle(color: _c('thText'), fontWeight: FontWeight.bold)))),
      ]),
    ]);
  }

  Widget fontRow(BuildContext context, String title, String key, String value, String help) => fontPicker(context, title, key, value, help, () => setState(() {}));

  Future<void> reset() async {
    for (final e in ReportStyle.defaults.entries) {
      await Prefs.setI('rs_${e.key}', e.value);
    }
    await Prefs.setS('rs_fontA4', 'Expo');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تغيير تنسيق التقارير',
        actions: [IconButton(tooltip: 'استعادة الافتراضي', icon: const Icon(Icons.history), onPressed: reset)],
        body: ListView(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: GradBtn('تنسيق الفواتير والسندات الحرارية', width: double.infinity, height: 40, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RollFormatScreen())))),
          white([
            swatches('لون الترويسة الأساسي - لون الترويسة الفرعي', const [(1, 'h1'), (2, 'h2')]),
            swatches('النص داخل الترويسة - نص عنوان الفاتورة', const [(3, 'hText'), (4, 'docTitle')]),
            swatches('اسم الشركة بالعربي - اسم الشركة بالإنجليزية', const [(5, 'nameAr'), (6, 'nameEn')]),
            toggle('pdfFillHeader', 'تعبئة عنوان الترويسة', true),
          ]),
          fontRow(context, 'نوع الخط لتقارير A4', 'rs_fontA4', ReportStyle.fontA4, 'الخط الذي تطبع به التقارير والفواتير والسندات بحجم A4.'),
          preview(),
          white([
            swatches('نص عنوان الفاتورة - تعبئة عنوان الفاتورة', const [(1, 'titleText'), (2, 'titleFill')]),
            swatches('نص عنوان الجدول - تعبئة عنوان الجدول', const [(3, 'thText'), (4, 'thFill')]),
            swatches('نص الجدول - تعبئة الصف الأول - تعبئة الصف الثاني', const [(5, 'cellText'), (6, 'row1'), (7, 'row2')]),
            swatches('لون النص الأساسي في جميع التقارير', const [(8, 'text')]),
            toggle('pdfFillTitle', 'تعبئة عنوان الفاتورة', true),
            toggle('pdfZebra', 'تمييز الصفوف بالألوان', true),
            toggle('pdfLines', 'خط فاصل بين الصفوف', false),
          ]),
        ]),
      );
}

Widget fontPicker(BuildContext context, String title, String key, String value, String help, VoidCallback changed) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22)),
      child: Row(children: [
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 13)),
        IconButton(icon: const Icon(Icons.help_outline, color: Colors.white70, size: 18), onPressed: () => showDialog(context: context, builder: (_) => BlurDialog(title: title, children: [Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))]))),
        const Spacer(),
        DropdownButton<String>(
          value: ReportStyle.fonts.containsKey(value) ? value : 'Expo',
          dropdownColor: C.blue,
          underline: const SizedBox(),
          style: const TextStyle(color: Colors.white),
          items: [for (final f in ReportStyle.fonts.keys) DropdownMenuItem(value: f, child: Text(f))],
          onChanged: (v) async {
            await Prefs.setS(key, v!);
            changed();
          },
        ),
      ]),
    );

/// «حجم خط الفواتير والسندات»
class RollFormatScreen extends StatefulWidget {
  const RollFormatScreen({super.key});
  @override
  State<RollFormatScreen> createState() => _RollFormatState();
}

class _RollFormatState extends State<RollFormatScreen> {
  Widget slide(String title, String key, int def, int min, int max) => Column(children: [
        Text('$title : ${Prefs.i(key, def)}', style: const TextStyle(color: Colors.white)),
        Slider(
            value: Prefs.i(key, def).clamp(min, max).toDouble(),
            min: min.toDouble(),
            max: max.toDouble(),
            divisions: max - min,
            activeColor: C.blue2,
            onChanged: (v) async {
              await Prefs.setI(key, v.round());
              if (mounted) setState(() {});
            }),
      ]);

  Widget slip(double size) {
    final t = TextStyle(color: Colors.black, fontSize: size * .9);
    Widget boxed(String text) => Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2), decoration: BoxDecoration(border: Border.all(), borderRadius: BorderRadius.circular(6)), child: Text(text, style: t));
    TableRow line(List<String> v) => TableRow(children: [for (final x in v) Padding(padding: const EdgeInsets.all(2), child: Text(x, textAlign: TextAlign.center, style: t))]);
    return Container(
      width: 230,
      padding: EdgeInsets.fromLTRB(8, 6.0 + Prefs.i('rs_top', 1), 8, 6.0 + Prefs.i('rs_bottom', 1)),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Column(children: [
        boxed('التاريخ 23-12-2026'),
        const SizedBox(height: 4),
        Text(Prefs.shopName, style: t),
        Text('فاتورة مبيعات نقدًا', style: t.copyWith(fontWeight: FontWeight.bold)),
        Table(border: TableBorder.all(), children: [line(const ['الصنف', 'السعر', 'الكمية', 'الإجمالي']), line(const ['قهوة عربية', '15.00', '2', '30.00']), line(const ['كرواسون', '12.00', '1', '12.00'])]),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text('الإجمالي', style: t), boxed('42.00')]),
      ]),
    );
  }

  Future<void> reset() async {
    await Prefs.setI('rs_scale', 100);
    await Prefs.setI('rs_top', 1);
    await Prefs.setI('rs_bottom', 1);
    await Prefs.setS('rs_fontRoll', 'Expo');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final size = 11 * ReportStyle.rollScale;
    return AppPage(
      title: 'حجم خط الفواتير والسندات',
      actions: [
        IconButton(tooltip: 'استعادة الافتراضي', icon: const Icon(Icons.history), onPressed: reset),
        IconButton(
            tooltip: 'طباعة تجريبية',
            icon: const Icon(Icons.print),
            onPressed: () async {
              try {
                await Thermal.test();
              } catch (_) {
                if (context.mounted) fail(context, 'طابعة البلوتوث غير متصلة');
              }
            }),
      ],
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Center(child: slip(size)),
        const SizedBox(height: 10),
        fontPicker(context, 'نوع الخط للسندات الحرارية', 'rs_fontRoll', ReportStyle.fontRoll, 'الخط الذي تطبع به الفواتير والسندات الحرارية.', () => setState(() {})),
        const SizedBox(height: 10),
        Text('% ${Prefs.i('rs_scale', 100)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        Row(children: [
          const Text('A-', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          Expanded(
            child: Slider(
                value: Prefs.i('rs_scale', 100).clamp(60, 140).toDouble(),
                min: 60,
                max: 140,
                divisions: 16,
                activeColor: C.blue2,
                onChanged: (v) async {
                  await Prefs.setI('rs_scale', v.round());
                  if (mounted) setState(() {});
                }),
          ),
          const Text('A+', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ]),
        slide('الفراغ أعلى الفاتورة', 'rs_top', 1, 0, 30),
        slide('الفراغ أسفل الفاتورة', 'rs_bottom', 1, 0, 30),
        const Text('هذا التعديل ينطبق على الفواتير والسندات الحرارية على ورق 58mm أو 80mm.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
    );
  }
}
