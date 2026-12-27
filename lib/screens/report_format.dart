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
    var chosen = ReportStyle.value(key);
    final all = <Color>[Colors.white, Colors.black, Colors.grey, const Color(0xFF1F5A75), const Color(0xFF53B7CF), const Color(0xFFE6F6FA), ...Colors.primaries, ...Colors.accents];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          content: SingleChildScrollView(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in all)
                GestureDetector(
                  onTap: () => set(() => chosen = x.toARGB32()),
                  child: CircleAvatar(radius: 17, backgroundColor: Colors.black26, child: CircleAvatar(radius: 16, backgroundColor: x, child: chosen == x.toARGB32() ? const Icon(Icons.check, color: Colors.grey) : null)),
                ),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('الإلغاء')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('حسنا'))],
        ),
      ),
    );
    if (ok != true) return;
    await Prefs.setI('rs_$key', chosen);
    if (mounted) setState(() {});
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

  Widget bar(String text, String fill, String color, [double size = 12]) => Container(
        color: _c(fill),
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.all(5),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: _c(color), fontSize: size)),
      );

  Widget preview() => white([
        Text(Prefs.shopName, style: TextStyle(color: _c('nameAr'), fontSize: 13)),
        Text('Shop name', textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: TextStyle(color: _c('nameEn'), fontSize: 11)),
        if (Prefs.b('pdfFillHeader', true)) Container(height: 24, decoration: BoxDecoration(color: _c('h1'), borderRadius: BorderRadius.circular(8)), child: Center(child: Container(width: 90, color: _c('h2'), child: Text('-', textAlign: TextAlign.center, style: TextStyle(color: _c('hText')))))),
        bar('فاتورة مبيعات نقدا', Prefs.b('pdfFillTitle', true) ? 'titleFill' : 'row2', Prefs.b('pdfFillTitle', true) ? 'titleText' : 'docTitle'),
        bar('اسم الصنف        سعر الوحدة        الكمية', 'thFill', 'thText'),
        for (var i = 1; i <= 3; i++) ...[
          bar('صنف $i               2,200               كرتون', Prefs.b('pdfZebra', true) && i.isEven ? 'row2' : 'row1', 'cellText'),
          if (Prefs.b('pdfLines')) const Divider(height: 1, color: Colors.black54),
        ],
        Padding(padding: const EdgeInsets.all(6), child: Text('الإجمالي : 6,600', style: TextStyle(color: _c('text'), fontSize: 12))),
      ]);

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
        Center(
          child: Container(
            width: 220,
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(8, 4.0 + Prefs.i('rs_top', 1), 8, 4.0 + Prefs.i('rs_bottom', 1)),
            child: Text('${Prefs.shopName}\nفاتورة مبيعات نقدا\nقهوة عربية   2   30.00\nالإجمالي : 30.00', textAlign: TextAlign.center, style: TextStyle(color: Colors.black, fontSize: size)),
          ),
        ),
        const SizedBox(height: 10),
        fontPicker(context, 'نوع الخط للسندات الحرارية', 'rs_fontRoll', ReportStyle.fontRoll, 'الخط الذي تطبع به الفواتير والسندات الحرارية.', () => setState(() {})),
        const SizedBox(height: 10),
        slide('حجم الخط %', 'rs_scale', 100, 60, 140),
        slide('الفراغ أعلى الفاتورة', 'rs_top', 1, 0, 30),
        slide('الفراغ أسفل الفاتورة', 'rs_bottom', 1, 0, 30),
        const Text('هذا التعديل ينطبق على الفواتير والسندات الحرارية على ورق 58mm أو 80mm.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 11)),
      ]),
    );
  }
}
