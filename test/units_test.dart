import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/prefs.dart';
import 'package:mohasib/screens/reports_screen.dart';
import 'package:mohasib/services.dart';
import 'package:mohasib/xlsx.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('unitsOf lists the default unit and the sized larger ones', () {
    expect(unitsOf({'unit': 'حبه', 'unit2': 'كرتون', 'unit2Qty': 12, 'unit3': 'كيلو', 'unit3Qty': 0}), [('حبه', 1.0), ('كرتون', 12.0)]);
    expect(unitsOf({'unit': null}), [('', 1.0)]);
  });

  test('a line in a larger unit counts its base quantity', () {
    final l = Line(name: 'x', qty: 2, price: 1200, unit: 'كرتون', factor: 12);
    expect(l.total, 2400);
    expect(l.baseQty, 24);
  });

  test('units listed from the largest down are fractions of the first', () {
    final p = {'unit': 'a', 'unit2': 'b', 'unit2Qty': 4, 'unit3': 'c', 'unit3Qty': 10, 'unitDesc': 1, 'defUnit': 3};
    expect(unitsOf(p), [('a', 1.0), ('b', 0.25), ('c', 0.025)]);
    expect(defaultUnit(p), ('c', 0.025));
    expect(snap(1 - 40 * 0.025), 0);
  });

  test('the excel export can be read back by the importer', () {
    final rows = [['الصنف', 'الكمية', 'الباركود'], ['a & <b>', '2.5', '007']];
    expect(readXlsx(xlsxBytes(rows)), rows);
  });

  test('report stats split cash and credit and keep returns apart', () async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    Map<String, Object?> inv(int type, int ret, double total) => {'type': type, 'returnedinvoice': ret, 'total': total, 'profit': total / 10, 'discount': 0};
    final s = {for (final e in invoiceStats([inv(1, 0, 100), inv(0, 0, 50), inv(1, 1, 30)], const [])) e.$1: e.$2};
    expect(s['المبيعات نقدًا'], '100');
    expect(s['المبيعات بالآجل'], '50');
    expect(s['إجمالي الأرباح'], '12');
    expect(s['مردود المبيعات'], '30');
    expect(s['إجمالي المشتريات'], 'لا يوجد');
  });
}
