import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/services.dart';

void main() {
  test('invoice totals with discount and tax', () {
    final t = InvoiceTotals.of([Line(name: 'a', qty: 2, price: 50), Line(name: 'b', price: 20)], 20, 10);
    expect(t.sub, 120);
    expect(t.tax, closeTo(10, 1e-9));
    expect(t.total, closeTo(110, 1e-9));
  });

  test('tax inside the price is split out, not added', () {
    final t = InvoiceTotals.of([Line(name: 'a', qty: 1, price: 115)], 0, 15, inclusive: true);
    expect(t.total, closeTo(115, 1e-9));
    expect(t.tax, closeTo(15, 1e-9));
  });
}
