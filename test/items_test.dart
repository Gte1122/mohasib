import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/alerts.dart';
import 'package:mohasib/services.dart';

void main() {
  test('tax follows the product switches, old items use the general rate', () {
    final old = {'isTaxed': 0, 'buyTaxed': null, 'taxValue': 0};
    final saleOnly = {'isTaxed': 1, 'buyTaxed': 0, 'taxValue': 5};
    expect(InvoiceTotals.rateFor(old, true, 15), 15);
    expect(InvoiceTotals.rateFor(saleOnly, true, 15), 5);
    expect(InvoiceTotals.rateFor(saleOnly, false, 15), 0);
    expect(InvoiceTotals.rateFor(saleOnly, true, 0), 0);
  });

  test('each line is taxed at its own rate after its share of the discount', () {
    final lines = [
      Line(name: 'a', price: 100)..taxRate = 10,
      Line(name: 'b', price: 100)..taxRate = 0,
    ];
    final t = InvoiceTotals.of(lines, 20, 15);
    expect(t.tax, closeTo(9, 1e-9));
    expect(t.total, closeTo(189, 1e-9));
  });

  test('warnings are grouped by day and past ones skipped', () {
    final w = expiryWarnings(['2027-03-31', '2027-03-31', '2026-01-01', ''], 30, DateTime(2026, 12, 15));
    expect(w, {DateTime(2027, 3, 1, 9): 2});
  });
}
