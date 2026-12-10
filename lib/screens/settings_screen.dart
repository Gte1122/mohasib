import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../db.dart';
import '../prefs.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final shop = TextEditingController(text: Prefs.shopName);
  final phone = TextEditingController(text: Prefs.shopPhone);
  final taxNo = TextEditingController(text: Prefs.taxNumber);
  final currency = TextEditingController(text: Prefs.currency);
  final cashier = TextEditingController(text: Prefs.cashier);
  final taxPct = TextEditingController(text: Prefs.taxPercent.toString());
  bool taxOn = Prefs.taxEnabled;

  void save() {
    Prefs.shopName = shop.text.trim();
    Prefs.shopPhone = phone.text.trim();
    Prefs.taxNumber = taxNo.text.trim();
    Prefs.currency = currency.text.trim();
    Prefs.cashier = cashier.text.trim();
    Prefs.taxEnabled = taxOn;
    Prefs.taxPercent = num0(taxPct.text);
    toast(context, 'تم حفظ الإعدادات');
  }

  Future<void> backup() async {
    final path = await Db.filePath();
    await Share.shareXFiles([XFile(path)], subject: 'نسخة احتياطية - المحاسب المالي');
  }

  Future<void> restore() async {
    if (!await confirm(context, 'سيتم استبدال جميع البيانات الحالية بالنسخة المختارة. متابعة؟')) return;
    final r = await FilePicker.platform.pickFiles();
    final src = r?.files.single.path;
    if (src == null) return;
    await Db.close();
    await File(src).copy(await Db.filePath());
    await Db.get();
    if (mounted) toast(context, 'تم استعادة البيانات بنجاح');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الإعدادات')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          field(shop, 'اسم المنشأة'),
          field(phone, 'هاتف المنشأة'),
          field(taxNo, 'الرقم الضريبي'),
          field(currency, 'العملة'),
          field(cashier, 'المستخدم الحالي (يظهر في الفواتير)'),
          SwitchListTile(title: const Text('تفعيل الضريبة على الفواتير'), value: taxOn, onChanged: (v) => setState(() => taxOn = v)),
          if (taxOn) field(taxPct, 'نسبة الضريبة %', number: true),
          FilledButton(onPressed: save, child: const Text('حفظ')),
          const Divider(height: 32),
          const Text('تخزين واستعادة البيانات', style: TextStyle(fontWeight: FontWeight.bold)),
          ListTile(leading: const Icon(Icons.backup), title: const Text('أخذ نسخة احتياطية ومشاركتها'), onTap: backup),
          ListTile(leading: const Icon(Icons.restore), title: const Text('استعادة نسخة احتياطية'), onTap: restore),
        ]),
      );
}
