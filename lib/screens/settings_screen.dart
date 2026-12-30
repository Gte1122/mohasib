import 'report_format.dart';
import 'boxes_screen.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import '../sound_service.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../db.dart';
import '../lock.dart';
import '../notify.dart';
import '../prefs.dart';
import '../screen_on.dart';
import '../floating_calculator.dart';
import '../sections.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'barcode_settings.dart';
import 'sale_buy_settings.dart';
import 'box_settings.dart';
import 'service_screens.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final items = <(String, Widget?)>[
      ('إعدادات الفواتير', const InvoiceSettings()),
      ('إعدادات الأصناف', const ProductSettings()),
      ('إعدادات البيع والشراء', const SaleBuySettings()),
      ('إعدادات الطباعة', const PrintSettings()),
      ('إعدادات توليد الباركود', const BarcodeSettings()),
      ('إعدادات النظام', const SystemSettings()),
      ('إعدادات الضريبة', const TaxSettings()),
      ('ترقيم السندات والفواتير', const NumberingSettings()),
      ('تنسيق التقارير', const ReportFormatScreen()),
      ('إرسال الإشعارات النصية', const NotifySettings()),
      ('إعدادات الصناديق', const BoxSettings()),
      ('تعديل مسميات النظام', null),
      ('إدارة الأمان والصلاحيات', const LockSettings()),
      ('تغيير عملات الأصناف', const CurrencySettings()),
      ('تفضيلات الطباعة', const ThermalSettings()),
      ('الإقفال السنوي', const YearCloseScreen()),
    ];
    return AppPage(
      title: 'الإعدادات',
      body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        for (final i in items) SettingNav(i.$1, () => i.$2 == null ? toast(context, 'هذه الشاشة لم تُنفّذ بعد، أرسل فيديو لها') : go(i.$2!)),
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
        decoration: BoxDecoration(color: C.card, border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(18)),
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
          const Text('إضافة شعار الشركة', style: TextStyle(color: Colors.white, fontSize: 13)),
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
            value: Prefs.s('pdfAction', 'open'),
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
        ('autoPrintSale', 'طباعة فواتير البيع تلقائيًا', 'لطباعة الفواتير بعد عملية البيع تلقائيًا', true),
        ('autoPrintBuy', 'طباعة فواتير الشراء تلقائيًا', 'لطباعة الفواتير بعد عملية الشراء تلقائيًا', true),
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

class SystemSettings extends StatefulWidget {
  const SystemSettings({super.key});
  @override
  State<SystemSettings> createState() => _SystemSettingsState();
}

class _SystemSettingsState extends State<SystemSettings> {
  final dec = TextEditingController(text: '${Prefs.i('decimals', 2)}');

  // the calculator button can be closed while this screen is open
  void _calcChanged() => setState(() {});

  @override
  void initState() {
    super.initState();
    calcSetting.addListener(_calcChanged);
  }

  @override
  void dispose() {
    calcSetting.removeListener(_calcChanged);
    super.dispose();
  }

  /// A switch card that saves under [key].
  Widget pref(String title, String sub, String key, {bool initial = false, Future<void> Function(bool v)? then}) =>
      SystemCard.toggle(title, sub, Prefs.b(key, initial), (v) async {
        await Prefs.setB(key, v);
        await then?.call(v);
        setState(() {});
      });

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات النظام',
        body: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
          pref('إبقاء الشاشة قيد التشغيل', 'لمنع إنطفاء الشاشة عند استخدام النظام', 'keepAwake', then: keepScreenOn),
          SystemCard.toggle('أصوات التنبيه للعمليات', 'تشغيل صوت عند تنفيذ العمليات داخل التطبيق', !SoundService.muted, (v) async {
            await SoundService.setMuted(!v);
            setState(() {});
          }),
          pref('صوت اكتمال النسخ الاحتياطي', 'تشغيل صوت عند انتهاء النسخ أو الاستعادة', 'backupSound', initial: true),
          pref('زر الحاسبة العائم', 'إظهار زر حاسبة عائم فوق جميع الشاشات', 'calcFloat', then: (_) async => calcSetting.value++),
          pref('الحضور والانصراف للموظفين', 'إظهار شاشة تسجيل حضور وانصراف الموظفين', 'sec_attendance'),
          SystemCard(
            'حجم نص الجداول',
            'لتكبير النصوص داخل الجداول حسب حجم الشاشة',
            GradBtn(tableTextSizes[tableTextSize].$1, width: 76, height: 38, onTap: () async {
              await Prefs.setI('tableText', (tableTextSize + 1) % tableTextSizes.length);
              setState(() {});
            }),
          ),
          SystemCard(
            'عدد الأرقام العشرية بعد الفاصلة',
            'ادخل عدد الأرقام التي تظهر بعد الفاصلة في المبالغ',
            SizedBox(
              width: 72,
              child: TextField(
                controller: dec,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.black87),
                decoration: InputDecoration(isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
                // saved as it is typed, the screen has no save button
                onChanged: (v) {
                  final n = int.tryParse(v);
                  if (n != null) Prefs.setI('decimals', n.clamp(0, 6).toInt());
                },
              ),
            ),
          ),
          for (final s in const [
            ('maintenance', 'قسم الصيانة', 'لتفعيل خاصية الصيانة وتقريرها'),
            ('programming', 'قسم البرمجة', 'لتفعيل خاصية البرمجة في شاشة الصيانة'),
            ('rental', 'قسم التأجير', 'لتفعيل خاصية التأجير وتقريره'),
            ('tailoring', 'قسم الخياطة', 'لتفعيل خاصية الخياطة وتقريرها'),
          ])
            // programming belongs to the maintenance screen, so it shows only with it
            if (s.$1 != 'programming' || activeSection(Prefs.b) == 'maintenance')
              SystemCard.toggle(s.$2, s.$3, s.$1 == 'programming' ? Prefs.b('sec_programming') : activeSection(Prefs.b) == s.$1, (v) async {
                final change = s.$1 == 'programming' ? {'sec_programming': v} : sectionChange(s.$1, v);
                for (final e in change.entries) {
                  await Prefs.setB(e.key, e.value);
                }
                setState(() {});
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

  Widget mark(String title, String help) => IconButton(
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.help_outline, color: Colors.white70, size: 18),
      onPressed: () => showDialog(context: context, builder: (_) => BlurDialog(title: title, children: [Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.6))])));

  Widget card(Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
        child: child,
      );

  Widget option(String title, String sub, String help, bool value, Future<void> Function(bool) set) => card(Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Flexible(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))), mark(title, help)]),
            Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
        Switch(
            value: value,
            activeTrackColor: C.blue2,
            onChanged: (v) async {
              await set(v);
              if (mounted) setState(() {});
            }),
      ]));

  Widget input(String title, String help, TextEditingController c, void Function(String) save) => card(Row(children: [
        Text(title, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        mark(title, help),
        const Spacer(),
        SizedBox(width: 150, child: WField(c: c, center: true, number: true, onChanged: save)),
      ]));

  Future<void> applyToProducts() async {
    if (!await appDialog(context, 'تعديل ضريبة الأصناف', content: Text('سيتم تعديل ضريبة كافة الأصناف إلى ${Prefs.taxPercent}%', textAlign: TextAlign.center))) return;
    final d = await Db.get();
    await d.update('products', {'isTaxed': 1, 'buyTaxed': 1, 'taxValue': Prefs.taxPercent});
    if (mounted) toast(context, 'تم تعديل الضريبة');
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات الضريبة',
        body: ListView(children: [
          option('تفعيل الضريبة على الفواتير', 'لإضافة قيمة الضريبة المضافة في فواتير المبيعات والمشتريات',
              'يظهر في فاتورة المبيعات خيار «عادية» أو «ضريبية»، وتحسب الضريبة على فواتير المشتريات بالنسبة المحددة أدناه. عند إيقافه لا تضاف ضريبة لأي فاتورة.', Prefs.taxEnabled, (v) async {
            Prefs.taxEnabled = v;
            if (v) await applyToProducts();
          }),
          if (Prefs.taxEnabled) ...[
            option('السعر شامل الضريبة', 'تضاف الضريبة إلى سعر الصنف عند إضافته للفاتورة',
                'عند التفعيل تضاف الضريبة إلى سعر الصنف نفسه عند إدخاله للفاتورة، فسعر 100 بضريبة 15% يظهر 115. وعند الإيقاف يبقى السعر كما هو وتحسب الضريبة فوقه في الإجمالي.', Prefs.b('taxIncluded'), (v) => Prefs.setB('taxIncluded', v)),
            option('طباعة بنود الضريبة للصنف بالفواتير', 'السعر بدون ضريبة وقيمتها والمجموع لكل صنف',
                'يضاف أسفل الفاتورة المطبوعة جدول يبين لكل صنف قيمته قبل الضريبة، ومبلغ الضريبة، والمجموع بعدها.', Prefs.b('taxLines'), (v) => Prefs.setB('taxLines', v)),
            option('طباعة QR code في الفاتورة', 'رمز الفاتورة الإلكترونية في فواتير المبيعات',
                'يطبع رمز يحوي اسم المنشأة والرقم الضريبي ووقت الفاتورة وإجماليها وقيمة الضريبة، في فواتير المبيعات التي عليها ضريبة.', Prefs.b('taxQr'), (v) => Prefs.setB('taxQr', v)),
            option('إصدار فواتير مبيعات ضريبية', 'تبدأ فاتورة المبيعات «ضريبية» بدلا من «عادية»',
                'عند الإيقاف تبدأ كل فاتورة مبيعات عادية، ولا تصير ضريبية إلا باختيارك من أعلى الفاتورة. وعند التفعيل تبدأ بعنوان «فاتورة ضريبية». فعله إذا كانت المنشأة مسجلة في ضريبة القيمة المضافة. لا يؤثر على المشتريات.', Prefs.b('taxInvoiceDefault'), (v) => Prefs.setB('taxInvoiceDefault', v)),
            input('الرقم الضريبي', 'رقم تسجيل المنشأة لدى الجهة الضريبية، ويظهر في رأس الفواتير المطبوعة وداخل رمز QR.', no, (v) => Prefs.taxNumber = v.trim()),
            input('نسبة الضريبة %', 'النسبة المئوية لضريبة القيمة المضافة التي تحسب على الفواتير.', pct, (v) => Prefs.taxPercent = num0(v).toDouble()),
            Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: GradBtn('تعديل الضريبة لكافة الأصناف', height: 42, onTap: applyToProducts)),
          ],
        ]),
      );
}

class NumberingSettings extends StatefulWidget {
  const NumberingSettings({super.key});
  @override
  State<NumberingSettings> createState() => _NumberingSettingsState();
}

class _NumberingSettingsState extends State<NumberingSettings> {
  late final c = {for (final k in ['clientVoucher', 'supplierVoucher', 'buyStart', 'saleStart']) k: TextEditingController(text: money(Prefs.i(k, k.endsWith('Voucher') ? 1 : 9999)))};

  static OutlineInputBorder ring(Color color) => OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: color, width: 2));

  Widget number(String key, String title, String help) => Container(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
        child: Row(children: [
          Text(title, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.help_outline, color: Colors.white70, size: 18),
              onPressed: () => showDialog(context: context, builder: (_) => BlurDialog(title: title, children: [Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))]))),
          const Spacer(),
          SizedBox(
            width: 150,
            child: TextField(
              controller: c[key],
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold),
              decoration: InputDecoration(isDense: true, filled: true, fillColor: C.field, contentPadding: const EdgeInsets.symmetric(vertical: 8), enabledBorder: ring(Colors.transparent), focusedBorder: ring(C.blue2)),
              onChanged: (v) {
                final n = int.tryParse(v.replaceAll(',', ''));
                if (n != null) Prefs.setI(key, n);
              },
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات ترقيم السندات والفواتير',
        body: ListView(children: [
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
            child: SwitchListTile(
              value: Prefs.b('autoVoucher'),
              activeTrackColor: C.blue2,
              title: const Text('ترقيم سندات القبض والصرف تلقائيًا', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
              subtitle: const Text('لزيادة أرقام السندات للعملاء والموردين بشكل تلقائي بعد كل عملية', style: TextStyle(color: Colors.white70, fontSize: 11)),
              onChanged: (v) async {
                await Prefs.setB('autoVoucher', v);
                setState(() {});
              },
            ),
          ),
          if (Prefs.b('autoVoucher')) ...[
            number('clientVoucher', 'رقم سند العميل', 'رقم أول سند للعملاء، وتزيد السندات التالية عليه تلقائيًا.'),
            number('supplierVoucher', 'رقم سند المورد', 'رقم أول سند للموردين، وتزيد السندات التالية عليه تلقائيًا.'),
          ],
          number('buyStart', 'رقم فاتورة المشتريات', 'آخر رقم فاتورة مشتريات، والفاتورة التالية تزيد عليه.'),
          number('saleStart', 'رقم فاتورة المبيعات', 'آخر رقم فاتورة مبيعات، والفاتورة التالية تزيد عليه.'),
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
          ('nSaleCash', 'إشعارات بفواتير المبيعات النقدية', 'لإرسال إشعار للعميل بفاتورة البيع النقدي', true),
          ('nSaleCredit', 'إشعارات بفواتير المبيعات الآجلة', 'لإرسال إشعار للعميل بفاتورة البيع الآجل', true),
          ('nBuyCash', 'إشعارات بفواتير المشتريات النقدية', 'لإرسال إشعار للمورد بفاتورة الشراء النقدي', true),
          ('nBuyCredit', 'إشعارات بفواتير المشتريات الآجلة', 'لإرسال إشعار للمورد بفاتورة الشراء الآجل', true),
          ('nClientVoucher', 'إرسال إشعارات بسندات العملاء', 'لإرسال إشعار للعميل عند عمل سند القبض أو السلفة', true),
          ('nSupplierVoucher', 'إرسال إشعارات بسندات الموردين', 'لإرسال إشعار للمورد عند عمل سند قبض أو صرف', true),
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
            final cur = await activeCurrencies();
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
