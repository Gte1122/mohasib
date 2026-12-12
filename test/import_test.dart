import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/import_logic.dart';

void main() {
  final saved = <Map<String, Object?>>[
    {'_id': 1, 'name': 'أ', 'barcode': '100'},
    {'_id': 2, 'name': 'ب', 'barcode': '200'},
  ];
  ImportItem item(String n, String b) => ImportItem({'name': n, 'barcode': b});

  test('finds duplicates by name, barcode and inside the file', () {
    final items = [item('أ', ''), item('ج', '200'), item('د', '300'), item('د', ''), item('أ', '200')];
    markDuplicates(items, saved);
    expect([for (final i in items) i.action], ['skip', 'skip', 'add', 'skip', 'skip']);
    expect(items[0].canUpdate, true);
    expect(items[3].canUpdate, false); // only clashes with an earlier row
    expect(items[4].canUpdate, false); // matches two saved products
  });

  test('a renamed item must be unique and a product updated once', () {
    final items = [item('أ', ''), item('أ', '')];
    markDuplicates(items, saved);
    items[0].action = 'edit';
    expect(checkChoices(items, saved), isNotNull);
    items[0].name = 'أ 2';
    expect(checkChoices(items, saved), isNull);
    items[0].action = items[1].action = 'replace';
    expect(checkChoices(items, saved), isNotNull);
  });
}
