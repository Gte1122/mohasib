import 'package:flutter/material.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';

/// «إعدادات البيع والشراء»: dark cards, a (؟) help dialog on every row, saved as they change.
class SaleBuySettings extends StatefulWidget {
  const SaleBuySettings({super.key});
  @override
  State<SaleBuySettings> createState() => _SaleBuySettingsState();
}

class _SaleBuySettingsState extends State<SaleBuySettings> {
  // key, title, subtitle, default, help
  static const _rows = <(String, String, String, bool, String)>[
    ('repeatItems', 'تكرار الصنف في الفاتورة', 'لتكرار الصنف في الفاتورة في حال وجوده مسبقا',
        false, 'عند التفعيل: إضافة صنف موجود في الفاتورة تضيفه في سطر جديد. عند الإيقاف: تزيد كمية السطر الموجود.'),
    ('blockOutOfStock', 'منع البيع عند نفاد الكمية', 'منع إضافة الصنف إلى فاتورة المبيعات عند نفاد الكمية',
        false, 'عند التفعيل لا يمكن إضافة صنف رصيده صفر أو أقل إلى فاتورة المبيعات، ولا تتجاوز الكمية المباعة رصيد المخزن.'),
    ('lowStockAlert', 'تنبيه الحد الأدنى للمخزون', 'إشعار عند وصول الكمية للحد الأدنى بعد البيع أو الإخراج من المخزن',
        false, 'يظهر إشعار عندما تصل كمية الصنف بعد البيع أو الإخراج من المخزن إلى الحد الأدنى المحدد أو أقل منه.'),
    ('bonus', 'الكميات المجانية (البونص)', 'السماح ببيع وشراء الكميات المجانية للأصناف',
        true, 'يسمح بإضافة كمية مجانية (بونص) للصنف عند البيع والشراء دون احتسابها في السعر.'),
    ('showLastPrice', 'عرض آخر سعر بيع للعميل', 'لعرض آخر سعر بيع للصنف في شاشة إنشاء فاتورة مبيعات',
        false, 'عند اختيار عميل يظهر آخر سعر بيع فيه الصنف لهذا العميل ليسهل تسعيره بنفس السعر.'),
    ('quickSale', 'تفعيل البيع السريع', 'لإضافة خيار البيع النقدي السريع في فاتورة المبيعات',
        true, 'يظهر زر «بيع سريع» الذي يحفظ الفاتورة نقدا مباشرة دون فتح نافذة الدفع.'),
    ('splitScreen', 'تقسيم شاشة الفاتورة', 'لتقسيم شاشة الفاتورة عند الوضع الأفقي للجهاز',
        true, 'عند تدوير الجهاز أفقيا تُعرض الأصناف على جانب وملخص الفاتورة على الجانب الآخر، ويمكن فتح أكثر من شاشة فاتورة والتبديل بينها.'),
  ];
  static const _rowsB = <(String, String, String, bool, String)>[
    ('priceByQty', 'السعر حسب الكمية في فاتورة المبيعات', 'تحديد الكمية تلقائياً بإدخال السعر المحسوب',
        false, 'عند كتابة سعر إجمالي للسطر تُحسب الكمية تلقائيا بقسمة السعر على سعر الوحدة.'),
    ('extScanner', 'استخدام قارئ باركود خارجي', 'للعمل بواسطة قارئ باركود لفحص الأصناف',
        false, 'عند التفعيل يبقى مؤشر الكتابة في حقل البحث ليستقبل قراءة القارئ الخارجي مباشرة، وتُضاف الأصناف عند قراءة الباركود.'),
    ('showTotalTop', 'إظهار إجمالي الفاتورة أعلى الشاشة', 'لعرض الإجمالي في شاشة فاتورة المبيعات فوق رقم الفاتورة',
        false, 'يظهر إجمالي الفاتورة في أعلى الشاشة فوق شريط رقم الفاتورة ليبقى مرئيا أثناء الإضافة.'),
    ('showTotalTopKeys', 'إظهار مربع الإجمالي أعلى لوحة المفاتيح', 'لعرض مربع الإجمالي في شاشة الفاتورة عند البحث عن صنف',
        false, 'عند فتح لوحة المفاتيح للبحث عن صنف يظهر مربع الإجمالي فوقها.'),
    ('noLowStockAlert', 'منع التنبيه بنفاد كمية الصنف', 'لمنع ظهور التنبيه عند نفاد كمية الصنف في فاتورة المبيعات',
        false, 'يمنع ظهور رسالة التنبيه عند إضافة صنف نفدت كميته إلى فاتورة المبيعات.'),
    ('noSwipeDelete', 'منع حذف الصنف بالسحب', 'لمنع حذف الصنف عن طريق السحب داخل الفواتير والعمليات المخزنية',
        false, 'يمنع حذف السطر بالسحب، ويبقى الحذف بزر (−) عند الكمية 1.'),
    ('miniTotal', 'تصغير مربع الإجمالي بشاشة الفاتورة', 'لتقليل عرض العناصر داخل مربع إتمام الفاتورة',
        false, 'يعرض مربع الإجمالي مصغرا (الإجمالي وزر الإتمام فقط) ويمكن توسيعه بالسهم.'),
    ('printLastSale', 'طباعة آخر فاتورة مبيعات', 'لعرض زر لطباعة آخر فاتورة مبيعات من شاشة المبيعات',
        false, 'يظهر زر في شاشة المبيعات لإعادة طباعة آخر فاتورة مبيعات محفوظة.'),
    ('avgCost', 'حساب متوسط سعر الشراء للصنف', 'لحساب متوسط سعر الشراء عند تعديل سعر صنف في فاتورة المشتريات',
        true, 'عند تعديل سعر الشراء في فاتورة مشتريات يُحسب سعر الشراء كمتوسط مرجح بين الرصيد الحالي والكمية الجديدة.'),
  ];
  static const _modes = ['حسب آخر اختيار', 'نقدا', 'آجل', 'تقسيط'];

  void help(String title, String text) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
          content: Text(text, style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5)),
        ),
      );

  Widget card(Widget child) => Container(
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white12)),
        child: child,
      );

  Widget label(String title, String sub, String helpText) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            InkWell(onTap: () => help(title, helpText), child: const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.help_outline, size: 18, color: Colors.white60))),
            Flexible(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700))),
          ]),
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 12))),
        ]),
      );

  Widget toggle((String, String, String, bool, String) r) => card(Row(children: [
        Switch(
          value: Prefs.b(r.$1, r.$4),
          onChanged: (v) async {
            await Prefs.setB(r.$1, v);
            setState(() {});
          },
        ),
        const SizedBox(width: 8),
        label(r.$2, r.$3, r.$5),
      ]));

  Widget minStock() => card(Row(children: [
        SizedBox(
          width: 84,
          child: TextField(
            controller: _min,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.black87),
            decoration: InputDecoration(isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none)),
            onChanged: (v) {
              final n = int.tryParse(v);
              if (n != null && n >= 0) Prefs.setI('lowStockMin', n);
            },
          ),
        ),
        const SizedBox(width: 8),
        label('الحد الأدنى للتنبيه', 'بالوحدة الأولى (الكبرى) لكل الأصناف', 'عندما تصل كمية أي صنف بعد البيع إلى هذا الرقم أو أقل يظهر التنبيه.'),
      ]));

  Widget modePick() => card(Row(children: [
        SizedBox(
          width: 150,
          child: PillDrop(
            value: _modes[_modeIdx],
            items: _modes,
            onChanged: (v) async {
              await Prefs.setS('saleMode', v);
              setState(() {});
            },
          ),
        ),
        const SizedBox(width: 8),
        label('طريقة البيع الافتراضية', 'لتعيين طريقة البيع المفضلة', 'تحدد الطريقة المحددة مسبقا في نافذة الدفع: نقدا أو آجل أو تقسيط، أو آخر طريقة استخدمتها.'),
      ]));

  late final _min = TextEditingController(text: '${Prefs.i('lowStockMin', 5)}');
  int get _modeIdx => _modes.contains(Prefs.s('saleMode')) ? _modes.indexOf(Prefs.s('saleMode')) : 0;

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إعدادات البيع والشراء',
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          for (final r in _rows) ...[
            toggle(r),
            if (r.$1 == 'lowStockAlert' && Prefs.b('lowStockAlert')) minStock(),
          ],
          modePick(),
          for (final r in _rowsB) toggle(r),
        ]),
      );
}
