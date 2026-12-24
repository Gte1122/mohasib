import 'package:shared_preferences/shared_preferences.dart';

/// App settings (shop identity, tax, currency, cashier).
class Prefs {
  static late SharedPreferences _p;
  static Future<void> init() async => _p = await SharedPreferences.getInstance();

  /// The active company; empty for the first one.
  static String get company => _p.getString('company') ?? '';
  static Future<void> setCompany(String id) => _p.setString('company', id);
  static String _k(String k) => company.isEmpty ? k : '$company:$k';

  /// id to name, the first company included.
  static Map<String, String> get companies => {
        '': _p.getString('shopName') ?? 'المحاسب المالي',
        for (final e in _p.getStringList('companies') ?? const <String>[]) e.substring(0, e.indexOf('|')): e.substring(e.indexOf('|') + 1),
      };
  static Future<void> _saveCompanies(Map<String, String> m) => _p.setStringList('companies', [for (final e in m.entries) if (e.key.isNotEmpty) '${e.key}|${e.value}']);
  static Future<void> nameCompany(String id, String name) async {
    await _saveCompanies(companies..[id] = name);
    await _p.setString(id.isEmpty ? 'shopName' : '$id:shopName', name);
  }

  static Future<void> removeCompany(String id) async {
    for (final k in _p.getKeys().where((k) => k.startsWith('$id:')).toList()) {
      await _p.remove(k);
    }
    await _saveCompanies(companies..remove(id));
  }

  /// The settings of the active company, to travel inside its backup file.
  static Map<String, Object> export() => {
        for (final k in _p.getKeys())
          if (company.isEmpty ? !k.contains(':') && k != 'company' && k != 'companies' : k.startsWith('$company:'))
            (company.isEmpty ? k : k.substring(company.length + 1)): _p.get(k)!,
      };
  static Future<void> restore(Map<String, Object?> values) async {
    for (final e in values.entries) {
      final k = _k(e.key), v = e.value;
      if (v is bool) await _p.setBool(k, v);
      if (v is int) await _p.setInt(k, v);
      if (v is double) await _p.setDouble(k, v);
      if (v is String) await _p.setString(k, v);
      if (v is List) await _p.setStringList(k, v.cast<String>());
    }
  }

  /// Generic accessors used by the settings screens.
  static bool b(String k, [bool d = false]) => _p.getBool(_k('b_$k')) ?? d;
  static Future<void> setB(String k, bool v) => _p.setBool(_k('b_$k'), v);
  static String s(String k, [String d = '']) => _p.getString(_k('s_$k')) ?? d;
  static Future<void> setS(String k, String v) => _p.setString(_k('s_$k'), v);
  static int i(String k, [int d = 0]) => _p.getInt(_k('i_$k')) ?? d;
  static Future<void> setI(String k, int v) => _p.setInt(_k('i_$k'), v);

  static String get shopName => _p.getString(_k('shopName')) ?? 'المحاسب المالي';
  static set shopName(String v) => _p.setString(_k('shopName'), v);
  static String get shopPhone => _p.getString(_k('shopPhone')) ?? '';
  static set shopPhone(String v) => _p.setString(_k('shopPhone'), v);
  static String get taxNumber => _p.getString(_k('taxNumber')) ?? '';
  static set taxNumber(String v) => _p.setString(_k('taxNumber'), v);
  static String get currency => _p.getString(_k('currency')) ?? 'ريال';
  static set currency(String v) => _p.setString(_k('currency'), v);
  static String get cashier => _p.getString(_k('cashier')) ?? '';
  static set cashier(String v) => _p.setString(_k('cashier'), v);
  static bool get taxEnabled => _p.getBool(_k('taxEnabled')) ?? false;
  static set taxEnabled(bool v) => _p.setBool(_k('taxEnabled'), v);
  static double get taxPercent => _p.getDouble(_k('taxPercent')) ?? 15;
  static set taxPercent(double v) => _p.setDouble(_k('taxPercent'), v);
}
