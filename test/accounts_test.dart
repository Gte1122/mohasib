import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/alerts.dart';
import 'package:mohasib/db.dart';
import 'package:mohasib/party_logic.dart';
import 'package:mohasib/prefs.dart';
import 'package:mohasib/screens/boxes_screen.dart';
import 'package:mohasib/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    await deleteDatabase(await Db.filePath());
  });

  Future<Map<String, Object?>> row(String table, int id) async => (await (await Db.get()).query(table, where: '_id = ?', whereArgs: [id])).first;

  test('deleting an invoice puts stock, box and balance back', () async {
    final d = await Db.get();
    final product = await d.insert('products', {'name': 'p', 'buyprice': 5, 'price': 10, 'price_1': 10, 'price_2': 10, 'price_3': 10, 'quantity': 20, 'time': nowIso()});
    final client = await d.insert('clients', {'name': 'c', 'totalremainOne': 0, 'time': nowIso()});
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    final id = await Svc.saveInvoice(
        kind: Kind.sale, isReturn: false, partyId: client, lines: [Line(productId: product, name: 'p', qty: 3, price: 10)], paid: 12, boxId: box);
    expect((await row('products', product))['quantity'], 17);
    expect((await row('clients', client))['totalremainOne'], 18);
    expect((await row('moneyboxes', box))['total'], 12);

    await Svc.deleteInvoice(Kind.sale, id);
    expect((await row('products', product))['quantity'], 20);
    expect((await row('clients', client))['totalremainOne'], 0);
    expect((await row('moneyboxes', box))['total'], 0);
    expect(() => Svc.deleteInvoice(Kind.sale, id), throwsA(anything));
  });

  test('editing an invoice keeps its number and replaces its effects', () async {
    final d = await Db.get();
    final product = await d.insert('products', {'name': 'e', 'buyprice': 5, 'price': 10, 'price_1': 10, 'price_2': 10, 'price_3': 10, 'quantity': 0, 'time': nowIso()});
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    final supplier = await d.insert('suppliers', {'name': 's', 'totalremainOne': 0, 'time': nowIso()});
    final buy = await Svc.saveInvoice(kind: Kind.buy, isReturn: false, partyId: supplier, lines: [Line(productId: product, name: 'e', qty: 10, price: 6)], paid: 0, boxId: box);
    await Svc.saveInvoice(kind: Kind.sale, isReturn: false, lines: [Line(productId: product, name: 'e', qty: 4, price: 10, cost: 6)], paid: 40, boxId: box);
    final number = (await row('buyinvoices', buy))['invoiceNum'];

    // fewer than were already sold: refused, nothing changes
    await expectLater(Svc.saveInvoice(kind: Kind.buy, isReturn: false, partyId: supplier, lines: [Line(productId: product, name: 'e', qty: 3, price: 6)], paid: 0, boxId: box, replaces: buy), throwsA(anything));
    expect((await row('products', product))['quantity'], 6);
    expect((await row('suppliers', supplier))['totalremainOne'], 60);

    final edited = await Svc.saveInvoice(kind: Kind.buy, isReturn: false, partyId: supplier, lines: [Line(productId: product, name: 'e', qty: 8, price: 7)], paid: 0, boxId: box, replaces: buy);
    expect((await row('buyinvoices', edited))['invoiceNum'], number);
    expect((await row('buyinvoices', buy))['isArchived'], 2);
    expect((await row('products', product))['quantity'], 4);
    expect((await row('suppliers', supplier))['totalremainOne'], 56);

    await Svc.supplierDiscount(supplier, 6, '');
    expect((await row('suppliers', supplier))['totalremainOne'], 50);
  });

  test('the four vouchers move the balance and the box the right way', () async {
    final d = await Db.get();
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    for (final (kind, receipt, balance, cash) in [
      (Kind.sale, true, -10, 10),
      (Kind.sale, false, 10, -10),
      (Kind.buy, false, -10, -10),
      (Kind.buy, true, 10, 10),
    ]) {
      final before = (await row('moneyboxes', box))['total'] as num;
      final id = await d.insert(kind.partyTable, {'name': 'x', 'totalremainOne': 0, 'time': nowIso()});
      await Svc.voucher(kind, id, receipt: receipt, amount: 10, boxId: box);
      expect((await row(kind.partyTable, id))['totalremainOne'], balance);
      expect(((await row('moneyboxes', box))['total'] as num) - before, cash);
    }
  });

  test('balances per currency and sorting', () {
    final rows = <Map<String, Object?>>[
      {'name': 'أحمد', 'totalremainOne': 5, 'cur2': 'دولار', 'bal2': 9},
      {'name': 'باسم', 'totalremainOne': 8},
    ];
    expect(balanceIn(rows[0], 'دولار', 'ريال'), 9);
    expect(balanceIn(rows[1], 'دولار', 'ريال'), 0);
    expect(sortParties(rows, 0).first['name'], 'باسم');
    expect(sortParties(rows, 4).first['name'], 'باسم');
    expect(sortParties(rows, 3).first['name'], 'أحمد');
  });

  test('an expense is saved on the chosen date and leaves the box', () async {
    final d = await Db.get();
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    final before = (await row('moneyboxes', box))['total'] as num;
    await Svc.addExpense(7, 'وقود', box, date: DateTime(2026, 3, 5));
    final e = (await d.query('expenses', orderBy: '_id DESC', limit: 1)).first;
    expect('${e['time']}', startsWith('2026-03-05'));
    final move = (await d.query('moneybox', orderBy: '_id DESC', limit: 1)).first;
    expect('${move['time']}', startsWith('2026-03-05'));
    expect((await row('moneyboxes', box))['total'], before - 7);
  });

  test('the default box comes first and is alone when multiple boxes are off', () async {
    final d = await Db.get();
    final bank = await d.insert('moneyboxes', {'name': 'بنك', 'currency': '', 'total': 0});
    await Prefs.setI('defaultBox', bank);
    expect((await listBoxes()).first['_id'], bank);
    await Prefs.setB('multiBox', false);
    expect((await listBoxes()).map((b) => b['_id']), [bank]);
    expect((await listBoxes(all: true)).length, greaterThan(1));
    await Prefs.setB('multiBox', true);
    await Prefs.setI('defaultBox', 0);
  });

  test('the company summary of one box only counts that box', () async {
    final d = await Db.get();
    final box = await d.insert('moneyboxes', {'name': 'b2', 'currency': '', 'total': 0});
    final product = await d.insert('products', {'name': 's', 'buyprice': 4, 'price': 10, 'price_1': 10, 'price_2': 10, 'price_3': 10, 'quantity': 9, 'time': nowIso()});
    final client = await d.insert('clients', {'name': 'sc', 'totalremainOne': 0, 'time': nowIso()});
    await Svc.saveInvoice(kind: Kind.sale, isReturn: false, partyId: client, lines: [Line(productId: product, name: 's', qty: 2, price: 10, cost: 4)], paid: 20, boxId: box);
    final s = await Svc.summary(DateTime(2000), DateTime(2100), boxId: box);
    expect(s['sales'], 20);
    expect(s['salesCost'], 8);
    expect(s['grossProfit'], 12);
    expect(s['expenses'], 0);
  });

  test('alerts list low stock, expiring items and clients over their limit', () async {
    final d = await Db.get();
    await d.insert('products', {'name': 'low', 'buyprice': 1, 'price': 2, 'price_1': 2, 'price_2': 2, 'price_3': 2, 'quantity': 1, 'minQty': 5, 'time': nowIso()});
    await d.insert('products', {'name': 'old', 'buyprice': 1, 'price': 2, 'price_1': 2, 'price_2': 2, 'price_3': 2, 'quantity': 9, 'expairy': '2020-01-01', 'time': nowIso()});
    await d.insert('clients', {'name': 'over', 'totalremainOne': 50, 'money_limitOne': 10, 'time': nowIso()});
    await Prefs.setB('showExpiry', true); // off until switched on
    final titles = (await loadAlerts()).map((a) => a.title).join('|');
    expect(titles, contains('low'));
    expect(titles, contains('انتهى الصنف old'));
    expect(titles, contains('over تجاوز'));
  });

  test('delivering a repair pays the box and counts as maintenance revenue', () async {
    final d = await Db.get();
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    final before = ((await row('moneyboxes', box))['total'] as num).toDouble();
    final order = await d.insert('service_orders', {'kind': 'maintenance', 'name': 'm', 'status': 'منتهي', 'time': nowIso()});
    await Svc.deliverService(order, 75, box);
    expect((await row('moneyboxes', box))['total'], before + 75);
    expect((await row('service_orders', order))['status'], 'سُلّم');
    final s = await Svc.summary(DateTime(2000), DateTime(2100));
    expect(s['maintenance'], 75);
  });

  test('a service amount goes into the box once and follows edits', () async {
    final d = await Db.get();
    final box = (await d.query('moneyboxes')).first['_id'] as int;
    Future<double> total() async => ((await row('moneyboxes', box))['total'] as num).toDouble();
    final before = await total();
    final job = <String, Object?>{'kind': 'tailoring', 'name': 'j', 'status': 'جديد', 'time': nowIso()};
    await Svc.saveServiceJob(null, job, 100, box);
    expect(await total(), before + 100);
    final saved = (await d.query('service_orders', where: "name = 'j'")).first;
    await Svc.saveServiceJob(saved, {...job, 'status': 'منتهي'}, 100, box);
    expect(await total(), before + 100);
    await Svc.saveServiceJob((await d.query('service_orders', where: "name = 'j'")).first, job, 40, box);
    expect(await total(), before + 40);
  });
}
