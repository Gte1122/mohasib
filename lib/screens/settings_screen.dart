import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../prefs.dart';
import '../screen_on.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'service_screens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final items = <(String, Widget)>[
      ('إعدادات الفواتير', const InvoiceSettings()),
      ('إعدادات الأصناف', const ProductSettings()),
      ('إعدادات البيع والشراء', const SaleBuySettings()),
      ('إعدادات الطباعة', const PrintSettings()),
      ('إعدادات توليد الباركود', const BarcodeSettings()),
      ('إعدادات النظام', const SystemSettings()),
      ('إعدادات الضريبة', const TaxSettings()),
      ('ترقيم السندات والفواتير', const NumberingSettings()),
      ('تنسيق تقارير PDF', const PdfFormatSettings()),
      ('إرسال الإشعارات', const NotifySettings()),
      ('إعدادات العملة', const CurrencySettings()),
      ('قفل الشاشات', const LockSettings()),
      ('تفضيلات الطابعة الحرارية', const ThermalSettings()),
      ('الإقفال السنوي', const YearCloseScreen()),
    ];
    return AppPage(
      title: 'الإعدادات',
      body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        for (final i in items) SettingNav(i.$1, () => go(i.$2)),
        SettingNav('إعدادات الصناديق والبنوك', () => go(const BoxSettings())),
      ]),
    );
  }
}

/// Explicit save button shown under settings screens that contain input fields.
Widget saveBar(BuildContext context, Future<void> Function() save, {String label = 'حفظ الإعدادات'}) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: GradBtn(label, height: 42, width: double.infinity, onTap: () async {
          FocusScope.of(context).unfocus();
          await save();
          if (context.mounted) toast(context, 'تم حفظ الإعدادات');
        }),
      ),
    );

/// Helper that renders a list of toggle settings backed by Prefs.
class _Toggles extends StatefulWidget {
  final String title;
  final List<(String key, String title, String sub, bool def)> items;
  final Widget? header, footer;
  const _Toggles(this.title, this.items, {this.header, this.footer});
  @override
  State<_Toggles> createState() => _TogglesState();
}

class _TogglesState extends State<_Toggles> {
  @override
  Widget build(BuildContext context) => AppPage(
        title: widget.title,
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          if (widget.header != null) widget.header!,
          for (final i in widget.items) SettingToggle(i.$2, i.$3, Prefs.b(i.$1, i.$4), (v) async {
            // a lock can only be changed by the device owner, which also proves it works
            if (i.$1.startsWith('lock') && !await unlock(context)) return;
            await Prefs.setB(i.$1, v);
            setState(() {});
          }),
          if (widget.footer != null) widget.footer!,
        ]),
      );
}

/// Company identity printed at the top and bottom of invoices and reports.
class InvoiceSettings extends StatefulWidget {
  const InvoiceSettings({super.key});
  @override
  State<InvoiceSettings> createState() => _InvoiceSettingsState();
}

class _InvoiceSettingsState extends State<InvoiceSettings> {
  final name = TextEditingController(text: Prefs.shopName);
  final nameEn = TextEditingController(text: Prefs.s('shopNameEn'));
  final phone = TextEditingController(text: Prefs.shopPhone);
  final phoneEn = TextEditingController(text: Prefs.s('shopPhoneEn'));
  final address = TextEditingController(text: Prefs.s('address'));
  final addressEn = TextEditingController(text: Prefs.s('addressEn'));
  final note = TextEditingController(text: Prefs.s('footerNote'));
  final statementNote = TextEditingController(text: Prefs.s('statementNote'));
  final commercialNo = TextEditingController(text: Prefs.s('commercialNo'));
  final driveName = TextEditingController(text: Prefs.s('driveName'));

  Future<void> save() async {
    Prefs.shopName = name.text.trim().isEmpty ? 'المحاسب المالي' : name.text.trim();
    Prefs.shopPhone = phone.text.trim();
    for (final (k, c) in [
      ('shopNameEn', nameEn), ('shopPhoneEn', phoneEn), ('address', address), ('addressEn', addressEn),
      ('footerNote', note), ('statementNote', statementNote), ('commercialNo', commercialNo), ('driveName', driveName),
    ]) {
      await Prefs.setS(k, c.text.trim());
    }
  }

  Future<void> pickLogo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    // a new file name each time, so the old picture is not shown from the image cache
    final file = await File(x.path).copy('${dir.path}/logo_${DateTime.now().millisecondsSinceEpoch}');
    await Prefs.setS('logo', file.path);
    if (mounted) setState(() {});
  }

  Widget card(Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final logo = Prefs.s('logo');
    final hasLogo = logo.isNotEmpty && File(logo).existsSync();
    return AppPage(
      title: 'إعدادات الفواتير',
      actions: [
        IconButton(tooltip: 'حفظ', icon: const Icon(Icons.save), onPressed: () async {
          await save();
          if (context.mounted) toast(context, 'تم حفظ الإعدادات');
        }),
      ],
      bottom: saveBar(context, save, label: 'حفظ البيانات'),
      body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        card(Column(children: [
          const Text('شعار الشركة', style: TextStyle(color: Colors.black87, fontSize: 13)),
          const SizedBox(height: 6),
          InkWell(
            onTap: pickLogo,
            child: hasLogo ? Image.file(File(logo), height: 90) : const Icon(Icons.add_photo_alternate, size: 70, color: C.blue),
          ),
          if (hasLogo)
            TextButton(
              onPressed: () async {
                await Prefs.setS('logo', '');
                setState(() {});
              },
              child: const Text('حذف الشعار', style: TextStyle(color: Colors.red)),
            ),
        ])),
        card(WField(c: name, label: 'اسم الشركة الذي يظهر في الفواتير')),
        card(WField(c: nameEn, label: 'اسم الشركة بالانجليزية')),
        card(WField(c: phone, label: 'رقم الهاتف بالعربية', lines: 3)),
        card(WField(c: phoneEn, label: 'رقم الهاتف بالانجليزية', hint: 'يمكن إضافة عدة أرقام بالضغط على سطر جديد', lines: 3)),
        card(WField(c: address, label: 'عنوان الشركة', lines: 2)),
        card(WField(c: addressEn, label: 'العنوان بالانجليزية', lines: 2)),
        card(WField(c: note, label: 'ملاحظات تكتب آخر الفاتورة', lines: 3)),
        card(WField(c: statementNote, label: 'ملاحظات تكتب آخر كشف الحساب للعملاء والموردين', lines: 3)),
        card(WField(c: commercialNo, label: 'رقم السجل التجاري', hint: '0', number: true)),
        card(WField(c: driveName, label: 'اسم الملف المخصص لقاعدة البيانات على درايف')),
      ]),
    );
  }
}

class SaleBuySettings extends StatelessWidget {
  const SaleBuySettings({super.key});
  @override
  Widget build(BuildContext context) => const _Toggles('إعدادات البيع والشراء', [
        ('avgCost', 'حساب متوسط سعر الشراء للصنف', 'لحساب متوسط سعر الشراء عند تعديل سعر صنف في فاتورة المشتريات', true),
        ('repeatItems', 'تكرار الصنف في الفاتورة', 'تكرار الصنف في الفاتورة في حال وجوده مسبقًا', false),
        ('blockOutOfStock', 'منع بيع الصنف عند نفاد الكمية', 'منع إضافة الصنف إلى فاتورة المبيعات إذا نفدت الكمية', false),
        ('bonus', 'الكميات المجانية (البونص)', 'السماح ببيع وشراء الكميات المجانية للأصناف', true),
        ('quickSale', 'تفعيل البيع السريع', 'لإضافة خيار البيع النقدي السريع عند إضافة فاتورة البيع', true),
        ('splitScreen', 'تقسيم شاشة البيع', 'لتقسيم شاشة البيع عند الوضع الأفقي للجهاز', true),
        ('extScanner', 'استخدام قارئ باركود خارجي', 'للعمل بواسطة قارئ باركود لفحص الأصناف', false),
        ('showTotalTop', 'إظهار إجمالي الفاتورة أعلى الشاشة', 'عرض إجمالي الفاتورة في شاشة المبيعات فوق رقم الفاتورة', false),
        ('showTotalTopKeys', 'إظهار مربع الإجمالي أعلى لوحة المفاتيح', 'عرض مربع الإجمالي عند البحث عن صنف', false),
        ('noLowStockAlert', 'منع التنبيه بنفاد كمية الصنف', 'منع ظهور التنبيه عند نفاد الصنف في فواتير المبيعات', false),
      ]);
}

class ProductSettings extends StatefulWidget {
  const ProductSettings({super.key});
  @override
  State<ProductSettings> createState() => _ProductSettingsState();
}

class _ProductSettingsState extends State<ProductSettings> {
  final days = TextEditingController(text: '${Prefs.i('expiryDays', 30)}');

  Widget box(Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
        child: child,
      );

  Widget title(String t, String sub, [String? help]) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold))),
          if (help != null)
            InkWell(
              onTap: () => navyDialog(context, t, ok: null, content: Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.7))),
              child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.help_outline, size: 18, color: C.teal)),
            ),
        ]),
        const SizedBox(height: 2),
        Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ]);

  Widget toggle(String key, String t, String sub, String help) => box(Row(children: [
        Expanded(child: title(t, sub, help)),
        Switch(
          value: Prefs.b(key),
          activeTrackColor: C.blue2,
          onChanged: (v) async {
            await Prefs.setB(key, v);
            setState(() {});
          },
        ),
      ]));

  Future<void> allConsumer() async {
    final pct = TextEditingController(text: Prefs.s('consumerPct'));
    if (!await navyDialog(context, 'تعديل نسبة سعر المستهلك',
        ok: 'حفظ',
        cancel: 'إلغاء',
        content: StatefulBuilder(
            builder: (c, set) => SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text(
                        'يمكنك هنا تحديد نسبة سعر المستهلك التي يتم تطبيقها على كافة الأصناف المتوفرة في المخزن دفعة واحدة، بدلًا من تعديل نسبة كل صنف بشكل منفصل.\n\nأدخل النسبة التي تريدها ثم اضغط على الزر أدناه لتطبيقها على جميع الأصناف دفعة واحدة، ويمكنك لاحقًا تعديل نسبة أي صنف بشكل مستقل من شاشة تعديله.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 13, height: 1.6)),
                    const SizedBox(height: 12),
                    WField(c: pct, number: true, center: true, hint: 'نسبة سعر المستهلك (%)', onChanged: (_) => set(() {})),
                    const SizedBox(height: 8),
                    GradBtn('تعديل كافة الأصناف للنسبة ${money(num0(pct.text))}%', width: double.infinity, onTap: () async {
                      final d = await Db.get();
                      await d.update('products', {'consumerPct': num0(pct.text) > 0 ? num0(pct.text) : null});
                      if (c.mounted) toast(c, 'تم تعديل كافة الأصناف للنسبة ${money(num0(pct.text))}%');
                    }),
                  ]),
                )))) {
      return;
    }
    await Prefs.setS('consumerPct', pct.text.trim());
    if (mounted) toast(context, 'تم حفظ نسبة سعر المستهلك بنجاح');
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات الأصناف',
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          toggle('showExpiry', 'انتهاء الأصناف', 'للتنبيه عند قرب انتهاء تاريخ الأصناف', 'فعّله إذا كانت أصنافك لها تاريخ انتهاء، مثل المواد الغذائية والأدوية. يظهر حقل التاريخ في بيانات الصنف.'),
          if (Prefs.b('showExpiry')) ...[
            toggle('expiryNotify', 'تنبيه قرب انتهاء الأصناف', 'إشعار في الهاتف قبل انتهاء الأصناف', 'يصلك إشعار حتى لو كان التطبيق مغلقًا، ويظهر تنبيه عند فتحه. بعد إعادة تشغيل الهاتف افتح التطبيق مرة واحدة.'),
            box(Row(children: [
              Expanded(child: title('أيام التنبيه قبل الانتهاء', 'يبدأ التنبيه قبل تاريخ الانتهاء بهذا العدد من الأيام')),
              const SizedBox(width: 8),
              SizedBox(
                  width: 80,
                  child: WField(c: days, number: true, center: true, onChanged: (v) {
                    final n = int.tryParse(v);
                    if (n != null) Prefs.setI('expiryDays', n);
                  })),
            ])),
          ],
          toggle('multiUnits', 'وحدات الأصناف', 'لإدخال الصنف بأكثر من وحدة', 'فعّله إذا كان الصنف يباع بأكثر من وحدة، مثل الكرتون والحبة.'),
          toggle('prodBarcode', 'باركود الأصناف', 'للبحث عن الأصناف بواسطة الباركود', 'فعّله إذا كنت تستخدم الباركود بقارئ أو بكاميرا الجهاز.'),
          toggle('autoBarcode', 'توليد الباركود', 'توليد باركود للأصناف وطباعته', 'للأصناف التي ليس عليها ترميز: يولّد التطبيق رقمًا ويمكن طباعة ملصقه.'),
          toggle('prodCompany', 'اسماء شركات الأصناف', 'لإضافة اسماء شركات/موردين الأصناف', 'لتسجيل الشركة أو المورد لكل صنف والفرز أو تعديل الأسعار حسبها.'),
          toggle('prodSerial', 'الرقم التسلسلي للأصناف', 'لتسجيل الرقم التسلسلي لكل صنف عند البيع والشراء', 'للأجهزة التي لكل قطعة منها رقم خاص، مثل الجوالات.'),
          toggle('prodBatch', 'رقم التشغيلة للأصناف', 'لإضافة حقل رقم التشغيلة للأصناف', 'للأصناف التي تُتابع برقم دفعة الإنتاج.'),
          toggle('multiStore', 'تعدد المخازن', 'لإضافة أكثر من مخزن للأصناف', 'لإضافة مخازن أخرى والتحويل بينها.'),
          toggle('consumerPriceOn', 'تفعيل سعر المستهلك بفواتير المبيعات', 'لإظهار سعر المستهلك المقترح للأصناف', 'نسبة تزاد على سعر البيع لتعريف المشتري بالسعر المقترح للمستهلك.'),
          if (Prefs.b('consumerPriceOn')) Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 0), child: GradBtn('تعديل نسبة سعر المستهلك لكافة الأصناف', onTap: allConsumer)),
        ]),
      );
}

class PrintSettings extends StatefulWidget {
  const PrintSettings({super.key});
  @override
  State<PrintSettings> createState() => _PrintSettingsState();
}

class _PrintSettingsState extends State<PrintSettings> {
  Widget action() => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Row(children: [
          const Expanded(child: Text('اختر الإجراء المطلوب لملفات PDF', style: TextStyle(color: Colors.black87, fontSize: 13))),
          DropdownButton<String>(
            value: Prefs.s('pdfAction', 'print'),
            dropdownColor: Colors.white,
            style: const TextStyle(color: Colors.black87, fontSize: 12),
            items: const [DropdownMenuItem(value: 'print', child: Text('طباعة مباشرة')), DropdownMenuItem(value: 'open', child: Text('فتح الملف'))],
            onChanged: (v) async {
              await Prefs.setS('pdfAction', v!);
              setState(() {});
            },
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => _Toggles('إعدادات الطباعة', header: action(), const [
        ('autoPrintSale', 'طباعة فواتير البيع تلقائيًا', 'لطباعة الفواتير بعد عملية البيع تلقائيًا', false),
        ('autoPrintBuy', 'طباعة فواتير الشراء تلقائيًا', 'لطباعة الفواتير بعد عملية الشراء تلقائيًا', false),
        ('printLastSale', 'طباعة آخر فاتورة مبيعات', 'لعرض زر طباعة آخر فاتورة مبيعات من شاشة المبيعات', false),
        ('pdfA4', 'PDF (A4) فتح الفاتورة', 'فتح الفاتورة مباشرة بتنسيق A4 بعد عملية البيع أو الشراء', false),
        ('pdf58', 'PDF (58مم) فتح الفاتورة', 'فتح الفاتورة مباشرة بتنسيق (58مم) بعد عملية البيع أو الشراء', false),
        ('showSeller', 'عرض توقيع البائع بالفاتورة', 'لإظهار خيار توقيع البائع والمستلم في فاتورة المبيعات', false),
        ('printClientPhone', 'طباعة العميل ورقم وعنوان', 'لإظهار اسم العميل ورقم وعنوانه في فاتورة المبيعات', false),
        ('printStoreName', 'طباعة اسم مخزن الصنف', 'طباعة اسم مخزن الصنف في فواتير A4', false),
        ('printDebt', 'طباعة المديونية في الفواتير', 'لطباعة مديونية العميل/المورد في الفاتورة', false),
        ('printTwo', 'طباعة فاتورتين مبيعيتين', 'عند التفعيل سيتم طباعة فاتورتين مبيعيتين عند تفعيل خيار الطباعة المبكرة', false),
      ]);
}

class BarcodeSettings extends StatefulWidget {
  const BarcodeSettings({super.key});
  @override
  State<BarcodeSettings> createState() => _BarcodeSettingsState();
}

class _BarcodeSettingsState extends State<BarcodeSettings> {
  late final Map<String, TextEditingController> n = {
    for (final k in ['gapTop', 'gapBottom', 'gapBetween', 'height', 'width']) k: TextEditingController(text: '${Prefs.i('bc_$k', k == 'height' ? 30 : (k == 'width' ? 50 : 0))}')
  };

  Widget num(String k, String title) => NumSetting(title, null, n[k]!, (v) => Prefs.setI('bc_$k', int.tryParse(v) ?? 0));

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات توليد الباركود',
        bottom: saveBar(context, () async {
          for (final e in n.entries) {
            await Prefs.setI('bc_${e.key}', int.tryParse(e.value.text) ?? 0);
          }
        }),
        body: ListView(children: [
          SettingToggle('طباعة ملصقات الأصناف PDF', 'لطباعة الملصقات ب ملف PDF', Prefs.b('bc_pdf'), (v) async {
            await Prefs.setB('bc_pdf', v);
            setState(() {});
          }),
          SettingToggle('إظهار اسم الصنف والسعر', 'لإظهار بيانات الصنف أسفل الباركود', Prefs.b('bc_name'), (v) async {
            await Prefs.setB('bc_name', v);
            setState(() {});
          }),
          SettingToggle('إظهار رقم باركود الصنف', 'لإظهار رقم باركود الصنف أسفل ملصق الباركود', Prefs.b('bc_num'), (v) async {
            await Prefs.setB('bc_num', v);
            setState(() {});
          }),
          num('gapBetween', 'ادخل مسافة الفراغ بين الملصقات'),
          num('gapTop', 'ادخل مسافة الفراغ أعلى الباركود'),
          num('gapBottom', 'ادخل مسافة الفراغ أسفل الباركود'),
          num('height', 'ادخل ارتفاع الباركود'),
          num('width', 'ادخل عرض الباركود'),
        ]),
      );
}

class SystemSettings extends StatefulWidget {
  const SystemSettings({super.key});
  @override
  State<SystemSettings> createState() => _SystemSettingsState();
}

class _SystemSettingsState extends State<SystemSettings> {
  final dec = TextEditingController(text: '${Prefs.i('decimals', 2)}');
  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات النظام',
        bottom: saveBar(context, () async {
          await Prefs.setI('decimals', (int.tryParse(dec.text) ?? 2).clamp(0, 6));
          setState(() {});
        }),
        body: ListView(children: [
          SettingToggle('إبقاء الشاشة قيد التشغيل', 'لمنع إطفاء الشاشة عند استخدام النظام', Prefs.b('keepAwake'), (v) async {
            await Prefs.setB('keepAwake', v);
            await keepScreenOn(v);
            setState(() {});
          }),
          NumSetting('عدد الأرقام العشرية بعد الفاصلة', 'اضبط عدد الأرقام العشرية التي تظهر بعد الفاصلة في المبالغ', dec, (v) => Prefs.setI('decimals', int.tryParse(v) ?? 2)),
          for (final s in const [('maintenance', 'قسم الصيانة', 'لتفعيل خاصية الصيانة وتقريرها'), ('programming', 'قسم البرمجة', 'لتفعيل خاصية البرمجة في شاشة الصيانة'), ('rental', 'قسم التأجير', 'لتفعيل خاصية التأجير وتقريره'), ('tailoring', 'قسم الخياطة', 'لتفعيل خاصية الخياطة وتقريرها')])
            SettingToggle(s.$2, s.$3, Prefs.b('sec_${s.$1}'), (v) async {
              await Prefs.setB('sec_${s.$1}', v);
              setState(() {});
              if (context.mounted) toast(context, 'قم بإعادة تشغيل النظام لحفظ التغييرات');
            }),
        ]),
      );
}

class TaxSettings extends StatefulWidget {
  const TaxSettings({super.key});
  @override
  State<TaxSettings> createState() => _TaxSettingsState();
}

class _TaxSettingsState extends State<TaxSettings> {
  final pct = TextEditingController(text: '${Prefs.taxPercent}');
  final no = TextEditingController(text: Prefs.taxNumber);
  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات الضريبة',
        bottom: saveBar(context, () async {
          Prefs.taxPercent = num0(pct.text).toDouble();
          Prefs.taxNumber = no.text.trim();
        }),
        body: ListView(children: [
          SettingToggle('تفعيل الضريبة على الفواتير', 'لإضافة قيمة الضريبة المضافة في فواتير المبيعات والمشتريات', Prefs.taxEnabled, (v) async {
            Prefs.taxEnabled = v;
            setState(() {});
            if (v && context.mounted) {
              if (await appDialog(context, 'تعديل ضريبة الأصناف', content: const Text('هل تريد تعديل قيمة الضريبة المضافة لكافة الأصناف المتوفرة في المخزن إلى النسبة', textAlign: TextAlign.center))) {
                final d = await Db.get();
                await d.update('products', {'isTaxed': 1, 'buyTaxed': 1, 'taxValue': Prefs.taxPercent});
              }
            }
          }),
          if (Prefs.taxEnabled) ...[
            NumSetting('نسبة الضريبة %', null, pct, (v) => Prefs.taxPercent = num0(v)),
            SettingToggle('السعر شامل الضريبة', 'سعر البيع والشراء المدخل يتضمن قيمة الضريبة', Prefs.b('taxIncluded'), (v) async {
              await Prefs.setB('taxIncluded', v);
              setState(() {});
            }),
            SettingToggle('طباعة QR code في الفاتورة', 'رمز الفاتورة الضريبية المبسطة في فواتير المبيعات', Prefs.b('taxQr'), (v) async {
              await Prefs.setB('taxQr', v);
              setState(() {});
            }),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: GradBtn('تعديل الضريبة لكافة الأصناف', height: 42, onTap: () async {
                Prefs.taxPercent = num0(pct.text).toDouble();
                if (!await appDialog(context, 'تعديل ضريبة الأصناف', content: Text('سيتم تعديل ضريبة كافة الأصناف إلى ${Prefs.taxPercent}%', textAlign: TextAlign.center))) return;
                final d = await Db.get();
                await d.update('products', {'isTaxed': 1, 'buyTaxed': 1, 'taxValue': Prefs.taxPercent});
                if (context.mounted) toast(context, 'تم تعديل الضريبة');
              }),
            ),
          ],
          Container(
            margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: WField(c: no, label: 'الرقم الضريبي للمنشأة', onChanged: (v) => Prefs.taxNumber = v),
          ),
        ]),
      );
}

class NumberingSettings extends StatefulWidget {
  const NumberingSettings({super.key});
  @override
  State<NumberingSettings> createState() => _NumberingSettingsState();
}

class _NumberingSettingsState extends State<NumberingSettings> {
  late final c = {for (final k in ['clientVoucher', 'supplierVoucher', 'buyStart', 'saleStart']) k: TextEditingController(text: '${Prefs.i(k, k.endsWith('Voucher') ? 0 : 10000)}')};
  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات ترقيم السندات والفواتير',
        bottom: saveBar(context, () async {
          for (final e in c.entries) {
            await Prefs.setI(e.key, int.tryParse(e.value.text) ?? (e.key.endsWith('Voucher') ? 0 : 10000));
          }
        }),
        body: ListView(children: [
          SettingToggle('ترقيم سندات القبض والصرف تلقائيًا', 'لزيادة أرقام السندات للعملاء والموردين بشكل تلقائي بعد كل عملية', Prefs.b('autoVoucher'), (v) async {
            await Prefs.setB('autoVoucher', v);
            setState(() {});
          }),
          if (Prefs.b('autoVoucher')) ...[
            NumSetting('رقم سند العميل', null, c['clientVoucher']!, (v) => Prefs.setI('clientVoucher', int.tryParse(v) ?? 0)),
            NumSetting('رقم سند المورد', null, c['supplierVoucher']!, (v) => Prefs.setI('supplierVoucher', int.tryParse(v) ?? 0)),
          ],
          NumSetting('رقم فاتورة المشتريات', null, c['buyStart']!, (v) => Prefs.setI('buyStart', int.tryParse(v) ?? 10000)),
          NumSetting('رقم فاتورة المبيعات', null, c['saleStart']!, (v) => Prefs.setI('saleStart', int.tryParse(v) ?? 10000)),
        ]),
      );
}

class PdfFormatSettings extends StatefulWidget {
  const PdfFormatSettings({super.key});
  @override
  State<PdfFormatSettings> createState() => _PdfFormatSettingsState();
}

class _PdfFormatSettingsState extends State<PdfFormatSettings> {
  static const colors = [Color(0xFF1F5A75), Color(0xFF3FA9C9), Color(0xFF2E7D32), Color(0xFFC62828), Color(0xFF6A1B9A), Color(0xFF455A64), Color(0xFFEF6C00), Color(0xFF000000)];

  Widget toggle(String key, String title, bool def) => Row(children: [
        Text(title, style: const TextStyle(color: Colors.black87, fontSize: 12)),
        const Spacer(),
        Switch(
          value: Prefs.b(key, def),
          onChanged: (v) async {
            await Prefs.setB(key, v);
            setState(() {});
          },
        ),
      ]);

  /// A small invoice that shows what the chosen options will look like.
  Widget preview() {
    final accent = Color(Prefs.i('pdfColor', 0xFF3FA9C9));
    final fill = Prefs.b('pdfFillHeader', true), titleFill = Prefs.b('pdfFillTitle', true);
    Widget row(List<String> t, {Color? bg, Color color = Colors.black87}) => Container(
          decoration: BoxDecoration(color: bg, border: Prefs.b('pdfLines') ? Border.all(color: Colors.black26, width: .5) : null),
          padding: const EdgeInsets.all(3),
          child: Row(children: [for (final x in t) Expanded(child: Text(x, textAlign: TextAlign.center, style: TextStyle(color: color, fontSize: 10)))]),
        );
    return Column(children: [
      Container(
        width: double.infinity,
        color: titleFill ? accent : null,
        child: Text('فاتورة مبيعات نقدًا', textAlign: TextAlign.center, style: TextStyle(color: titleFill ? Colors.white : accent, fontSize: 12, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 4),
      row(['اسم الصنف', 'سعر الوحدة', 'الكمية'], bg: fill ? accent : null, color: fill ? Colors.white : accent),
      for (var i = 0; i < 3; i++) row(['صنف ${i + 1}', '2,200', 'كرتون'], bg: i.isOdd && Prefs.b('pdfZebra', true) ? accent.withValues(alpha: .15) : null),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    Widget card(Widget child) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: child,
        );
    return AppPage(
      title: 'تغيير تنسيق التقارير',
      actions: [
        IconButton(
          tooltip: 'استعادة التنسيق الافتراضي',
          icon: const Icon(Icons.restore),
          onPressed: () async {
            await Prefs.setI('pdfColor', 0xFF3FA9C9);
            await Prefs.setB('pdfFillHeader', true);
            await Prefs.setB('pdfFillTitle', true);
            await Prefs.setB('pdfZebra', true);
            await Prefs.setB('pdfLines', false);
            setState(() {});
          },
        ),
      ],
      body: ListView(padding: const EdgeInsets.all(10), children: [
        card(Column(children: [
          const Text('اضغط لتغيير ألوان الترويسة', style: TextStyle(color: Colors.black87, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in colors)
              GestureDetector(
                onTap: () async {
                  await Prefs.setI('pdfColor', c.toARGB32());
                  setState(() {});
                },
                child: CircleAvatar(radius: 16, backgroundColor: c, child: Prefs.i('pdfColor', 0xFF3FA9C9) == c.toARGB32() ? const Icon(Icons.check, color: Colors.white, size: 16) : null),
              ),
          ]),
        ])),
        card(preview()),
        card(Column(children: [
          toggle('pdfFillTitle', 'تعبئة عنوان الفاتورة', true),
          toggle('pdfFillHeader', 'تعبئة عنوان الترويسة', true),
          toggle('pdfZebra', 'تمييز الصفوف بالألوان', true),
          toggle('pdfLines', 'خط فاصل بين الصفوف', false),
        ])),
      ]),
    );
  }
}

class NotifySettings extends StatelessWidget {
  const NotifySettings({super.key});

  Future<void> editDoneText(BuildContext context) async {
    final c = TextEditingController(text: Prefs.s('maintDoneText', serviceDoneText));
    if (await appDialog(context, 'نص رسالة الانتهاء من الصيانة', ok: 'حفظ', content: SizedBox(width: 300, child: WField(c: c, lines: 4)))) {
      await Prefs.setS('maintDoneText', c.text.trim().isEmpty ? serviceDoneText : c.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => _Toggles(
        'إرسال الإشعارات برسائل نصية',
        const [
          ('nItems', 'تضمين بيانات الأصناف في الإشعار', 'لإضافة أسماء الأصناف عند إرسال الفاتورة كرسالة نصية', false),
          ('nSaleCash', 'إشعارات بفواتير المبيعات النقدية', 'لإرسال إشعار للعميل بفاتورة البيع النقدي', false),
          ('nSaleCredit', 'إشعارات بفواتير المبيعات الآجلة', 'لإرسال إشعار للعميل بفاتورة البيع الآجل', false),
          ('nBuyCash', 'إشعارات بفواتير المشتريات النقدية', 'لإرسال إشعار للمورد بفاتورة الشراء النقدي', false),
          ('nBuyCredit', 'إشعارات بفواتير المشتريات الآجلة', 'لإرسال إشعار للمورد بفاتورة الشراء الآجل', false),
          ('nClientVoucher', 'إرسال إشعارات بسندات العملاء', 'لإرسال إشعار للعميل عند عمل سند القبض أو السلفة', false),
          ('nSupplierVoucher', 'إرسال إشعارات بسندات الموردين', 'لإرسال إشعار للمورد عند عمل سند قبض أو صرف', false),
          ('nEmployee', 'إرسال إشعارات بسحبيات الموظف', 'لإرسال إشعار للموظف عند عملية سحب مبلغ', false),
          ('nMaintDone', 'إرسال إشعارات عند انتهاء الصيانة', 'لإرسال إشعار للعميل عند تغيير حالة الصيانة إلى منتهي', false),
        ],
        footer: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: GradBtn('إضغط لاختيار نص رسالة الانتهاء من الصيانة', height: 42, onTap: () => editDoneText(context)),
        ),
        header: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: const Text('يمكن إرسال إشعارات للعملاء والموردين برسالة نصية sms أو عبر الواتس اب عند كل عملية وتتمثل الرسالة بإجمالي الفاتورة/السند والمديونية الحالية على العميل أو الرصيد الحالي للمورد.', style: TextStyle(color: Colors.black87, fontSize: 12)),
        ),
      );
}

class LockSettings extends StatelessWidget {
  const LockSettings({super.key});
  @override
  Widget build(BuildContext context) => _Toggles('اختر الشاشات والخصائص المراد قفلها', header: Container(
        margin: const EdgeInsets.all(8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: const Text('طريقة الإقفال: بصمة الجهاز (أو رمز قفل الجهاز)', style: TextStyle(color: Colors.black87, fontSize: 13)),
      ), const [
        ('lockBio', 'تفعيل الدخول للنظام بالبصمة', '', false),
        ('lockProducts', 'تعديل/حذف الأصناف', '', false),
        ('lockAddParty', 'إضافة عميل/مورد', '', false),
        ('lockClients', 'تعديل/حذف العملاء', '', false),
        ('lockEmployees', 'إضافة/تعديل/حذف الموظفين', '', false),
        ('lockSuppliers', 'تعديل/حذف الموردين', '', false),
        ('lockReports', 'الاستعلامات والتقارير', '', false),
        ('lockSaleView', 'عرض فواتير المبيعات', '', false),
        ('lockSaleDelete', 'حذف فواتير المبيعات ومردوداتها', '', false),
        ('lockBuyView', 'عرض فواتير المشتريات', '', false),
        ('lockBuyDelete', 'حذف فواتير المشتريات ومردوداتها', '', false),
        ('lockSettings', 'الإعدادات', '', false),
        ('blockBuyPriceEdit', 'منع تعديل سعر الشراء من فاتورة المشتريات', '', false),
        ('autoSalePrice', 'تعديل أسعار البيع للصنف تلقائيا عند التعديل على سعر الصنف من فاتورة المشتريات', '', false),
        ('showProfit', 'إظهار مبلغ الربح عند عملية البيع', '', false),
        ('blockDiscount', 'منع الخصومات عند عملية البيع', '', false),
        ('allowEditPrice', 'السماح بتعديل سعر الصنف عند عملية البيع', '', true),
      ]);
}

class ThermalSettings extends StatelessWidget {
  const ThermalSettings({super.key});
  @override
  Widget build(BuildContext context) => _Toggles(
        'تفضيلات الطابعة الحرارية',
        const [
          ('thermalInApp', 'الطباعة من داخل التطبيق', 'اختر هذا الخيار إذا قمت بتوصيلها من خلال التطبيق', true),
          ('thermalExternal', 'الطباعة من خارج التطبيق', 'اختر هذا الخيار إذا كنت تطبع الفواتير باستخدام برامج أخرى خارج التطبيق', false),
          ('thermalSunmi', 'الطباعة بواسطة جهاز Sunmi', 'فعل هذا الخيار إذا كنت تستخدم التطبيق على جهاز Sunmi', false),
        ],
        header: Container(
          margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
          child: const Text('اختر طريقة الطباعة التي تناسب جهازك وطريقتك في العمل. إذا كنت تستخدم طابعة حرارية تدعم Bluetooth أو USB يمكنك توصيلها مباشرة بالتطبيق.', style: TextStyle(color: Colors.black87, fontSize: 12)),
        ),
      );
}

class CurrencySettings extends StatelessWidget {
  const CurrencySettings({super.key});
  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تغيير عملات الأصناف',
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: const Text('يمكنك تغيير عملات الأصناف من عملة إلى أخرى في حال الرغبة في تغيير عملة مجموعة من الأصناف. مثلاً من الريال اليمني إلى الريال السعودي، ويتم تغيير جميع عملات الأصناف السابقة إلى الجديدة.', style: TextStyle(color: Colors.black87, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          GradBtn('تحديد عملات الصنف', height: 42, onTap: () async {
            final d = await Db.get();
            final cur = [for (final r in await d.query('currencies', orderBy: '_id')) '${r['name']}'];
            String a = cur.first, b = cur.length > 1 ? cur[1] : cur.first;
            if (!context.mounted) return;
            final ok = await showDialog<bool>(
              context: context,
              builder: (c) => StatefulBuilder(
                builder: (c, set) => AlertDialog(
                  backgroundColor: Colors.white,
                  title: const Text('اختر العملة السابقة والعملة الجديدة', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 15)),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('تحويل الأصناف من العملة :', style: TextStyle(color: Colors.black87, fontSize: 12)),
                    DropdownButton<String>(value: a, isExpanded: true, dropdownColor: Colors.white, style: const TextStyle(color: Colors.black87), items: [for (final x in cur) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => set(() => a = v!)),
                    const Text('إلى العملة :', style: TextStyle(color: Colors.black87, fontSize: 12)),
                    DropdownButton<String>(value: b, isExpanded: true, dropdownColor: Colors.white, style: const TextStyle(color: Colors.black87), items: [for (final x in cur) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => set(() => b = v!)),
                  ]),
                  actionsAlignment: MainAxisAlignment.spaceEvenly,
                  actions: [GradBtn('إلغاء', red: true, onTap: () => Navigator.pop(c, false)), GradBtn('متابعة', onTap: () => Navigator.pop(c, true))],
                ),
              ),
            );
            if (ok == true) {
              await d.update('products', {'currency': b}, where: 'currency = ? OR currency IS NULL', whereArgs: [a]);
              if (context.mounted) toast(context, 'تم تغيير العملة');
            }
          }),
        ]),
      );
}

class BoxSettings extends StatefulWidget {
  const BoxSettings({super.key});
  @override
  State<BoxSettings> createState() => _BoxSettingsState();
}

class _BoxSettingsState extends State<BoxSettings> {
  List<Map<String, Object?>> boxes = [];
  Future<void> load() async {
    final b = await listBoxes(all: true);
    if (mounted) setState(() => boxes = b);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> edit([Map<String, Object?>? b]) async {
    final d = await Db.get();
    final currencies = {Prefs.currency, for (final r in await d.query('currencies')) '${r['name']}', if (b != null) boxCurrency(b)};
    if (!mounted) return;
    final n = TextEditingController(text: '${b?['name'] ?? ''}');
    var currency = b == null ? Prefs.currency : boxCurrency(b);
    final wasDefault = b != null && b['_id'] == boxes.first['_id'];
    var isDefault = wasDefault;
    var delete = false;
    final ok = await appDialog(
      context,
      b == null ? 'إضافة صندوق/بنك' : 'تعديل بيانات الصندوق',
      ok: 'حفظ',
      content: StatefulBuilder(
        builder: (c, set) => SizedBox(
          width: 300,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            WField(c: n, hint: 'اسم الصندوق'),
            DropdownButton<String>(
              value: currency,
              isExpanded: true,
              dropdownColor: Colors.white,
              style: const TextStyle(color: Colors.black87, fontSize: 13),
              items: [for (final x in currencies) DropdownMenuItem(value: x, child: Text('عملة الصندوق: $x'))],
              onChanged: (v) => set(() => currency = v!),
            ),
            if (b != null) ...[
              SwitchListTile(
                dense: true,
                title: const Text('تعيين كصندوق افتراضي', style: TextStyle(color: Colors.black87)),
                value: isDefault,
                onChanged: wasDefault ? null : (v) => set(() => isDefault = v),
              ),
              IconButton(
                tooltip: 'حذف الصندوق',
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () {
                  delete = true;
                  Navigator.pop(c, true);
                },
              ),
            ],
          ]),
        ),
      ),
    );
    if (!ok) return;
    if (delete) {
      // only an empty, never used box can go: its history would be orphaned otherwise
      final used = await d.query('moneybox', where: 'boxId = ?', whereArgs: [b!['_id']], limit: 1);
      if (wasDefault || used.isNotEmpty || ((b['total'] as num?) ?? 0) != 0) {
        if (mounted) toast(context, 'لا يمكن حذف الصندوق الافتراضي أو صندوق له حركات');
        return;
      }
      await d.delete('moneyboxes', where: '_id = ?', whereArgs: [b['_id']]);
    } else {
      if (n.text.trim().isEmpty) return;
      // the main currency is stored empty, so renaming it later keeps the box on it
      final row = {'name': n.text.trim(), 'currency': currency == Prefs.currency ? '' : currency};
      if (b == null) {
        await d.insert('moneyboxes', {...row, 'total': 0});
      } else {
        await d.update('moneyboxes', row, where: '_id = ?', whereArgs: [b['_id']]);
        if (isDefault) await Prefs.setI('defaultBox', b['_id'] as int);
      }
    }
    load();
  }

  @override
  Widget build(BuildContext context) {
    final multi = Prefs.b('multiBox', true);
    return AppPage(
      title: 'إعدادات الصناديق والبنوك',
      actions: [if (multi) IconButton(icon: const Icon(Icons.add), onPressed: edit)],
      body: ListView(children: [
        SettingToggle('تفعيل تعدد الصناديق والبنوك', 'لإضافة أكثر من صندوق أو بنك', multi, (v) async {
          await Prefs.setB('multiBox', v);
          setState(() {});
        }),
        if (multi && boxes.isNotEmpty && Prefs.b('sec_maintenance'))
          Container(
            margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: Row(children: [
              const Expanded(child: Text('الصندوق الافتراضي للصيانة', style: TextStyle(color: Colors.black87, fontSize: 13))),
              DropdownButton<int>(
                value: boxes.any((b) => b['_id'] == Prefs.i('maintBox')) ? Prefs.i('maintBox') : boxes.first['_id'] as int,
                dropdownColor: Colors.white,
                style: const TextStyle(color: Colors.black87, fontSize: 12),
                items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
                onChanged: (v) async {
                  await Prefs.setI('maintBox', v!);
                  setState(() {});
                },
              ),
            ]),
          ),
        for (final b in multi ? boxes : boxes.take(1))
          Container(
            margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            decoration: BoxDecoration(color: C.hl, borderRadius: BorderRadius.circular(8)),
            child: ListTile(
              title: Text('${b['name']}${b['_id'] == boxes.first['_id'] ? '  (افتراضي)' : ''}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
              subtitle: Text('العملة: ${boxCurrency(b)}', style: const TextStyle(color: Colors.black54, fontSize: 11)),
              trailing: Text(money(b['total'] as num?), style: const TextStyle(color: Colors.black87)),
              leading: const Icon(Icons.edit, color: Colors.black87),
              onTap: () => edit(b),
            ),
          ),
      ]),
    );
  }
}

class YearCloseScreen extends StatelessWidget {
  const YearCloseScreen({super.key});
  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الإقفال السنوي',
        body: ListView(padding: const EdgeInsets.all(8), children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: const Text('عملية الإقفال السنوي تتمثل بأرشفة كافة البيانات الموجودة في النظام لبدء سنة مالية جديدة مع الاحتفاظ بأرصدة العملاء والموردين وبيانات الأصناف وأسماء الصناديق وأرصدتها. وستُرشف جميع العمليات (الفواتير وكشوفات الحسابات والسندات) ويمكن الرجوع إليها لاحقًا.', style: TextStyle(color: Colors.black87, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          GradBtn('إتمام عملية الإقفال السنوي', height: 42, onTap: () async {
            var a = DateTime(DateTime.now().year), b = DateTime.now();
            String day(DateTime x) => x.toIso8601String().substring(0, 10);
            final ok = await appDialog(context, 'تأكيد عملية الإقفال وأرشفة البيانات ؟',
                content: StatefulBuilder(builder: (c, set) {
                  Widget pick(String label, DateTime value, ValueChanged<DateTime> on) => Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: GradBtn('$label : ${day(value)}', width: double.infinity, onTap: () async {
                          final x = await showDatePicker(context: c, initialDate: value, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                          if (x != null) set(() => on(x));
                        }),
                      );
                  return Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('اختر بداية ونهاية الوقت المراد أرشفة العمليات خلاله', textAlign: TextAlign.center),
                    pick('من', a, (x) => a = x),
                    pick('إلى', b, (x) => b = x),
                  ]);
                }),
                ok: 'متابعة');
            if (!ok) return;
            final d = await Db.get();
            final end = b.add(const Duration(days: 1)).toIso8601String();
            for (final t in ['saleinvoices', 'buyinvoices', 'saleinvoicestrans', 'buyinvoicestrans', 'moneybox', 'expenses', 'clientstrans', 'suppliertrans', 'employeeTrans', 'product_traffic']) {
              await d.update(t, {'isArchived': 1}, where: 'time >= ? AND time < ?', whereArgs: [a.toIso8601String(), end]);
            }
            await d.update('service_orders', {'isArchived': 1}, where: 'paidAt >= ? AND paidAt < ?', whereArgs: [a.toIso8601String(), end]);
            if (context.mounted) toast(context, 'تمت أرشفة البيانات');
          }),
          const SizedBox(height: 8),
          GradBtn('إلغاء أرشفة جميع البيانات', height: 42, onTap: () async {
            if (!await appDialog(context, 'إلغاء الأرشفة', content: const Text('سيتم إلغاء أرشفة كافة البيانات وإظهارها في النظام.', textAlign: TextAlign.center))) return;
            final d = await Db.get();
            for (final t in ['saleinvoices', 'buyinvoices', 'saleinvoicestrans', 'buyinvoicestrans', 'moneybox', 'expenses', 'clientstrans', 'suppliertrans', 'employeeTrans', 'product_traffic', 'service_orders']) {
              await d.update(t, {'isArchived': 0}, where: 'isArchived = 1');
            }
            if (context.mounted) toast(context, 'تم إلغاء الأرشفة');
          }),
        ]),
      );
}
