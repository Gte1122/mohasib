import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/sections.dart';

void main() {
  test('one section at a time', () {
    final saved = <String, bool>{};
    bool isOn(String k) => saved[k] ?? false;
    expect(activeSection(isOn), isNull);
    saved.addAll(sectionChange('maintenance', true));
    expect(activeSection(isOn), 'maintenance');
    saved.addAll(sectionChange('rental', true));
    expect(activeSection(isOn), 'rental');
    expect(isOn('sec_maintenance'), isFalse);
    saved.addAll(sectionChange('rental', false));
    expect(activeSection(isOn), isNull);
  });

  test('late days count whole days only', () {
    final due = DateTime(2026, 12, 20);
    expect(lateDays(due, DateTime(2026, 12, 19, 23)), 0);
    expect(lateDays(due, DateTime(2026, 12, 20, 23)), 0);
    expect(lateDays(due, DateTime(2026, 12, 23, 1)), 3);
  });
}
