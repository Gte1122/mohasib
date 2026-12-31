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
  if (key == null) return tile;
  final custom = Prefs.s('nm_$key');
  if (custom.isEmpty) return tile;
  final article = const {'clients', 'suppliers', 'employees'}.contains(key) && !custom.startsWith('ال');
  return article ? 'ال$custom' : custom;
}
