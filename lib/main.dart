import 'sound_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'app_assets.dart';
import 'db.dart';
import 'floating_calculator.dart';
import 'main_currency.dart';
import 'lock.dart';
import 'prefs.dart';
import 'screen_on.dart';
import 'screens/home_screen.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Prefs.init();
  await Db.get();
  await adoptMainBoxCurrency();
  await initializeDateFormatting('ar');
  await initializeDateFormatting('en');
  if (kDebugMode) {
    AppAssetCheck.missing().then((m) {
      if (m.isNotEmpty) debugPrint('Missing assets: $m');
    });
  }
  SoundService.warmUp(); // not awaited: the app must not wait for audio
  runApp(const MohasibApp());
  if (Prefs.b('keepAwake')) keepScreenOn(true);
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
        theme: appTheme(),
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(boldText: true, textScaler: TextScaler.linear(mq.textScaler.scale(1) * 1.06)),
            child: Stack(children: [RepaintBoundary(child: child!), const FloatingCalculator()]),
          );
        },
        home: const LockGate(child: HomeScreen()),
      );
}
