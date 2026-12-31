import 'companies_screen.dart';
import 'package:flutter/material.dart';
import 'account_transfer.dart';
import 'package:flutter/services.dart';
import '../alerts.dart';
import 'import_screen.dart';
import '../db.dart';
import '../lock.dart';
import '../names.dart';
import '../prefs.dart';
import '../sections.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'alerts_screen.dart';
import 'backup_screen.dart';
import 'attendance_screen.dart';
import 'box_settings.dart';
import 'boxes_screen.dart';
import 'home_icons.dart';
import 'company_screen.dart';
import 'employees_screen.dart';
import 'expenses_screen.dart';
import 'invoice_screen.dart';
import 'purchase_orders_screen.dart';
import 'invoices_list.dart';
import 'parties_screen.dart';
import 'printer_panel.dart';
import 'reports_screen.dart';
import 'service_screens.dart';
import 'settings_screen.dart';
import 'voucher_dialog.dart';
import 'warehouse_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final bell = GlobalKey<AlertBellState>();

  @override
  void initState() {
    super.initState();
    expiryNotice();
    scheduleExpiryNotices();
  }

  /// "تنبيه قرب انتهاء الأصناف": once a day, when the setting is on.
  Future<void> expiryNotice() async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (!Prefs.b('showExpiry') || !Prefs.b('expiryNotify') || Prefs.s('expiryNoticeDay') == today) return;
    final n = (await loadAlerts()).where((a) => a.kind == AlertKind.expiry).length;
    if (n == 0 || !mounted) return;
    await Prefs.setS('expiryNoticeDay', today);
    if (mounted) toast(context, '$n من الأصناف قارب على الانتهاء أو انتهى');
  }

  @override
  Widget build(BuildContext context) {
    // the data behind the alerts may have changed on the screen we come back from
    Future<void> go(Widget w) async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
      bell.currentState?.load();
      scheduleExpiryNotices();
      if (mounted) setState(() {}); // settings may have changed the menu
    }
    Future<void> locked(String key, Widget w) async {
      if (await guard(context, key) && mounted) await go(w);
    }
    const tileLocks = {
      'الإعدادات': 'lockSettings', 'التقارير': 'lockReports', 'فاتورة مبيعات': 'lockSaleCreate', 'فاتورة مشتريات': 'lockBuyCreate', //
      'العملاء': 'lockClientView', 'الموردين': 'lockSupplierView', 'الموظفين': 'lockEmployeeView', 'المخزن': 'lockItemView', //
      'الصندوق': 'lockBoxView', 'المصروفات': 'lockExpensesView',
    };
    const tilePerms = {
      'فاتورة مبيعات': 'إنشاء فاتورة مبيعات', 'فاتورة مشتريات': 'إنشاء فاتورة مشتريات', 'المخزن': 'عرض الأصناف',
      'العملاء': 'عرض العملاء', 'الموردين': 'عرض الموردين', 'حركة الشركة': 'عرض التقارير', 'الصندوق': 'عرض الصندوق',
      'المصروفات': 'عرض المصروفات', 'الموظفين': 'عرض الموظفين', 'تخزين البيانات': 'استعادة البيانات من درايف',
    };
    // an active section takes the place of the employees tile
    final section = activeSection(Prefs.b);
    // right to left, row by row
    final tiles = <(String, Widget)>[
      const ('فاتورة مبيعات', InvoiceScreen(kind: Kind.sale)),
      const ('فاتورة مشتريات', InvoiceScreen(kind: Kind.buy)),
      const ('المخزن', WarehouseScreen()),
      const ('العملاء', PartiesHub(kind: Kind.sale)),
      const ('الموردين', PartiesHub(kind: Kind.buy)),
      const ('حركة الشركة', CompanyScreen()),
      const ('الصندوق', BoxesScreen()),
      const ('المصروفات', ExpensesScreen()),
      if (section == null)
        const ('الموظفين', EmployeesScreen())
      else
        (serviceSections[section]!, ServiceScreen(key: ValueKey(section), kind: section, title: serviceSections[section]!)),
      const ('التقارير', ReportsScreen()),
      const ('الإعدادات', SettingsScreen()),
      const ('تخزين البيانات', BackupScreen()),
    ];

    final drawerItems = <(String, IconData, VoidCallback)>[
      ('فواتير المبيعات', Icons.point_of_sale, () => locked('lockSaleView', const InvoicesList(kind: Kind.sale))),
      ('فواتير المشتريات', Icons.shopping_cart, () => locked('lockBuyView', const InvoicesList(kind: Kind.buy))),
      if (Prefs.b('sec_attendance')) ('الحضور والانصراف', Icons.how_to_reg, () => go(const AttendanceScreen())),
      ('طلبات الشراء', Icons.assignment, () => go(const PurchaseOrdersScreen())),
      ('تحويل بين الحسابات', Icons.swap_horiz, () async {
        if (await guard(context, 'lockClients')) go(const AccountTransferScreen());
      }),
      ('اضافة مردود مبيعات', Icons.redo, () async {
        if (await allowed(context, 'إنشاء فاتورة مبيعات') && context.mounted) locked('lockSaleCreate', const InvoiceScreen(kind: Kind.sale, isReturn: true));
      }),
      ('اضافة مردود مشتريات', Icons.reply, () async {
        if (await allowed(context, 'إنشاء فاتورة مشتريات') && context.mounted) locked('lockBuyCreate', const InvoiceScreen(kind: Kind.buy, isReturn: true));
      }),
      ('مردود فواتير البيع', Icons.receipt_long, () => locked('lockSaleView', const InvoicesList(kind: Kind.sale, returnsOnly: true))),
      ('مردود فواتير الشراء', Icons.receipt, () => locked('lockBuyView', const InvoicesList(kind: Kind.buy, returnsOnly: true))),
      ('أسعار الصرف', Icons.currency_exchange, () => go(const RatesScreen())),
      ('استيراد الأصناف من اكسل', Icons.upload_file, () async {
        if (await allowed(context, 'إضافة / تعديل الأصناف')) go(const ImportProductsScreen());
      }),
      ('خروج', Icons.logout, () => SystemNavigator.pop()),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('الرئيسية'),
        leading: Builder(builder: (c) => IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(c).openDrawer())),
        actions: [AlertBell(key: bell)],
      ),
      drawer: Drawer(
        backgroundColor: C.card,
        child: SafeArea(
          child: ListView(children: [
            ListTile(
              onTap: () async {
                if (await allowed(context, 'عرض الإعدادات') && context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => const CompaniesScreen()));
              },
              leading: const CircleAvatar(backgroundColor: Colors.white12, child: Icon(Icons.person, color: Colors.white)),
              title: Text(Prefs.companies[Prefs.company] ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              subtitle: const CurrentUser(),
            ),
            const Divider(height: 1, color: Colors.white24),
            Builder(builder: (_) => Prefs.b('ratesInDrawer') ? const DrawerRates() : const SizedBox.shrink()),
            for (final d in drawerItems)
              ListTile(
                dense: true,
                leading: Icon(d.$2, color: const Color(0xFF29B6F6), size: 20),
                title: Text(rn(d.$1), style: const TextStyle(color: Colors.white, fontSize: 13)),
                onTap: () {
                  Navigator.pop(context);
                  d.$3();
                },
              ),
          ]),
        ),
      ),
      body: Column(children: [
        Expanded(
          child: GridView.count(
            crossAxisCount: 3,
            padding: const EdgeInsets.all(12),
            mainAxisSpacing: 13,
            crossAxisSpacing: 14,
            childAspectRatio: 1.08,
            children: [
              for (final t in tiles)
                Material(
                  color: Colors.transparent,
                  child: Ink(
                    decoration: vSurface(),
                    child: Stack(children: [
                      Positioned.fill(
                        child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () async {
                        final perm = tilePerms[t.$1];
                        if (perm != null && !await allowed(context, perm)) return;
                        locked(tileLocks[t.$1] ?? '', t.$2);
                      },
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        TileIcon(t.$1, size: 58),
                        const SizedBox(height: 8),
                        Text(tileName(t.$1), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                      ),
                      const TopSheen(),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        PrinterPanel(allow: () => guard(context, 'lockSettings')),
      ]),
      floatingActionButton: const VoucherFab(),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat, // the right side in Arabic
    );
  }
}

/// The current user in the side menu; a tap signs the employee out with their code.
class CurrentUser extends StatefulWidget {
  const CurrentUser({super.key});
  @override
  State<CurrentUser> createState() => _CurrentUserState();
}

class _CurrentUserState extends State<CurrentUser> {
  Future<void> signOut() async {
    final id = Prefs.i('currentEmp', 0);
    if (id == 0) return;
    final r = await (await Db.get()).query('employee', where: '_id = ?', whereArgs: [id]);
    if (!mounted) return;
    final code = TextEditingController();
    if (r.isNotEmpty) {
      if (!await navyDialog(context, 'إلغاء تعيين ${r.first['name']}', content: WField(c: code, hint: 'رمز الموظف', number: true, center: true))) return;
      if (!mounted) return;
      if (code.text.trim() != '${r.first['empCode']}') return blockToast(context, 'رمز الموظف غير صحيح');
    }
    if (Prefs.b('lockUnassign') && (!mounted || !await unlock(context))) return;
    await Prefs.setI('currentEmp', 0);
    await Prefs.setS('currentEmpName', '');
    Prefs.cashier = '';
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final name = Prefs.s('currentEmpName');
    return InkWell(onTap: signOut, child: Text('المُستخدم: ${name.isEmpty ? 'ضيف' : name}', style: const TextStyle(color: Colors.white70, fontSize: 12)));
  }
}
