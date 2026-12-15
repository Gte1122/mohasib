import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import '../label_settings.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';

/// «إعدادات توليد الباركود»: sticker preview, test print and every option, saved as they change.
class BarcodeSettings extends StatefulWidget {
  const BarcodeSettings({super.key});
  @override
  State<BarcodeSettings> createState() => _BarcodeSettingsState();
}

class _BarcodeSettingsState extends State<BarcodeSettings> {
  late final w = TextEditingController(text: '${Prefs.i('bc_w', 50)}');
  late final h = TextEditingController(text: '${Prefs.i('bc_h', 30)}');

  static const _helps = <String, String>{
    'bc_pdf': 'عند التفعيل تُطبع الملصقات عبر ملف PDF، وعند الإيقاف تُرسل إلى الطابعة الحرارية مباشرة.',
    'bc_cur': 'لإظهار اسم العملة بجانب السعر على الملصق.',
    'bc_qr': 'لطباعة باركود من نوع QR Code بدلًا من الباركود العادي على الملصق.',
    'bc_pdfShape': 'صفحة لكل ملصق: كل ملصق في صفحة مستقلة بمقاس الملصق. ورقة A4 بشبكة ملصقات: عدة ملصقات في ورقة A4 واحدة.',
    'bc_dpi': 'دقة الطابعة الحرارية بالنقطة في البوصة؛ اختر ما تدعمه طابعة الملصقات لديك.',
    'bc_size': 'مقاس الملصق (العرض × الارتفاع) بالمليمتر؛ اختر مقاسًا جاهزًا أو «مخصص» لإدخاله بنفسك.',
    'bc_offX': 'لمعايرة موضع الطباعة إذا خرج المحتوى مائلًا لأحد الجانبين، وتنطبق على كل ملصق.',
    'bc_offY': 'لمعايرة موضع الطباعة إذا خرج المحتوى أعلى أو أسفل من مكانه، وتنطبق على كل ملصق.',
  };

  void set() => setState(() {});

  Future<void> help(String key, String title) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
          content: Text(_helps[key]!, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5)),
        ),
      );

  Widget card(Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
        child: child,
      );

  Widget label(String title, String? sub, String? helpKey) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (helpKey != null) InkWell(onTap: () => help(helpKey, title), child: const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.help_outline, size: 18, color: Colors.white60))),
            Flexible(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700))),
          ]),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 12))),
        ]),
      );

  Widget toggle(String title, String? sub, String key, bool value, {String? helpKey, ValueChanged<bool>? after}) => card(Row(children: [
        Switch(
          value: value,
          onChanged: (v) async {
            await Prefs.setB(key, v);
            after?.call(v);
            set();
          },
        ),
        const SizedBox(width: 8),
        label(title, sub, helpKey),
      ]));

  Widget pick(String title, String? helpKey, String shown, List<String> items, Future<void> Function(int) onPick, {String? sub}) => card(Row(children: [
        SizedBox(
          width: 140,
          child: PillDrop(
            value: shown,
            items: items,
            onChanged: (v) async {
              await onPick(items.indexOf(v));
              set();
            },
          ),
        ),
        const SizedBox(width: 8),
        label(title, sub, helpKey),
      ]));

  Widget field(String title, TextEditingController c, String key, {int min = 5}) => card(Row(children: [
        SizedBox(
          width: 84,
          child: TextField(
            controller: c,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.black87),
            decoration: InputDecoration(isDense: true, filled: true, fillColor: const Color(0xFFF1F1F1), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
            onChanged: (v) async {
              final n = int.tryParse(v);
              if (n != null && n >= min) await Prefs.setI(key, n);
              set();
            },
          ),
        ),
        const SizedBox(width: 8),
        label(title, null, null),
      ]));

  static final _offsets = [for (var i = -6; i <= 6; i++) i];
  static String offsetText(int half) => half == 0 ? '0' : '${half < 0 ? '-' : '+'}${LabelSettings.mm(half.abs() / 2)} مم';

  Future<void> pickOffset(String key, String title) async {
    final v = await showDialog<int>(
      context: context,
      builder: (c) {
        var q = '';
        return StatefulBuilder(
          builder: (c, setD) {
            final cur = Prefs.i(key, 0);
            final shown = [for (final o in _offsets) if (q.isEmpty || offsetText(o).contains(q)) o];
            return Dialog(
              backgroundColor: C.blue2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: SizedBox(
                width: 220,
                height: 340,
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: TextField(
                      onChanged: (t) => setD(() => q = t.trim()),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: const InputDecoration(isDense: true, hintText: 'ابحث', hintStyle: TextStyle(color: Colors.white54), prefixIcon: Icon(Icons.search, color: Colors.white70, size: 18), border: InputBorder.none),
                    ),
                  ),
                  Expanded(
                    child: ListView(children: [
                      for (final o in shown)
                        ListTile(
                          dense: true,
                          selected: o == cur,
                          selectedTileColor: Colors.white24,
                          leading: o == cur ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                          title: Text(offsetText(o), textAlign: TextAlign.end, style: const TextStyle(color: Colors.white)),
                          onTap: () => Navigator.pop(c, o),
                        ),
                    ]),
                  ),
                ]),
              ),
            );
          },
        );
      },
    );
    if (v != null) {
      await Prefs.setI(key, v);
      set();
    }
  }

  Widget offset(String title, String sub, String key, String helpKey) => card(Row(children: [
        InkWell(
          onTap: () => pickOffset(key, title),
          child: Container(
            width: 46,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white38)),
            child: Text(Prefs.i(key, 0) == 0 ? '0' : LabelSettings.mm(Prefs.i(key, 0) / 2), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(width: 8),
        label(title, sub, helpKey),
      ]));

  static const _sample = '10025';

  Widget preview() {
    final (hh, ww) = LabelSettings.size;
    final price = '1,500${LabelSettings.showCurrency ? ' ${Prefs.currency}' : ''}';
    return card(Column(children: [
      Text('معاينة الملصق ${LabelSettings.caption}', style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Center(
        child: AspectRatio(
          aspectRatio: ww / hh,
          child: Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
            padding: const EdgeInsets.all(8),
            child: Transform.translate(
              offset: Offset(LabelSettings.offsetX * 3, LabelSettings.offsetY * 3),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (LabelSettings.showName) const FittedBox(child: Text('اسم الصنف التجريبي', style: TextStyle(color: Colors.black87, fontSize: 18))),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: AspectRatio(
                      aspectRatio: LabelSettings.qr ? 1 : 2.6,
                      child: CustomPaint(painter: _CodePainter(LabelSettings.qr)),
                    ),
                  ),
                ),
                if (LabelSettings.showNumber && !LabelSettings.qr) const Text(_sample, style: TextStyle(color: Colors.black87, fontSize: 12)),
                if (LabelSettings.showPrice) FittedBox(child: Text(price, style: const TextStyle(color: Colors.black87, fontSize: 24, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      GradBtn('طباعة تجريبية', width: double.infinity, onTap: () => PdfService.barcodeLabels({'barcode': _sample, 'name': 'اسم الصنف التجريبي', 'price': 1500}, 1)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final grid = LabelSettings.grid;
    return AppPage(
      title: 'إعدادات توليد الباركود',
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        preview(),
        toggle('طباعة ملصقات الأصناف PDF', 'لطباعة الملصقات بملف PDF', 'bc_pdf', LabelSettings.pdf, helpKey: 'bc_pdf', after: (v) => toast(context, v ? 'تم تفعيل الطباعة عبر ملف PDF' : 'تم تفعيل الطباعة بواسطة الطابعة الحرارية')),
        toggle('إظهار اسم الصنف', null, 'bc_name', LabelSettings.showName),
        toggle('إظهار السعر', 'سعر بيع التجزئة للوحدة التي يتبعها الباركود', 'bc_price', LabelSettings.showPrice),
        toggle('إظهار العملة بجانب السعر', null, 'bc_cur', LabelSettings.showCurrency, helpKey: 'bc_cur'),
        toggle('إظهار رقم الباركود', 'لإظهار الرقم أسفل الباركود', 'bc_num', LabelSettings.showNumber),
        toggle('استخدام باركود من نوع QR Code', 'بدلًا من الباركود العادي', 'bc_qr', LabelSettings.qr, helpKey: 'bc_qr'),
        const SizedBox(height: 10),
        pick('شكل ملف PDF', 'bc_pdfShape', grid ? 'ورقة A4 بشبكة ملصقات' : 'صفحة لكل ملصق', ['صفحة لكل ملصق', 'ورقة A4 بشبكة ملصقات'], (i) => Prefs.setS('bc_pdfShape', i == 1 ? LabelSettings.gridKey : LabelSettings.pageKey)),
        if (grid) ...[
          pick('عدد الأعمدة', null, '${LabelSettings.columns}', ['1', '2', '3', '4', '5', '6'], (i) => Prefs.setI('bc_cols', i + 1)),
          pick('عدد الصفوف', null, '${LabelSettings.rows}', [for (var i = 1; i <= 20; i++) '$i'], (i) => Prefs.setI('bc_rows', i + 1)),
        ],
        pick('دقة طابعة الملصقات', 'bc_dpi', 'DPI ${LabelSettings.dpi}', [for (final d in LabelSettings.dpis) 'DPI $d'], (i) => Prefs.setI('bc_dpi', LabelSettings.dpis[i])),
        if (!grid) ...[
          pick('مقاس الملصق (عرض × ارتفاع)', 'bc_size', LabelSettings.sizeLabel, [for (final p in LabelSettings.presets) '${p.$1}×${p.$2} مم', 'مخصص'], (i) => Prefs.setS('bc_size', i < LabelSettings.presets.length ? '${LabelSettings.presets[i].$1}x${LabelSettings.presets[i].$2}' : 'custom')),
          if (LabelSettings.custom) ...[
            field('عرض الملصق (مم)', w, 'bc_w'),
            field('ارتفاع الملصق (مم)', h, 'bc_h'),
          ],
        ],
        offset('إزاحة أفقية', 'الموجب لليمين', 'bc_offX2', 'bc_offX'),
        offset('إزاحة رأسية', 'الموجب للأسفل', 'bc_offY2', 'bc_offY'),
      ]),
    );
  }
}

/// Sample code drawn from the `barcode` package, so the preview matches what is printed.
class _CodePainter extends CustomPainter {
  final bool qr;
  _CodePainter(this.qr);
  @override
  void paint(Canvas canvas, Size size) {
    final bc = qr ? Barcode.qrCode() : Barcode.code128();
    final paint = Paint()..color = Colors.black;
    for (final e in bc.make('10025', width: size.width, height: size.height, drawText: false)) {
      if (e is BarcodeBar && e.black) {
        canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width, e.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CodePainter old) => old.qr != qr;
}
