import 'package:flutter/material.dart';

import '../notify.dart';
import '../prefs.dart';
import '../sections.dart';
import '../ui.dart';
import '../widgets.dart';

/// «إرسال الإشعارات برسائل نصية»: which operations send a notice, and the text added under each.
class NotifySettings extends StatefulWidget {
  const NotifySettings({super.key});
  @override
  State<NotifySettings> createState() => _NotifySettingsState();
}

class _NotifySettingsState extends State<NotifySettings> {
  Widget toggle(String key, String title, String sub, bool def) => SystemCard.toggle(title, sub, Prefs.b(key, def), (v) async {
        await Prefs.setB(key, v);
        setState(() {});
      });

  /// The «إضغط لتخصيص» button shows once any switch of its group is on.
  Widget custom(List<(String, bool)> keys, String group, String button, String heading, String example) => keys.any((k) => Prefs.b(k.$1, k.$2))
      ? Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
          child: GradBtn(button, height: 40, width: double.infinity, onTap: () => editText(group, heading, example)),
        )
      : const SizedBox();

  Future<void> editText(String group, String heading, String example) async {
    final text = TextEditingController(text: Prefs.s('nText$group'));
    var image = Prefs.b('nImg$group');
    var size = Prefs.s('nSize$group', 'A4');
    final ok = await navyDialog(context, 'اكتب نص الرسالة التي ستظهر أسفل بيانات $heading',
        ok: 'حفظ',
        cancel: 'إلغاء',
        content: StatefulBuilder(
          builder: (c, set) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            WField(c: text, lines: 2, hint: example, dense: false),
            // the long explanation opens from «؟» only
            if (group != 'Employee')
            Row(children: [
              Expanded(child: Text('إرسال صورة الإشعار بالواتساب؟', style: const TextStyle(color: Colors.white, fontSize: 13))),
              IconButton(
                icon: const Icon(Icons.help_outline, color: Colors.white70, size: 18),
                onPressed: () => showDialog(context: c, builder: (_) => const BlurDialog(title: 'إرسال صورة الإشعار بالواتساب؟', children: [Text(imageHelp, style: TextStyle(color: Colors.white, height: 1.7))])),
              ),
              Switch(value: image, activeTrackColor: C.blue2, onChanged: (v) => set(() => image = v)),
            ]),
            if (image && group != 'Employee') ...[
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('اختر مقاس صورة الإشعار:', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 12))),
              Row(children: [
                for (final s in const [('A4', 'A4'), ('80', '80 مم'), ('58', '58 مم')])
                  Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn(s.$2, height: 36, outlined: true, on: size == s.$1, onTap: () => set(() => size = s.$1)))),
              ]),
              const Text('تُفتح قائمة المشاركة لاختيار المحادثة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.amber, fontSize: 11)),
            ],
          ]),
        ));
    if (!ok) return;
    await Prefs.setS('nText$group', text.text.trim());
    await Prefs.setB('nImg$group', image);
    await Prefs.setS('nSize$group', size);
    if (mounted) toast(context, 'تم الحفظ');
  }

  static const imageHelp = '🚀 الميزة: عند تفعيل هذا الخيار، سيتم إرسال الفاتورة أو السند كصورة احترافية مباشرة لمحادثة العميل على الواتساب، مع دمج نص الإشعار المخصص أسفل الصورة تلقائياً.\n'
      '📏 تخصيص الحجم: يمكنك اختيار شكل الصورة بما يتناسب مع عملك، سواءً كانت مقاس (A4) للفواتير الرسمية، أو مقاسات الطابعة الحرارية (58mm) و (80mm) لتبدو كإيصال دفع صغير.\n'
      '✅ شرط الإرسال الناجح: لفتح محادثة العميل مباشرة، يجب أن يبدأ رقم هاتف العميل/المورد برمز الدولة (967) بأحد الشكلين:\n'
      '1. الرقم مباشرة مع المفتاح: 967776078540\n'
      '2. أو مع الأصفار: 00967776078540';

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إرسال الإشعارات برسائل نصية',
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          Container(
            margin: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFF143552), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
            child: const Text(
              'يمكن إرسال إشعارات للعملاء والموردين برسالة نصية sms او عبر الواتس اب عند كل عملية وتتمثل الرسالة بإجمالي الفاتورة/السند والرصيد الحالي على العميل أو الرصيد الحالي للمورد',
              style: TextStyle(color: Colors.white, fontSize: 12, height: 1.6),
            ),
          ),
          toggle('nItems', 'تضمين بيانات الأصناف في الإشعار', 'لإضافة اسماء الأصناف في الإشعار عند إرسال الفاتورة كرسالة نصية', false),
          toggle('nSaleCash', 'إشعارات بفواتير المبيعات النقدية', 'لإرسال إشعار للعميل بفاتورة البيع النقدية', true),
          toggle('nSaleCredit', 'إشعارات بفواتير المبيعات الآجلة', 'لإرسال إشعار للعميل بفاتورة البيع الآجلة', true),
          toggle('nSaleInstall', 'إشعارات بفواتير مبيعات التقسيط', 'لإرسال إشعار للعميل بفاتورة البيع بالتقسيط', true),
          custom(const [('nSaleCash', true), ('nSaleCredit', true), ('nSaleInstall', true)], 'Sale', 'إضغط لتخصيص نص إشعار فواتير المبيعات', 'فاتورة المبيعات', 'مثال: تم إصدار فاتورة جديدة،\nشكرًا لتعاملكم معنا'),
          toggle('nBuyCash', 'إشعارات بفواتير المشتريات النقدية', 'لإرسال إشعار للمورد بفاتورة الشراء النقدية', true),
          toggle('nBuyCredit', 'إشعارات بفواتير المشتريات الآجلة', 'لإرسال إشعار للمورد بفاتورة الشراء الآجلة', true),
          custom(const [('nBuyCash', true), ('nBuyCredit', true)], 'Buy', 'إضغط لتخصيص نص إشعار فواتير المشتريات', 'فاتورة المشتريات', 'مثال: تم تسجيل فاتورة المشتريات\nالخاصة بكم، شكرًا لتعاونكم معنا'),
          toggle('nClientVoucher', 'إرسال إشعارات بسندات العملاء', 'لإرسال إشعار للعميل عند عمل سند قبض أو سند صرف', true),
          custom(const [('nClientVoucher', true)], 'Client', 'إضغط لتخصيص نص إشعار سندات العملاء', 'سندات العملاء', 'مثال: تم تسجيل سند مالي\nخاص بكم، شكرًا لتعاملكم معنا'),
          toggle('nSupplierVoucher', 'إرسال إشعارات بسندات الموردين', 'لإرسال إشعار للمورد عند عمل سند قبض أو صرف', true),
          custom(const [('nSupplierVoucher', true)], 'Supplier', 'إضغط لتخصيص نص إشعار سندات الموردين', 'سندات الموردين', 'مثال: تم تسجيل سند مالي\nخاص بكم، شكرًا لتعاونكم معنا'),
          toggle('nEmployee', 'إرسال إشعارات بسحبيات الموظف', 'لإرسال إشعار للموظف عند عملية سحب مبلغ', false),
          custom(const [('nEmployee', false)], 'Employee', 'إضغط لتخصيص نص إشعار سحبيات الموظف', 'سحبيات الموظف', 'مثال: تم تسجيل سحب مبلغ\nمن حسابكم'),
          // only with the maintenance section
          if (activeSection(Prefs.b) == 'maintenance') toggle('nMaintDone', 'إرسال إشعارات عند انتهاء الصيانة', 'لإرسال إشعار للعميل عند تغيير حالة الصيانة إلى منتهي', false),
          if (activeSection(Prefs.b) == 'maintenance' && Prefs.b('nMaintDone'))
            Padding(padding: const EdgeInsets.fromLTRB(6, 8, 6, 0), child: GradBtn('إضغط لاختيار نص رسالة الانتهاء من الصيانة', height: 40, width: double.infinity, onTap: editDoneText)),
        ]),
      );

  Future<void> editDoneText() async {
    final c = TextEditingController(text: Prefs.s('maintDoneText', serviceDoneText));
    if (await navyDialog(context, 'نص رسالة الانتهاء من الصيانة', ok: 'حفظ', content: WField(c: c, lines: 4))) {
      await Prefs.setS('maintDoneText', c.text.trim().isEmpty ? serviceDoneText : c.text.trim());
    }
  }
}
