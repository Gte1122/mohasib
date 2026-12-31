import 'prefs.dart';

/// One renameable word: its key, the label above the field and the built-in value.
typedef NameField = (String key, String label, String def);

const _party = <(String, String, String)>[
  ('for', 'خانة له', 'له'),
  ('on', 'خانة عليه', 'عليه'),
  ('receipt', 'سند القبض', 'سند قبض'),
  ('payment', 'سند الصرف', 'سند صرف'),
  ('balance', 'الرصيد', 'الرصيد'),
];

/// The groups of «تخصيص مسميات النظام», fields in the order they are shown.
final nameGroups = <(String, List<NameField>)>[
  ('العملاء', [('client', 'مفرد', 'عميل'), ('clients', 'جمع', 'عملاء'), for (final f in _party) ('client_${f.$1}', f.$2, f.$3)]),
  ('الموردين', [('supplier', 'مفرد', 'مورد'), ('suppliers', 'جمع', 'موردين'), for (final f in _party) ('supplier_${f.$1}', f.$2, f.$3)]),
  ('الفواتير', [
    ('saleInvoice', 'فاتورة مبيعات', 'فاتورة مبيعات'),
    ('saleInvoices', 'فواتير المبيعات', 'فواتير المبيعات'),
    ('buyInvoice', 'فاتورة مشتريات', 'فاتورة مشتريات'),
    ('buyInvoices', 'فواتير المشتريات', 'فواتير المشتريات'),
  ]),
  ('الأصناف', [('item', 'مفرد', 'صنف'), ('items', 'جمع', 'أصناف'), ('salePrice', 'سعر البيع', 'سعر البيع'), ('buyPrice', 'سعر الشراء', 'سعر الشراء'), ('quantity', 'الكمية', 'الكمية')]),
  ('الصندوق والمصروفات', [('box', 'الصندوق', 'الصندوق'), ('boxIn', 'المبلغ الوارد', 'وارد'), ('boxOut', 'المبلغ الصادر', 'صادر'), ('expenses', 'المصروفات', 'المصروفات'), ('expense', 'مصروف', 'مصروف')]),
  ('الموظفين', [
    ('employee', 'مفرد', 'موظف'),
    ('employees', 'جمع', 'موظفين'),
    ('salary', 'الراتب', 'الراتب'),
    ('employee_balance', 'الرصيد', 'الرصيد'),
    ('employee_for', 'له', 'له'),
    ('employee_on', 'عليه', 'عليه'),
    ('employee_payment', 'سند الصرف', 'سند صرف'),
    ('employee_receipt', 'سند القبض', 'سند قبض'),
  ]),
];

/// The home tiles that follow a renamed word; plural tiles keep their «ال».
String tileName(String tile) {
  const keys = {
    'العملاء': 'clients',
    'الموردين': 'suppliers',
    'الموظفين': 'employees',
    'الصندوق': 'box',
    'المصروفات': 'expenses',
    'فاتورة مبيعات': 'saleInvoice',
    'فاتورة مشتريات': 'buyInvoice',
  };
  final key = keys[tile];
  if (key == null) return rn(tile);
  final custom = Prefs.s('nm_$key');
  if (custom.isEmpty) return tile;
  final article = const {'clients', 'suppliers', 'employees'}.contains(key) && !custom.startsWith('ال');
  return article ? 'ال$custom' : custom;
}

/// The word chosen for [key], or the built-in one.
String term(String key) {
  final def = [for (final g in nameGroups) ...g.$2].firstWhere((f) => f.$1 == key).$3;
  try {
    final v = Prefs.s('nm_$key');
    return v.isEmpty ? def : v;
  } catch (_) {
    return def; // settings not loaded (tests)
  }
}

/// Words that are safe to replace wherever they appear as a whole word. «له», «عليه»
/// and «الرصيد» differ per screen, so those screens ask for them with [term].
const _everywhere = [
  'saleInvoices', 'saleInvoice', 'buyInvoices', 'buyInvoice', 'salePrice', 'buyPrice', 'client', 'clients', 'supplier', 'suppliers', //
  'item', 'items', 'quantity', 'box', 'boxIn', 'boxOut', 'expenses', 'expense', 'employee', 'employees', 'salary', 'client_receipt', 'client_payment',
];

/// [text] with the renamed words in it. [custom] gives the new word of a key, empty when unchanged.
String renameWith(String text, String Function(String key) custom) {
  final words = <String, String>{};
  for (final key in _everywhere) {
    // supplier screens use the supplier's voucher names
    var from = key;
    if (text.contains('مورد') && (key == 'client_receipt' || key == 'client_payment')) from = key.replaceFirst('client', 'supplier');
    final value = custom(from);
    if (value.isEmpty) continue;
    final def = [for (final g in nameGroups) ...g.$2].firstWhere((f) => f.$1 == key).$3;
    words[def] = value;
    if (!def.contains(' ') && !def.startsWith('ال')) words['ال$def'] = value.startsWith('ال') ? value : 'ال$value';
  }
  if (words.isEmpty) return text;
  // longest first, in one pass, so a new word is never renamed again
  final keys = words.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  final pattern = RegExp('(?<![\u0621-\u064A])(${keys.map(RegExp.escape).join('|')})(?![\u0621-\u064A])');
  return text.replaceAllMapped(pattern, (m) => words[m[1]]!);
}

/// [renameWith] the saved words.
String rn(String text) {
  try {
    return renameWith(text, (key) => Prefs.s('nm_$key'));
  } catch (_) {
    return text;
  }
}
