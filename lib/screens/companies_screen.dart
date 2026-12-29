import 'package:flutter/material.dart';
import '../db.dart';
import '../lock.dart';
import '../floating_calculator.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';
import 'home_screen.dart';

/// Separate businesses on one phone: each has its own database and settings.
class CompaniesScreen extends StatefulWidget {
  const CompaniesScreen({super.key});
  @override
  State<CompaniesScreen> createState() => _CompaniesScreenState();
}

class _CompaniesScreenState extends State<CompaniesScreen> {
  Future<String?> askName(String title, [String initial = '']) async {
    final t = TextEditingController(text: initial);
    final ok = await navyDialog(context, title, content: WField(c: t, center: true, autofocus: true, hint: 'اسم المنشأة'), ok: 'حفظ', cancel: 'إلغاء');
    final v = t.text.trim();
    return ok && v.isNotEmpty ? v : null;
  }

  Future<void> switchTo(String id) async {
    if (id == Prefs.company) return;
    if (!await navyDialog(context, 'تبديل المنشأة', content: Text('الانتقال إلى ${Prefs.companies[id]}؟', textAlign: TextAlign.center), ok: 'متابعة', cancel: 'إلغاء')) return;
    await Db.close();
    await Prefs.setCompany(id);
    calcSetting.value++; // each company has its own settings
    await Db.get();
    if (!mounted) return;
    // a fresh start: no screen keeps data of the previous company
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LockGate(child: HomeScreen())), (_) => false);
  }

  Future<void> add() async {
    final name = await askName('منشأة جديدة');
    if (name == null) return;
    final id = '${DateTime.now().millisecondsSinceEpoch}';
    await Prefs.nameCompany(id, name);
    if (mounted) setState(() {});
  }

  Future<void> rename(String id) async {
    final name = await askName('تعديل اسم المنشأة', Prefs.companies[id] ?? '');
    if (name == null) return;
    await Prefs.nameCompany(id, name);
    if (!mounted) return;
    setState(() {});
    toast(context, 'تم تعديل اسم المنشأة إلى $name');
  }

  Future<void> remove(String id) async {
    if (id == Prefs.company || id.isEmpty) return fail(context, 'لا يمكن حذف المنشأة النشطة أو الرئيسية');
    if (!await navyDialog(context, 'حذف المنشأة', content: Text('سيتم حذف كل بيانات ${Prefs.companies[id]} نهائيًا', textAlign: TextAlign.center), ok: 'حذف', cancel: 'إلغاء')) return;
    await Db.deleteCompany(id);
    await Prefs.removeCompany(id);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'إدارة المنشآت',
        fab: FloatingActionButton.extended(backgroundColor: C.blue2, onPressed: add, icon: const Icon(Icons.add_business, color: Colors.white), label: const Text('منشأة جديدة', style: TextStyle(color: Colors.white))),
        body: ListView(padding: const EdgeInsets.all(10), children: [
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('لكل منشأة بياناتها وإعداداتها ومستخدموها وعملاؤها. اضغط على منشأة للانتقال إليها، وعلى القلم لتعديل اسمها، واضغط مطولًا لحذف منشأة غير نشطة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12)),
          ),
          for (final e in Prefs.companies.entries)
            Card(
              color: C.card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                onTap: () => switchTo(e.key),
                onLongPress: () => remove(e.key),
                leading: Icon(e.key == Prefs.company ? Icons.check_circle : Icons.circle_outlined, color: e.key == Prefs.company ? C.green : Colors.white54),
                title: Text(e.value, style: const TextStyle(color: Colors.white)),
                subtitle: e.key == Prefs.company ? const Text('النشطة', style: TextStyle(color: C.green, fontSize: 12)) : null,
                trailing: IconButton(icon: const Icon(Icons.edit, color: Colors.white), onPressed: () => rename(e.key)),
              ),
            ),
        ]),
      );
}
