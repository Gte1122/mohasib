import 'package:shared_preferences/shared_preferences.dart';

/// App settings (shop identity, tax, currency, cashier).
class Prefs {
  static late SharedPreferences _p;
  static Future<void> init() async => _p = await SharedPreferences.getInstance();

  /// Generic accessors used by the settings screens.
  static bool b(String k, [bool d = false]) => _p.getBool('b_$k') ?? d;
  static Future<void> setB(String k, bool v) => _p.setBool('b_$k', v);
  static String s(String k, [String d = '']) => _p.getString('s_$k') ?? d;
  static Future<void> setS(String k, String v) => _p.setString('s_$k', v);
  static int i(String k, [int d = 0]) => _p.getInt('i_$k') ?? d;
  static Future<void> setI(String k, int v) => _p.setInt('i_$k', v);

  static String get shopName => _p.getString('shopName') ?? 'المحاسب المالي';
  static set shopName(String v) => _p.setString('shopName', v);
  static String get shopPhone => _p.getString('shopPhone') ?? '';
  static set shopPhone(String v) => _p.setString('shopPhone', v);
  static String get taxNumber => _p.getString('taxNumber') ?? '';
  static set taxNumber(String v) => _p.setString('taxNumber', v);
  static String get currency => _p.getString('currency') ?? 'ريال';
  static set currency(String v) => _p.setString('currency', v);
  static String get cashier => _p.getString('cashier') ?? '';
  static set cashier(String v) => _p.setString('cashier', v);
  static bool get taxEnabled => _p.getBool('taxEnabled') ?? false;
  static set taxEnabled(bool v) => _p.setBool('taxEnabled', v);
  static double get taxPercent => _p.getDouble('taxPercent') ?? 15;
  static set taxPercent(double v) => _p.setDouble('taxPercent', v);
}
