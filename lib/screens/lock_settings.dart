import 'package:flutter/material.dart';

import '../lock.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';

const _sale = 'فواتير المبيعات', _buy = 'فواتير المشتريات';

/// The locks in the order of the screen: key, title, and what «؟» says.
const _locks = <(String, String, String)>[
  ('lockBio', 'تفعيل الدخول للنظام بالبصمة', 'يُفعل هذا الخيار لتسجيل الدخول إلى النظام باستخدام بصمة الجهاز.\nفعّله فقط إذا كنت ترغب في زيادة الأمان ومنع الدخول إلى النظام إلا عبر بصمتك الشخصية.'),
  ('lockSettings', 'شاشة الإعدادات', 'يُفعل هذا الخيار لتقييد الوصول إلى إعدادات النظام.\nفعّله فقط إذا كنت ترغب في منع أي تعديل على الإعدادات إلا بعد المصادقة.'),
  ('lockSaleView', 'عرض $_sale', 'عند التفعيل، يتطلب الوصول لفواتير المبيعات كلمة مرور أو بصمة.'),
  ('lockSaleCreate', 'إنشاء فاتورة مبيعات', 'عند التفعيل، يتطلب إنشاء فاتورة مبيعات جديدة كلمة مرور أو بصمة.'),
  ('lockSaleEdit', 'تعديل $_sale', 'عند التفعيل، يتطلب تعديل أي فاتورة مبيعات كلمة مرور أو بصمة.'),
  ('lockSaleDelete', 'مسح $_sale', 'عند التفعيل، يتطلب حذف فواتير المبيعات كلمة مرور أو بصمة.'),
  ('lockBuyView', 'عرض $_buy', 'عند التفعيل، يتطلب الوصول لفواتير المشتريات كلمة مرور أو بصمة.'),
  ('lockBuyCreate', 'إنشاء فاتورة مشتريات', 'عند التفعيل، يتطلب إنشاء فاتورة مشتريات جديدة كلمة مرور أو بصمة.'),
  ('lockBuyEdit', 'تعديل $_buy', 'عند التفعيل، يتطلب تعديل أي فاتورة مشتريات كلمة مرور أو بصمة.'),
  ('lockBuyDelete', 'مسح $_buy', 'عند التفعيل، يتطلب حذف فواتير المشتريات كلمة مرور أو بصمة.'),
  ('lockClientView', 'عرض العملاء', 'عند التفعيل، يتطلب الوصول لشاشة العملاء كلمة مرور أو بصمة.'),
  ('lockClients', 'إضافة وتعديل العملاء', 'عند التفعيل، يتطلب إضافة أو تعديل بيانات العملاء كلمة مرور أو بصمة.'),
  ('lockClientDelete', 'حذف العملاء', 'عند التفعيل، يتطلب حذف أي عميل كلمة مرور أو بصمة.'),
  ('lockSupplierView', 'عرض الموردين', 'عند التفعيل، يتطلب الوصول لشاشة الموردين كلمة مرور أو بصمة.'),
  ('lockSuppliers', 'إضافة وتعديل الموردين', 'عند التفعيل، يتطلب إضافة أو تعديل بيانات الموردين كلمة مرور أو بصمة.'),
  ('lockSupplierDelete', 'حذف الموردين', 'عند التفعيل، يتطلب حذف أي مورد كلمة مرور أو بصمة.'),
  ('lockVoucherAdd', 'إضافة سندات العملاء والموردين', 'عند التفعيل، يتطلب إنشاء سند لعميل أو مورد كلمة مرور أو بصمة.'),
  ('lockVoucherEdit', 'حذف/تعديل سندات العملاء والموردين', 'عند التفعيل، يتطلب حذف أو تعديل أي سند كلمة مرور أو بصمة.'),
  ('lockEmployeeView', 'عرض الموظفين', 'عند التفعيل، يتطلب الوصول لشاشة الموظفين كلمة مرور أو بصمة.'),
  ('lockEmployees', 'إضافة وتعديل الموظفين', 'عند التفعيل، يتطلب إضافة أو تعديل بيانات الموظفين كلمة مرور أو بصمة.'),
  ('lockEmployeeDelete', 'حذف الموظفين', 'عند التفعيل، يتطلب حذف أي موظف كلمة مرور أو بصمة.'),
  ('lockEmployeeVoucher', 'إنشاء سندات للموظفين', 'عند التفعيل، يتطلب إنشاء سند لموظف كلمة مرور أو بصمة.'),
  ('lockItemView', 'عرض الأصناف', 'عند التفعيل، يتطلب الوصول لشاشة الأصناف كلمة مرور أو بصمة.'),
  ('lockProducts', 'إضافة وتعديل الأصناف', 'عند التفعيل، يتطلب إضافة أو تعديل الأصناف كلمة مرور أو بصمة.'),
  ('lockItemDelete', 'حذف الأصناف', 'عند التفعيل، يتطلب حذف أي صنف كلمة مرور أو بصمة.'),
  ('lockBoxView', 'عرض الصندوق وتقريره', 'عند التفعيل، يتطلب الوصول لشاشة الصندوق وتقريره كلمة مرور أو بصمة.'),
  ('lockExpensesView', 'عرض المصروفات وتقريرها', 'عند التفعيل، يتطلب الوصول لشاشة المصروفات وتقريرها كلمة مرور أو بصمة.'),
  ('lockBoxDelete', 'حذف حركة الصندوق', 'عند التفعيل، يتطلب حذف أي حركة من تقرير الصندوق كلمة مرور أو بصمة.'),
  ('lockExpenseDelete', 'حذف المصروفات/المصروفات موظف', 'عند التفعيل، يتطلب حذف المصروفات أو المصروفات للموظفين كلمة مرور أو بصمة.'),
  ('lockReports', 'الاستعلامات والتقارير', 'عند التفعيل، يتطلب الوصول لشاشة التقارير والاستعلامات كلمة مرور أو بصمة.'),
  ('lockUnassign', 'منع إلغاء تعيين الموظف', 'عند التفعيل، لا يستطيع الموظف إلغاء تعيين حسابه كمستخدم حالي للنظام.\nمفيد عندما تريد تقييد الموظف بصلاحياته فقط ومنعه من التحول لوضع المالك والوصول لشاشات غير مصرح له بها.\nلإلغاء التعيين لاحقاً يتطلب بصمة المالك أو كلمة سره.'),
  ('lockDriveRestore', 'استعادة البيانات من جوجل درايف', 'يُفعل هذا الخيار لحماية عملية استعادة البيانات من Google Drive.\nفعّله فقط إذا كنت ترغب في التأكد من أن الاستعادة لا تتم إلا من قبل المستخدم المصرح له.'),
];

/// «الشاشات والخصائص المراد قفلها».
class LockSettings extends StatefulWidget {
  const LockSettings({super.key});
  @override
  State<LockSettings> createState() => _LockSettingsState();
}

class _LockSettingsState extends State<LockSettings> {
  @override
  void initState() {
    super.initState();
    migrateLocks().then((_) {
      if (mounted) setState(() {});
    });
  }

  Widget card(String title, String help, Widget control, {String? sub}) => Container(
        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        padding: const EdgeInsets.fromLTRB(14, 2, 10, 2),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF11314B), Color(0xFF163957)]),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 13)),
              if (sub != null) Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ),
          IconButton(
            icon: const Icon(Icons.help_outline, color: Colors.white70, size: 18),
            onPressed: () => showDialog(context: context, builder: (_) => BlurDialog(title: title, children: [Text(help, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, height: 1.7))])),
          ),
          control,
        ]),
      );

  Widget onOff(bool value, ValueChanged<bool> onChanged) => Switch(value: value, activeTrackColor: C.blue2, onChanged: onChanged);

  Future<void> choose(String method) async {
    // changing an existing lock takes the current one first
    if (lockMethod.isNotEmpty && !await unlock(context)) return;
    if (!mounted) return;
    if (method == 'pin') {
      final code = TextEditingController();
      final ok = await navyDialog(context, 'تعيين رمز قفل للنظام',
          ok: 'حفظ',
          cancel: 'إلغاء',
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('يرجى تعيين رمز قفل وحفظه لتتمكن من الولوج إلى الشاشات', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 12)),
            const SizedBox(height: 8),
            WField(c: code, hint: 'رمز القفل', number: true, center: true),
          ]));
      if (!ok || !mounted) return;
      if (code.text.trim().length < 4) return blockToast(context, 'الرمز أربعة أرقام على الأقل');
      await Prefs.setS('lockPin', code.text.trim());
      await Prefs.setS('lockMethod', 'pin');
    } else {
      // prove the fingerprint works before anything depends on it
      final before = Prefs.s('lockMethod');
      await Prefs.setS('lockMethod', 'bio');
      if (!mounted || !await unlock(context)) {
        await Prefs.setS('lockMethod', before);
        return;
      }
      if (mounted) toast(context, 'تم تفعيل خيار بصمة الجهاز اختر الشاشات المراد قفلها');
    }
    if (mounted) setState(() {});
  }

  Future<void> setLock(String key, bool on) async {
    if (on && lockMethod.isEmpty) return blockToast(context, 'يرجى اختيار طريقة الإقفال أولاً (كلمة مرور أو بصمة)');
    // switching a lock off proves it is the owner, and so does the start screen either way
    if ((!on || key == 'lockBio') && !await unlock(context)) return;
    // locks switched on without a saved choice keep their method after the last one goes off
    if (Prefs.s('lockMethod').isEmpty) await Prefs.setS('lockMethod', lockMethod);
    await Prefs.setB(key, on);
    if (mounted) setState(() {});
  }

  Widget allow(String key, String title, String help, {bool inverted = false, bool def = false}) => card(
        title,
        help,
        onOff(Prefs.b(key, def) != inverted, (v) async {
          await Prefs.setB(key, v != inverted);
          setState(() {});
        }),
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الشاشات والخصائص المراد قفلها',
        body: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          card(
            'اختر طريقة الإقفال',
            'يُستخدم هذا الخيار لتحديد طريقة إقفال الشاشات اما كلمة مرور أو بصمة الجهاز.\nقم باختيار الطريقة المفضلة إذا كنت تحتاج إقفال شاشات محددة ويمكن قفل أي شاشة بالضغط عليها.',
            PopupMenuButton<String>(
              onSelected: choose,
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: 'bio', checked: lockMethod == 'bio', child: const Text('بصمة الجهاز')),
                CheckedPopupMenuItem(value: 'pin', checked: lockMethod == 'pin', child: const Text('كلمة مرور')),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(20)),
                child: Text(
                    switch (lockMethod) { 'bio' => 'بصمة الجهاز', 'pin' => 'كلمة مرور', _ => 'اختر' },
                    style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            ),
            sub: 'لتعيين طريقة إقفال الشاشات',
          ),
          for (final l in _locks) card(l.$2, l.$3, onOff(Prefs.b(l.$1), (v) => setLock(l.$1, v))),
          allow('blockBuyPriceEdit', 'السماح بتعديل سعر الشراء من فاتورة المشتريات',
              'يُفعل هذا الخيار للسماح بتعديل سعر الشراء من داخل فاتورة المشتريات.\nأوقفه إذا كنت ترغب في تثبيت سعر الشراء الأصلي ومنع تغييره أثناء إدخال الفواتير.',
              inverted: true),
          allow('showProfit', 'إظهار مبلغ الربح عند عملية البيع', 'يُفعل هذا الخيار لإظهار مبلغ الربح أثناء عملية البيع.\nفعّله فقط إذا كنت ترغب في معرفة الربح الفوري لكل عملية بيع دون الحاجة لعرض التقارير.'),
          allow('blockDiscount', 'السماح بالخصومات عند عملية البيع', 'يُفعل هذا الخيار للسماح بإضافة خصومات أثناء البيع.\nأوقفه إذا كنت ترغب في تثبيت الأسعار ومنع الخصم على الفواتير.', inverted: true),
          allow('allowEditPrice', 'السماح بتعديل سعر الصنف عند عملية البيع',
              'يُفعل هذا الخيار للسماح بتعديل سعر الصنف أثناء عملية البيع.\nفعّله فقط إذا كنت ترغب في تمكين المستخدم من تغيير سعر البيع مباشرة من شاشة الفاتورة.',
              def: true),
          // not in the original list, kept so it can still be switched
          allow('autoSalePrice', 'تحديث سعر البيع تلقائياً من فاتورة المشتريات', 'تعديل أسعار البيع للصنف تلقائياً عند التعديل على سعر الصنف من فاتورة المشتريات.'),
        ]),
      );
}
