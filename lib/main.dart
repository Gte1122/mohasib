import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'db.dart';
import 'prefs.dart';
import 'screens/boxes_screen.dart';
import 'screens/employees_screen.dart';
import 'screens/expenses_screen.dart';
import 'screens/invoice_screen.dart';
import 'screens/invoices_list.dart';
import 'screens/parties_screen.dart';
import 'screens/products_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_screen.dart';
import 'services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.init();
  await Db.get();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  runApp(const MohasibApp());
}

class MohasibApp extends StatelessWidget {
  const MohasibApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'المحاسب المالي',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: const Color(0xFF1E6F5C),
        ),
        home: const HomeScreen(),
      );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final tiles = <(String, IconData, Widget)>[
      ('بيع', Icons.point_of_sale, const InvoiceScreen(kind: Kind.sale)),
      ('شراء', Icons.shopping_cart, const InvoiceScreen(kind: Kind.buy)),
      ('مردود مبيعات', Icons.assignment_return, const InvoiceScreen(kind: Kind.sale, isReturn: true)),
      ('مردود مشتريات', Icons.undo, const InvoiceScreen(kind: Kind.buy, isReturn: true)),
      ('فواتير المبيعات', Icons.receipt_long, const InvoicesList(kind: Kind.sale)),
      ('فواتير المشتريات', Icons.receipt, const InvoicesList(kind: Kind.buy)),
      ('الأصناف والمخزون', Icons.inventory_2, const ProductsScreen()),
      ('العملاء', Icons.people, const PartiesScreen(kind: Kind.sale)),
      ('الموردين', Icons.local_shipping, const PartiesScreen(kind: Kind.buy)),
      ('الصناديق', Icons.account_balance_wallet, const BoxesScreen()),
      ('المصروفات', Icons.money_off, const ExpensesScreen()),
      ('الموظفين', Icons.badge, const EmployeesScreen()),
      ('التقارير', Icons.bar_chart, const ReportsScreen()),
      ('الإعدادات', Icons.settings, const SettingsScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('المحاسب المالي')),
      body: GridView.count(
        crossAxisCount: 3,
        padding: const EdgeInsets.all(12),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: [
          for (final t in tiles)
            InkWell(
              onTap: () => go(t.$3),
              borderRadius: BorderRadius.circular(16),
              child: Ink(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(t.$2, size: 34),
                  const SizedBox(height: 8),
                  Text(t.$1, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
