import 'package:flutter/material.dart';
import '../alerts.dart';
import '../ui.dart';
import '../widgets.dart';
import 'stock_alerts.dart';
import 'reports_screen.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<Alert>? rows;

  Future<void> load() async {
    final r = await loadAlerts();
    if (mounted) setState(() => rows = r);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  static const icons = {
    AlertKind.stock: (Icons.inventory_2, Colors.orange),
    AlertKind.expiry: (Icons.event_busy, Colors.red),
    AlertKind.installment: (Icons.payments, Colors.red),
    AlertKind.debt: (Icons.person_off, Colors.deepOrange),
    AlertKind.maintenance: (Icons.build, C.blue),
  };

  Future<void> open(AlertKind k) async {
    final target = switch (k) { AlertKind.stock => const StockAlertsScreen(tab: 1), AlertKind.installment => const LateInstallments(), _ => null };
    if (target == null) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => target));
    load();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'الإشعارات',
        body: rows == null
            ? const Center(child: CircularProgressIndicator())
            : rows!.isEmpty
                ? const Center(child: Text('لا توجد إشعارات'))
                : ListView.builder(
                    itemCount: rows!.length,
                    itemBuilder: (_, i) {
                      final a = rows![i];
                      return Container(
                        margin: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: ListTile(
                          dense: true,
                          leading: Icon(icons[a.kind]!.$1, color: icons[a.kind]!.$2),
                          title: Text(a.title, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                          subtitle: Text(a.detail, style: const TextStyle(color: Colors.black54, fontSize: 11)),
                          onTap: () => open(a.kind),
                        ),
                      );
                    },
                  ),
      );
}

/// The bell with the number of waiting alerts; recounts after the list is closed.
class AlertBell extends StatefulWidget {
  const AlertBell({super.key});
  @override
  State<AlertBell> createState() => AlertBellState();
}

class AlertBellState extends State<AlertBell> {
  int count = 0;

  Future<void> load() async {
    final n = (await loadAlerts()).where((a) => a.kind == AlertKind.stock || a.kind == AlertKind.expiry).length;
    if (mounted) setState(() => count = n);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'تنبيهات المخزون',
        icon: Badge(isLabelVisible: count > 0, backgroundColor: Colors.red, label: Text(count > 99 ? '+99' : '$count'), child: const Icon(Icons.notifications)),
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const StockAlertsScreen()));
          load();
        },
      );
}
