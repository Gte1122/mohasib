import 'package:flutter/material.dart';
import 'app_assets.dart';
import 'prefs.dart';
import 'ui.dart';

/// The font of the screens. PDF fonts are separate (see PdfFontService).
class AppTheme {
  AppTheme._();

  /// Shown name and family of every font a person can choose for the app.
  static const uiFonts = <(String, String)>[
    ('Almarai', AppAssets.fontAlmarai),
    ('Tajawal', AppAssets.fontTajawal),
    ('Hacen Tunisia', AppAssets.fontHacen),
    ('Noto Sans Arabic', AppAssets.fontNoto),
    ('IBM Plex Sans Arabic', AppAssets.fontIbmPlex),
    ('Expo', AppAssets.fontExpo),
  ];

  /// The chosen family, Almarai when nothing or something unknown is saved.
  static String get uiFamily {
    final saved = Prefs.s('uiFont');
    return uiFonts.any((f) => f.$2 == saved) ? saved : AppAssets.fontAlmarai;
  }
}

/// A row of the system settings that picks the font of the screens.
class UiFontSetting extends StatefulWidget {
  const UiFontSetting({super.key});
  @override
  State<UiFontSetting> createState() => _UiFontSettingState();
}

class _UiFontSettingState extends State<UiFontSetting> {
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('خط التطبيق', style: TextStyle(fontWeight: FontWeight.bold)),
          const Text('يُطبَّق بعد إعادة تشغيل التطبيق', style: TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (name, family) in AppTheme.uiFonts)
              GradBtn(name, height: 34, width: 150, outlined: true, on: AppTheme.uiFamily == family, onTap: () async {
                await Prefs.setS('uiFont', family);
                if (mounted) setState(() {});
              }),
          ]),
        ]),
      );
}
