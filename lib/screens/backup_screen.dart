import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../db.dart';
import '../ui.dart';
import '../widgets.dart';

class BackupScreen extends StatelessWidget {
  const BackupScreen({super.key});

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تخزين واستعادة البيانات',
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              const Icon(Icons.cloud_sync, size: 90, color: Color(0xFF3FA0E8)),
              const SizedBox(height: 8),
              const Text('البيانات محفوظة على جهازك. خذ نسخة احتياطية واحفظها في مكان آمن (واتساب، Drive، البريد).', textAlign: TextAlign.center, style: TextStyle(color: Colors.black87, fontSize: 12)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: GradBtn('أخذ نسخة احتياطية ومشاركتها', height: 42, icon: Icons.backup, onTap: () async {
                  await Share.shareXFiles([XFile(await Db.filePath())], subject: 'نسخة احتياطية - المحاسب المالي');
                }),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: GradBtn('استعادة نسخة احتياطية', height: 42, icon: Icons.restore, red: true, onTap: () async {
                  if (!await appDialog(context, 'استعادة البيانات', content: const Text('سيتم استبدال جميع البيانات الحالية بالنسخة المختارة. متابعة؟', textAlign: TextAlign.center))) return;
                  final r = await FilePicker.platform.pickFiles();
                  final src = r?.files.single.path;
                  if (src == null) return;
                  await Db.close();
                  await File(src).copy(await Db.filePath());
                  await Db.get();
                  if (context.mounted) toast(context, 'تم استعادة البيانات بنجاح');
                }),
              ),
            ]),
          ),
        ]),
      );
}
