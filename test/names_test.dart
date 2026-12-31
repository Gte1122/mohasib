import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/names.dart';

void main() {
  test('every field has its own key', () {
    final keys = [for (final g in nameGroups) for (final f in g.$2) f.$1];
    expect(keys.toSet().length, keys.length);
  });

  test('renames whole words only', () {
    String custom(String k) => const {'client': 'زبون', 'clients': 'زبائن'}[k] ?? '';
    expect(renameWith('العملاء', custom), 'الزبائن');
    expect(renameWith('كشف حساب العميل', custom), 'كشف حساب الزبون');
    expect(renameWith('إضافة عميل', custom), 'إضافة زبون');
    expect(renameWith('العملة', custom), 'العملة');
  });
}
