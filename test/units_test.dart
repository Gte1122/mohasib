import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/services.dart';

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
}
