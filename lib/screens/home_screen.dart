import 'package:flutter/material.dart';
import '../alerts.dart';
import 'import_screen.dart';
import '../db.dart';
import '../lock.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'alerts_screen.dart';
import 'backup_screen.dart';
import 'attendance_screen.dart';
import 'box_settings.dart';
import 'boxes_screen.dart';
import 'company_screen.dart';
import 'employees_screen.dart';
import 'expenses_screen.dart';
import 'invoice_screen.dart';
import 'invoices_list.dart';
import 'parties_screen.dart';
import 'printer_panel.dart';
import 'reports_screen.dart';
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
    const tileLocks = {'الإعدادات': 'lockSettings', 'الاستعلامات والتقارير': 'lockReports'};
    final tiles = <(String, IconData, Color, Widget)>[
      ('فاتورة مبيعات', Icons.receipt_long, const Color(0xFF3F7CD8), const InvoiceScreen(kind: Kind.sale)),
      ('فاتورة مشتريات', Icons.shopping_basket, const Color(0xFFE08A2E), const InvoiceScreen(kind: Kind.buy)),
      ('المخزن', Icons.storefront, const Color(0xFFC0563B), const WarehouseScreen()),
      ('العملاء', Icons.groups, const Color(0xFF333F50), const PartiesScreen(kind: Kind.sale)),
      ('الموردين', Icons.local_shipping, const Color(0xFFD9534F), const PartiesScreen(kind: Kind.buy)),
      ('حركة الشركة', Icons.trending_up, const Color(0xFFF0A020), const CompanyScreen()),
      ('الصندوق', Icons.lock, const Color(0xFF6B6B7B), const BoxesScreen()),
      ('المصروفات', Icons.request_quote, const Color(0xFF5BA55B), const ExpensesScreen()),
      ('الموظفين', Icons.badge, const Color(0xFF2F5D8C), const EmployeesScreen()),
      ('الاستعلامات والتقارير', Icons.bar_chart, const Color(0xFF2E9D6B), const ReportsScreen()),
      ('الإعدادات', Icons.tune, Colors.black87, const SettingsScreen()),
      ('تخزين واستعادة البيانات', Icons.cloud_sync, const Color(0xFF3FA0E8), const BackupScreen()),
    ];

    final drawerItems = <(String, IconData, VoidCallback)>[
      ('عرض فواتير المبيعات', Icons.receipt_long, () => locked('lockSaleView', const InvoicesList(kind: Kind.sale))),
      ('عرض فواتير المشتريات', Icons.receipt, () => locked('lockBuyView', const InvoicesList(kind: Kind.buy))),
      if (Prefs.b('sec_attendance')) ('الحضور والانصراف', Icons.how_to_reg, () => go(const AttendanceScreen())),
      ('أسعار الصرف', Icons.currency_exchange, () => go(const RatesScreen())),
      ('طلبات الشراء', Icons.shopping_cart_checkout, () => go(const PurchaseOrdersScreen())),
      ('اضافة مردود مبيعات', Icons.assignment_return, () => go(const InvoiceScreen(kind: Kind.sale, isReturn: true))),
      ('اضافة مردود مشتريات', Icons.undo, () => go(const InvoiceScreen(kind: Kind.buy, isReturn: true))),
      ('تقرير بتعاملات الصندوق', Icons.attach_money, () => go(const BoxesScreen())),
      ('عرض مردود فواتير البيع', Icons.inventory, () => locked('lockSaleView', const InvoicesList(kind: Kind.sale, returnsOnly: true))),
      ('عرض مردود فواتير الشراء', Icons.inventory_outlined, () => locked('lockBuyView', const InvoicesList(kind: Kind.buy, returnsOnly: true))),
      ('استيراد الأصناف من اكسل', Icons.import_export, () => go(const ImportProductsScreen())),
      ('تواصل معنا', Icons.phone, () => info(context, 'للتواصل مع مطوّر التطبيق الأصلي استخدم قنواته الرسمية.')),
      ('تفعيل التطبيق', Icons.vpn_key, () => info(context, 'هذه النسخة المعاد بناؤها لا تحتاج إلى تفعيل.')),
      ('شرح التطبيق', Icons.play_circle_outline, () => info(context, 'سيُضاف شرح مصوّر لاحقًا.')),
      ('سياسة الخصوصية', Icons.policy, () => info(context, 'جميع البيانات تُحفظ على جهازك فقط ولا تُرسل إلى أي خادم.')),
      ('تسجيل الخروج', Icons.logout, () => info(context, 'لا يوجد تسجيل دخول في هذه النسخة.')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('الرئيسية'),
        leading: Builder(builder: (c) => IconButton(icon: const Icon(Icons.menu), onPressed: () => Scaffold.of(c).openDrawer())),
        actions: [AlertBell(key: bell)],
      ),
      drawer: Drawer(
        backgroundColor: Colors.white,
        child: SafeArea(
          child: ListView(children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: Text('حساب تجريبي', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold))),
            ),
            const Divider(height: 1, color: Colors.black26),
            Builder(builder: (_) => Prefs.b('ratesInDrawer') ? const DrawerRates() : const SizedBox.shrink()),
            for (final d in drawerItems)
              ListTile(
                dense: true,
                leading: Icon(d.$2, color: Colors.black87, size: 20),
                title: Text(d.$1, style: const TextStyle(color: Colors.black87, fontSize: 13)),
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
            padding: const EdgeInsets.all(8),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: .95,
            children: [
              for (final t in tiles)
                InkWell(
                  onTap: () => locked(tileLocks[t.$1] ?? '', t.$4),
                  borderRadius: BorderRadius.circular(6),
                  child: Ink(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      t.$1 == 'الصندوق' ? const SafeIcon() : Icon(t.$2, size: 46, color: t.$3),
                      const SizedBox(height: 10),
                      Text(t.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 12)),
                    ]),
                  ),
                ),
            ],
          ),
        ),
        PrinterPanel(allow: () => guard(context, 'lockSettings')),
      ]),
      floatingActionButton: const VoucherFab(),
    );
  }
}

/// The home tile of «الصندوق»: a small safe.
class SafeIcon extends StatelessWidget {
  const SafeIcon({super.key});
  @override
  Widget build(BuildContext context) => const CustomPaint(size: Size(46, 46), painter: _SafePainter());
}

class _SafePainter extends CustomPainter {
  const _SafePainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 46);
    Paint fill(int c) => Paint()..color = Color(c);
    RRect box(double l, double t, double w, double h) => RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), const Radius.circular(3));
    canvas.drawRect(const Rect.fromLTWH(8, 39, 6, 5), fill(0xFF4A5560));
    canvas.drawRect(const Rect.fromLTWH(32, 39, 6, 5), fill(0xFF4A5560));
    canvas.drawRRect(box(3, 4, 40, 36), fill(0xFF78848F));
    canvas.drawRRect(box(8, 9, 30, 26), fill(0xFFAEB8C2));
    canvas.drawCircle(const Offset(21, 22), 7, fill(0xFF4A5560));
    canvas.drawCircle(const Offset(21, 22), 3, fill(0xFFE5E9ED));
    canvas.drawRRect(box(31, 17, 3, 10), fill(0xFF4A5560));
  }

  @override
  bool shouldRepaint(_SafePainter old) => false;
}
