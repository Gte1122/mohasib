import 'prefs.dart';
import 'package:sqflite/sqflite.dart';
import 'db.dart';

enum Kind { sale, buy }

extension KindX on Kind {
  String get invTable => this == Kind.sale ? 'saleinvoices' : 'buyinvoices';
  String get transTable => this == Kind.sale ? 'saleinvoicestrans' : 'buyinvoicestrans';
  String get partyTable => this == Kind.sale ? 'clients' : 'suppliers';
  String get ledgerTable => this == Kind.sale ? 'clientstrans' : 'suppliertrans';
  String get partyFk => this == Kind.sale ? 'client_id' : 'supplier_id';
  String get partyLabel => this == Kind.sale ? 'العميل' : 'المورد';
  String get title => this == Kind.sale ? 'المبيعات' : 'المشتريات';
}

class Line {
  int? productId;
  String name;
  double qty;
  double price;
  double cost;
  String unit;
  String? barcode;
  /// Base units in one [unit] (1 for the default unit).
  double factor;
  /// Free quantity, in [unit]: moves stock but is not charged.
  double bonus = 0;
  /// Serial numbers received (or returned) with a purchase line.
  List<String> serials = [];
  /// New expiry date (yyyy-MM-dd) entered on a purchase line.
  String? expiry;
  /// Bumped when the line is edited in a dialog, so its price field rebuilds.
  int rev = 0;
  /// This product's tax percent; null means the general one.
  double? taxRate;
  /// A return taken from an invoice: the most that may still go back, in base units.
  double? maxBase;
  Line({this.productId, required this.name, this.qty = 1, required this.price, this.cost = 0, this.unit = '', this.barcode, this.factor = 1});
  double get total => qty * price;
  double get baseQty => qty * factor;
  /// Base units that enter or leave the store, free ones included.
  double get stockQty => (qty + bonus) * factor;
}

class InvoiceTotals {
  final double sub, discount, tax, total;
  InvoiceTotals(this.sub, this.discount, this.tax, this.total);
  /// The percent a product is taxed at: its own switch for sales or purchases.
  /// Items saved before the switches existed ([product] has no buyTaxed) use the general one.
  static double rateFor(Map<String, Object?> product, bool sale, double general) {
    if (general <= 0) return 0;
    if (product['buyTaxed'] == null) return general;
    if (((sale ? product['isTaxed'] : product['buyTaxed']) ?? 0) != 1) return 0;
    final own = (product['taxValue'] as num?)?.toDouble() ?? 0;
    return own > 0 ? own : general;
  }

  /// The share of a line's price that is not tax, when prices include it.
  static double netOf(Line l, double general, bool inclusive) => inclusive ? 100 / (100 + (l.taxRate ?? general)) : 1.0;

  /// With [inclusive] the prices already contain the tax, so it is only split out.
  /// The discount is spread over the lines before each one is taxed.
  factory InvoiceTotals.of(List<Line> lines, double discount, double taxPercent, {bool inclusive = false}) {
    final sub = lines.fold<double>(0, (a, l) => a + l.total);
    final taxable = (sub - discount).clamp(0, double.infinity).toDouble();
    final share = sub > 0 ? taxable / sub : 0.0;
    var tax = 0.0;
    if (taxPercent > 0) {
      for (final l in lines) {
        final r = l.taxRate ?? taxPercent;
        tax += l.total * share * r / (inclusive ? 100 + r : 100);
      }
    }
    return InvoiceTotals(sub, discount, tax, inclusive ? taxable : taxable + tax);
  }
}

/// The units a product can be traded in, with how much of the first unit each one is.
/// With unitDesc = 1 units go from the largest down, each count being per the unit before it
/// (factor below 1). Products saved before that have larger 2nd/3rd units (factor above 1).
List<(String, double)> unitsOf(Map<String, Object?> p) {
  final out = [('${p['unit'] ?? ''}', 1.0)];
  final desc = p['unitDesc'] == 1;
  var f = 1.0;
  for (final k in const ['unit2', 'unit3']) {
    final name = '${p[k] ?? ''}';
    final n = (p['${k}Qty'] as num?)?.toDouble() ?? 0;
    if (name.isEmpty || n <= 0) {
      if (desc) break; // the 3rd is counted inside the 2nd
      continue;
    }
    f = desc ? f / n : n;
    out.add((name, f));
  }
  return out;
}

/// The unit a product is added to an invoice with.
(String, double) defaultUnit(Map<String, Object?> p) {
  final units = unitsOf(p);
  final slot = (p['defUnit'] as num?)?.toInt() ?? 1;
  final name = slot == 2 ? p['unit2'] : slot == 3 ? p['unit3'] : null;
  return units.firstWhere((u) => u.$1 == name, orElse: () => units.first);
}

/// Fractions of a unit can leave a tiny remainder instead of zero.
double snap(double v) => v.abs() < 1e-6 ? 0 : v;

String nowIso() => DateTime.now().toIso8601String();

class Svc {
  // ---------- maintenance ----------
  /// Hands a repaired device back: the charge goes into [boxId] and counts as revenue.
  static Future<void> deliverService(int orderId, double amount, int boxId) async {
    final d = await Db.get();
    await d.transaction((t) async {
      final time = nowIso();
      await t.update('service_orders', {'status': 'سُلّم', 'amount': amount, 'paidAt': time, 'boxId': boxId}, where: '_id = ?', whereArgs: [orderId]);
      if (amount > 0) await _box(t, boxId, amount, 'إيراد صيانة', null, time: time);
    });
  }

  /// Saves a service operation and keeps its money in step with the box: what was
  /// collected before is taken back and the new amount goes in.
  static Future<void> saveServiceJob(Map<String, Object?>? old, Map<String, Object?> values, double amount, int boxId) async {
    final d = await Db.get();
    await d.transaction((t) async {
      final before = (old?['amount'] as num?)?.toDouble() ?? 0;
      final beforeBox = old?['boxId'] as int?;
      final moved = before != amount || (amount > 0 && beforeBox != boxId);
      final time = nowIso();
      final label = values['kind'] == 'tailoring' ? 'إيراد خياطة' : (values['kind'] == 'rental' ? 'إيراد تأجير' : 'إيراد صيانة');
      final row = {...values, 'amount': amount, 'boxId': boxId, 'paidAt': amount > 0 ? (moved ? time : old?['paidAt'] ?? time) : null};
      if (old == null) {
        await t.insert('service_orders', row);
      } else {
        await t.update('service_orders', row, where: '_id = ?', whereArgs: [old['_id']]);
      }
      if (!moved) return;
      if (before > 0 && beforeBox != null) await _box(t, beforeBox, -before, 'تعديل $label', null, time: time);
      if (amount > 0) await _box(t, boxId, amount, label, null, time: time);
    });
  }

  // ---------- cash boxes ----------
  /// Adds a signed [amount] to a box and writes a ledger row.
  static Future<void> _box(DatabaseExecutor t, int boxId, double amount, String process, String? notes, {String? time, int? method}) async {
    final r = await t.query('moneyboxes', where: '_id = ?', whereArgs: [boxId]);
    final cur = r.isEmpty ? 0.0 : (r.first['total'] as num?)?.toDouble() ?? 0;
    final after = cur + amount;
    await t.update('moneyboxes', {'total': after}, where: '_id = ?', whereArgs: [boxId]);
    await t.insert('moneybox', {
      'process': process, 'money': amount, 'moneyafter': after,
      'time': time ?? nowIso(), 'payMethod': method, 'isArchived': 0, 'notes': notes, 'boxId': boxId,
    });
  }

  /// [date] with the current clock time, so entries of one day stay in order.
  static String _onDay(DateTime? date) {
    final now = DateTime.now();
    final day = date ?? now;
    return DateTime(day.year, day.month, day.day, now.hour, now.minute, now.second).toIso8601String();
  }

  /// Manual add (positive) or deduct (negative) from the box screen.
  static Future<void> boxEntry(int boxId, double amount, String process, {int? method, DateTime? date}) async {
    final d = await Db.get();
    final time = _onDay(date);
    await d.transaction((t) => _box(t, boxId, amount, process, null, time: time, method: method));
  }

  static Future<void> transferBetweenBoxes(int from, int to, double amount, {double rate = 1, String? notes, DateTime? date, int? method}) async {
    final d = await Db.get();
    final time = _onDay(date);
    await d.transaction((t) async {
      await _box(t, from, -amount, 'تحويل إلى صندوق آخر', notes, time: time, method: method);
      await _box(t, to, amount * rate, 'تحويل من صندوق آخر', notes, time: time, method: method);
    });
  }

  // ---------- parties (clients / suppliers) ----------
  /// [delta] > 0 increases what the party owes us (client) / what we owe (supplier).
  static Future<void> _party(DatabaseExecutor t, Kind k, int id, double delta, String process,
      {int? billNum, int? invId, int? boxId, String? notes, int? payMeth}) async {
    final r = await t.query(k.partyTable, where: '_id = ?', whereArgs: [id]);
    if (r.isEmpty) return;
    final after = ((r.first['totalremainOne'] as num?)?.toDouble() ?? 0) + delta;
    await t.update(k.partyTable, {'totalremainOne': after, 'lastTransaction': nowIso()},
        where: '_id = ?', whereArgs: [id]);
    final up = delta > 0 ? delta : 0.0, down = delta < 0 ? -delta : 0.0;
    final totalKey = k == Kind.sale ? 'totalOnHim' : 'totalForHim';
    await t.insert(k.ledgerTable, {
      'process': process,
      // clients: onHim = he owes more, forHim = he paid. suppliers: forHim = we owe more, onHim = we paid.
      'onHim': k == Kind.sale ? up : down,
      'forHim': k == Kind.sale ? down : up,
      totalKey: after,
      'time': nowIso(), 'billnum': billNum, 'inv_id': invId, 'boxId': boxId, 'notes': notes,
      k.partyFk: id, 'isArchived': 0, 'payMeth': payMeth,
    });
  }

  /// خصم مكتسب من المورد: lowers what we owe him; no money moves.
  static Future<void> supplierDiscount(int supplierId, double amount, String? notes) async {
    final d = await Db.get();
    await d.transaction((t) => _party(t, Kind.buy, supplierId, -amount, 'خصم مكتسب', notes: notes));
  }

  /// سند قبض / سند صرف.
  static Future<void> settle(Kind k, int partyId, double amount, int boxId, {String? notes}) =>
      voucher(k, partyId, receipt: k == Kind.sale, amount: amount, boxId: boxId, notes: notes);

  /// Any of the four vouchers. A receipt brings money into the box, otherwise it leaves.
  /// [amount] is in the currency of the balance ([slot] 1 = main); the box moves amount × [rate].
  static Future<void> voucher(Kind k, int partyId,
      {required bool receipt, required double amount, required int boxId, int slot = 1, double rate = 1, String? notes, int payMeth = 0, int? number, DateTime? date}) async {
    final d = await Db.get();
    final process = receipt ? 'سند قبض' : 'سند صرف';
    // paying a client raises what he owes; receiving from a supplier raises what we owe him
    final delta = receipt == (k == Kind.sale) ? -amount : amount;
    await d.transaction((t) async {
      if (slot == 1) {
        await _party(t, k, partyId, delta, process, billNum: number, boxId: boxId, notes: notes, payMeth: payMeth);
      } else {
        final r = (await t.query(k.partyTable, where: '_id = ?', whereArgs: [partyId])).first;
        final after = ((r['bal$slot'] as num?)?.toDouble() ?? 0) + delta;
        await t.update(k.partyTable, {'bal$slot': after, 'lastTransaction': nowIso()}, where: '_id = ?', whereArgs: [partyId]);
        final up = delta > 0 ? delta : 0.0, down = delta < 0 ? -delta : 0.0;
        await t.insert(k.ledgerTable, {
          'process': process,
          'onHim': k == Kind.sale ? up : down,
          'forHim': k == Kind.sale ? down : up,
          k == Kind.sale ? 'totalOnHim' : 'totalForHim': after,
          'currency': r['cur$slot'], 'time': nowIso(), 'billnum': number, k.partyFk: partyId,
          'boxId': boxId, 'notes': notes, 'payMeth': payMeth, 'isArchived': 0,
        });
      }
      await _box(t, boxId, (receipt ? amount : -amount) * (slot == 1 ? 1 : rate), process, notes);
      // a back-dated voucher carries its date in both books
      if (date != null) {
        for (final table in [k.ledgerTable, 'moneybox']) {
          await t.rawUpdate('UPDATE $table SET time = ? WHERE _id = (SELECT MAX(_id) FROM $table)', [date.toIso8601String()]);
        }
      }
    });
  }

  /// Rewrites a voucher's amount, statement and date. The party's balances move by the
  /// difference, and the box gets a correcting movement so its history stays complete.
  static Future<void> editVoucher(Kind k, int entryId, {required double amount, required String notes, required DateTime date}) async {
    final d = await Db.get();
    await d.transaction((t) async {
      final e = (await t.query(k.ledgerTable, where: '_id = ?', whereArgs: [entryId])).first;
      double n(Object? v) => ((v as num?) ?? 0).toDouble();
      final sale = k == Kind.sale;
      final oldAmount = n(e['onHim']) + n(e['forHim']);
      // how the entry moved the balance: up when the debt grew
      final old = sale ? n(e['onHim']) - n(e['forHim']) : n(e['forHim']) - n(e['onHim']);
      final now = old < 0 ? -amount : amount;
      final diff = now - old;
      final partyId = e[k.partyFk] as int;
      final total = sale ? 'totalOnHim' : 'totalForHim';
      await t.update(k.ledgerTable, {
        'onHim': n(e['onHim']) > 0 ? amount : 0,
        'forHim': n(e['forHim']) > 0 ? amount : 0,
        'notes': notes,
        'time': date.toIso8601String(),
      }, where: '_id = ?', whereArgs: [entryId]);
      if (diff == 0) return;
      final currency = e['currency'];
      final p = (await t.query(k.partyTable, where: '_id = ?', whereArgs: [partyId])).first;
      var column = 'totalremainOne';
      if (currency != null && currency != Prefs.currency) {
        column = p['cur2'] == currency ? 'bal2' : 'bal3';
      }
      await t.update(k.partyTable, {column: n(p[column]) + diff, 'lastTransaction': nowIso()}, where: '_id = ?', whereArgs: [partyId]);
      await t.rawUpdate('UPDATE ${k.ledgerTable} SET $total = COALESCE($total, 0) + ? WHERE ${k.partyFk} = ? AND _id >= ? AND COALESCE(currency, ?) = COALESCE(?, ?)',
          [diff, partyId, entryId, Prefs.currency, currency, Prefs.currency]);
      final receipt = '${e['process']}'.contains('قبض');
      final change = amount - oldAmount;
      await _box(t, e['boxId'] as int, receipt ? change : -change, 'تعديل سند', 'تعديل ${e['process']} رقم ${e['billnum'] ?? ''}');
    });
  }

  /// Rewrites an expense; the box gets a correcting movement for the difference.
  static Future<void> editExpense(int id, {required double amount, required String notes, required DateTime date}) async {
    final d = await Db.get();
    await d.transaction((t) async {
      final e = (await t.query('expenses', where: '_id = ?', whereArgs: [id])).first;
      final diff = amount - ((e['money'] as num?) ?? 0).toDouble();
      await t.update('expenses', {'money': amount, 'notes': notes, 'time': date.toIso8601String()}, where: '_id = ?', whereArgs: [id]);
      if (diff != 0) await _box(t, e['boxId'] as int, -diff, 'تعديل سند', 'تعديل مصروف : $notes');
    });
  }

  /// Moves [amount] between two accounts: charged to the source, credited to the target.
  static Future<void> transferBalance(Kind fromKind, int fromId, Kind toKind, int toId,
      {required double amount, required String currency, required String notes, required DateTime date}) async {
    final d = await Db.get();
    await d.transaction((t) async {
      final a = (await t.query(fromKind.partyTable, where: '_id = ?', whereArgs: [fromId])).first;
      final b = (await t.query(toKind.partyTable, where: '_id = ?', whereArgs: [toId])).first;
      final why = 'تحويل رصيد من ${a['name']} إلى ${b['name']}${notes.isEmpty ? '' : ' : $notes'}';
      Future<void> entry(Kind k, Map<String, Object?> p, bool charged) async {
        final main = currency == Prefs.currency;
        final column = main ? 'totalremainOne' : (p['cur2'] == currency ? 'bal2' : 'bal3');
        // a client's balance grows when charged, a supplier's when credited
        final delta = charged == (k == Kind.sale) ? amount : -amount;
        final after = ((p[column] as num?) ?? 0) + delta;
        await t.update(k.partyTable, {column: after, 'lastTransaction': nowIso()}, where: '_id = ?', whereArgs: [p['_id']]);
        await t.insert(k.ledgerTable, {
          'process': 'تحويل رصيد',
          'onHim': charged ? amount : 0,
          'forHim': charged ? 0 : amount,
          k == Kind.sale ? 'totalOnHim' : 'totalForHim': after,
          'currency': main ? null : currency,
          'time': date.toIso8601String(), 'notes': why, k.partyFk: p['_id'], 'isArchived': 0,
        });
      }

      await entry(fromKind, a, true);
      await entry(toKind, b, false);
    });
  }

  // ---------- invoices ----------
  /// What of [productId] on invoice [invId] can still be returned, in base units:
  /// bought or sold there, less what earlier returns took back.
  static Future<double> returnable(Kind kind, int invId, int productId, {int? except}) async {
    final d = await Db.get();
    Future<double> sum(String ids, List<Object?> args) async {
      final r = await d.rawQuery(
          'SELECT SUM((t.quantity + COALESCE(t.bonus, 0)) * COALESCE(t.unitQty, 1)) s FROM ${kind.transTable} t WHERE t.product_id = ? AND t.invoice_id IN ($ids)',
          [productId, ...args]);
      return (r.first['s'] as num?)?.toDouble() ?? 0;
    }

    final bought = await sum('?', [invId]);
    final back = await sum(
        "SELECT _id FROM ${kind.invTable} WHERE origInv = ? AND returnedinvoice = 1 AND (isArchived IS NULL OR isArchived = 0)${except == null ? '' : ' AND _id != ?'}",
        [invId, if (except != null) except]);
    return (bought - back).clamp(0, double.infinity).toDouble();
  }

  static String _numberKey(Kind kind) => kind == Kind.sale ? 'saleStart' : 'buyStart';

  /// One after the last number written in the numbering settings, skipping used ones.
  static Future<int> nextNumber(DatabaseExecutor t, Kind kind) async {
    var last = Prefs.i(_numberKey(kind), -1);
    if (last < 0) {
      final m = (await t.rawQuery('SELECT MAX(invoiceNum) m FROM ${kind.invTable}')).first['m'] as num?;
      last = (m?.toInt() ?? 0) > 9999 ? m!.toInt() : 9999;
    }
    var n = last + 1;
    while ((await t.query(kind.invTable, columns: ['_id'], where: 'invoiceNum = ?', whereArgs: [n], limit: 1)).isNotEmpty) {
      n++;
    }
    return n;
  }

  static Future<int> saveInvoice({
    required Kind kind,
    int? number, // typed by hand; otherwise the next in sequence
    required bool isReturn,
    int? partyId,
    String? partyName,
    required List<Line> lines,
    double discount = 0,
    double taxPercent = 0,
    bool taxIncluded = false,
    required double paid,
    required int boxId,
    String? notes,
    String cashier = '',
    int payMeth = 0,
    List<(DateTime, double)> installments = const [],
    String? payRef,
    DateTime? date,
    /// Editing: this invoice is cancelled and re-saved under its number, all or nothing.
    int? replaces,
    /// The invoice this return is taken from; its quantities cap the return.
    int? origInvoice,
  }) async {
    if (lines.isEmpty) throw 'أضف صنفًا واحدًا على الأقل';
    final d = await Db.get();
    for (final l in lines.where((l) => l.productId != null)) {
      final r = await d.query('products', where: '_id = ?', whereArgs: [l.productId]);
      if (r.isNotEmpty) l.taxRate = InvoiceTotals.rateFor(r.first, kind == Kind.sale, taxPercent);
    }
    final tot = InvoiceTotals.of(lines, discount, taxPercent, inclusive: taxIncluded);
    if (paid > tot.total + 0.0001) paid = tot.total;
    if (partyId == null && paid < tot.total - 0.0001) {
      throw 'اختر ${kind.partyLabel} للعمليات الآجلة';
    }
    if (isReturn && origInvoice != null) {
      final need = <int, double>{};
      for (final l in lines.where((l) => l.productId != null)) {
        need[l.productId!] = (need[l.productId!] ?? 0) + l.qty * l.factor;
      }
      for (final e in need.entries) {
        final left = await returnable(kind, origInvoice, e.key, except: replaces);
        if (e.value > left + 1e-6) {
          final name = lines.firstWhere((l) => l.productId == e.key).name;
          throw 'كمية $name المرتجعة أكبر من الكمية المتبقية في الفاتورة الأصلية (المتبقي ${_n(left)})';
        }
      }
    }
    return d.transaction((t) async {
      final sale = kind == Kind.sale;
      final sign = isReturn ? -1 : 1;
      final stockUp = sale == isReturn; // sale-return or buy -> stock increases
      final time = date?.toIso8601String() ?? nowIso();

      int? keepNumber;
      final touched = <int>{for (final l in lines) if (l.productId != null) l.productId!};
      if (replaces != null) {
        final old = await t.query(kind.invTable, where: '_id = ?', whereArgs: [replaces]);
        if (old.isEmpty) throw 'الفاتورة غير موجودة';
        keepNumber = old.first['invoiceNum'] as int?;
        if ((await t.query('installments', where: 'inv_id = ? AND isPaid = 1', whereArgs: [replaces])).isNotEmpty && sale) {
          throw 'لا يمكن تعديل فاتورة سُدد منها قسط';
        }
        for (final l in await t.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [replaces])) {
          if (l['product_id'] != null) touched.add(l['product_id'] as int);
        }
        await _cancel(t, kind, replaces, editing: true);
      }

      // stock check for outgoing goods
      if (!stockUp) {
        final need = <int, double>{};
        for (final l in lines.where((l) => l.productId != null)) {
          need[l.productId!] = (need[l.productId!] ?? 0) + l.stockQty;
        }
        for (final e in need.entries) {
          final r = await t.query('products', where: '_id = ?', whereArgs: [e.key]);
          if (r.isNotEmpty && (r.first['isServProd'] ?? 0) != 1) {
            final have = (r.first['quantity'] as num).toDouble();
            if (have < e.value - 1e-6) throw 'الكمية بالمخزن لا تكفي: ${r.first['name']} (المتوفر ${_n(have)})';
          }
        }
      }

      final c = await t.rawQuery('SELECT COALESCE(MAX(invoiceNum),0)+1 AS n FROM ${kind.invTable}');
      final invNum = number ?? keepNumber ?? await nextNumber(t, kind);
      // the setting holds the last number used; a lower typed number leaves it alone
      if (keepNumber == null && (number == null || invNum > Prefs.i(_numberKey(kind), -1))) {
        await Prefs.setI(_numberKey(kind), invNum);
      }
      // the tax inside an inclusive price is not profit
      double netOf(Line l) => InvoiceTotals.netOf(l, taxPercent, taxIncluded);
      double lineProfit(Line l) => l.price * l.qty * netOf(l) - l.cost * (l.qty + l.bonus);
      // the discount loses the same share of tax as the goods it is taken from
      final discountNet = tot.sub > 0 ? lines.fold<double>(0, (a, l) => a + l.total * netOf(l)) / tot.sub : 1.0;
      final profit = sale ? lines.fold<double>(0, (a, l) => a + lineProfit(l)) - discount * discountNet : 0.0;

      final invId = await t.insert(kind.invTable, {
        'boxId': boxId, 'tax': tot.tax, 'cashier': cashier, 'notes': notes, 'isArchived': 0,
        'isIncTax': taxIncluded ? 1 : 0, 'invoiceNum': invNum, 'client_id': partyId,
        'type': paid >= tot.total - 0.0001 ? 1 : 0,
        'returnedinvoice': isReturn ? 1 : 0, 'origInv': origInvoice, 'prepayment': paid, 'total': tot.total,
        'profit': profit, 'time': time, 'name': partyName, 'payMeth': payMeth,
        'discounttype': 0, 'discount': discount,
      });

      for (final l in lines) {
        // every purchase is a lot of its own, dated by what was typed or else by the product
        String? lotExpiry = l.expiry;
        if (!sale && lotExpiry == null && l.productId != null) {
          final have = await t.query('products', columns: ['expairy'], where: '_id = ?', whereArgs: [l.productId]);
          if (have.isNotEmpty) lotExpiry = have.first['expairy'] as String?;
        }
        await t.insert(kind.transTable, {
          if (!sale) 'expiry': lotExpiry,
          'prodBarcode': l.barcode, 'unitName': l.unit, 'unitQty': l.factor, 'returnedinvoice': isReturn ? 1 : 0,
          'isArchived': 0, 'brandname': l.name, 'quantity': l.qty, 'price': l.price,
          'profit': sale ? lineProfit(l) : 0, 'bonus': l.bonus, 'total': l.total, 'time': time,
          'invoice_id': invId, 'product_id': l.productId, 'serials': l.serials.isEmpty ? null : l.serials.join('\n'),
        });
        if (!sale && !isReturn && l.expiry != null && l.productId != null) {
          await t.update('products', {'expairy': l.expiry}, where: '_id = ?', whereArgs: [l.productId]);
        }
        if (l.productId != null) {
          final r = await t.query('products', where: '_id = ?', whereArgs: [l.productId]);
          if (r.isNotEmpty) {
            final serv = (r.first['isServProd'] ?? 0) == 1;
            final q = (r.first['quantity'] as num).toDouble();
            final upd = <String, Object?>{};
            if (!serv) upd['quantity'] = snap(stockUp ? q + l.stockQty : q - l.stockQty);
            if (!sale && !isReturn) {
              final old = (r.first['buyprice'] as num?)?.toDouble() ?? 0;
              // متوسط سعر الشراء (إعداد البيع والشراء) أو آخر سعر شراء
              upd['buyprice'] = Prefs.b('avgCost', true) && q > 0 && old > 0 ? (old * q + l.total) / (q + l.stockQty) : l.price / l.factor;
              if (Prefs.b('autoSalePrice') && old > 0 && replaces == null) {
                // sale prices move by the same percentage as the purchase price
                final ratio = l.price / l.factor / old;
                for (final k in const ['price', 'price_1', 'price_2', 'price_3']) {
                  upd[k] = (r.first[k] as num).toDouble() * ratio;
                }
              }
            }
            if (upd.isNotEmpty) {
              await t.update('products', upd, where: '_id = ?', whereArgs: [l.productId]);
            }
            if (!serv) {
              await _stock(t, l.productId!, (r.first['storageN'] as String?) ?? 'المخزن الرئيسي', stockUp ? l.stockQty : -l.stockQty);
            }
            await t.insert('product_traffic', {
              'isArchived': 0, 'isIn': stockUp ? 1 : 0, 'prodId': l.productId,
              'accountName': partyName ?? '', 'invoiceNum': invNum, 'time': time,
              'process': '${isReturn ? 'مردود ' : ''}${kind.title}', 'price': l.price / l.factor,
              'quantity': l.stockQty, 'prodUnit': r.first['unit'], 'total': l.total,
              'storageName': r.first['storageN'],
            });
          }
        }
      }

      for (final l in lines.where((l) => l.productId != null)) {
        for (final n in l.serials) {
          const where = 'prodId = ? AND serial = ?';
          final args = [l.productId, n];
          if (sale) {
            await t.update('product_serials', {'sold': isReturn ? 0 : 1}, where: where, whereArgs: args);
          } else if (isReturn) {
            await t.delete('product_serials', where: where, whereArgs: args);
          } else if ((await t.query('product_serials', where: where, whereArgs: args)).isEmpty) {
            await t.insert('product_serials', {'prodId': l.productId, 'serial': n, 'sold': 0});
          }
        }
      }

      for (final i in installments) {
        await t.insert('installments', {
          'inv_id': invId, 'client_id': partyId, 'dueDate': i.$1.toIso8601String(),
          'amount': i.$2, 'paid': 0, 'isPaid': 0,
        });
      }
      if (replaces != null) {
        // an edit may pass through negative stock, but must not end there
        for (final id in touched) {
          final r = await t.query('products', where: '_id = ?', whereArgs: [id]);
          if (r.isNotEmpty && (r.first['isServProd'] ?? 0) != 1 && (r.first['quantity'] as num) < -1e-6) {
            throw 'لا يمكن التعديل: كمية ${r.first['name']} بالمخزن لا تكفي';
          }
        }
      }
      final label = '${isReturn ? 'مردود ' : 'فاتورة '}${kind.title}';
      if (partyId != null) {
        await _party(t, kind, partyId, (tot.total - paid) * sign, label, billNum: invNum, invId: invId, boxId: boxId, payMeth: payMeth);
      }
      if (paid > 0) {
        final cashIn = sale != isReturn;
        await _box(t, boxId, cashIn ? paid : -paid, '$label رقم $invNum', notes, method: payMeth);
      }
      return invId;
    });
  }

  /// Cancels a saved invoice: stock, box and party balance go back.
  /// The average purchase price and bought serial numbers are left as they are.
  /// The row is kept with isArchived = 2, so "unarchive all" does not bring it back.
  static Future<void> deleteInvoice(Kind kind, int invId) async {
    final d = await Db.get();
    await d.transaction((t) => _cancel(t, kind, invId));
  }

  static Future<void> _cancel(DatabaseExecutor t, Kind kind, int invId, {bool editing = false}) async {
      final r = await t.query(kind.invTable, where: '_id = ? AND (isArchived IS NULL OR isArchived = 0)', whereArgs: [invId]);
      if (r.isEmpty) throw 'الفاتورة غير موجودة';
      final inv = r.first;
      final sale = kind == Kind.sale;
      final isReturn = inv['returnedinvoice'] == 1;
      final stockUp = sale == isReturn;
      final label = '${isReturn ? 'مردود ' : 'فاتورة '}${kind.title}';
      final number = inv['invoiceNum'];

      for (final l in await t.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [invId])) {
        final id = l['product_id'] as int?;
        if (id == null) continue;
        for (final n in '${l['serials'] ?? ''}'.split('\n').where((e) => e.isNotEmpty)) {
          const where = 'prodId = ? AND serial = ?';
          if (sale) {
            await t.update('product_serials', {'sold': isReturn ? 1 : 0}, where: where, whereArgs: [id, n]);
          } else if (editing && !isReturn) {
            // the edited purchase writes its own list again
            await t.delete('product_serials', where: '$where AND sold = 0', whereArgs: [id, n]);
          }
        }
        final p = await t.query('products', where: '_id = ?', whereArgs: [id]);
        if (p.isEmpty || (p.first['isServProd'] ?? 0) == 1) continue;
        final moved = ((l['quantity'] as num).toDouble() + ((l['bonus'] as num?) ?? 0)) * ((l['unitQty'] as num?) ?? 1);
        final have = (p.first['quantity'] as num).toDouble();
        if (!editing && stockUp && have < moved - 1e-6) throw 'لا يمكن الحذف: كمية ${p.first['name']} بالمخزن لا تكفي';
        final back = <String, Object?>{'quantity': snap(stockUp ? have - moved : have + moved)};
        // take this purchase out of the average cost before it is added again
        if (editing && kind == Kind.buy && !isReturn && Prefs.b('avgCost', true) && have - moved > 1e-6) {
          final cost = (have * (p.first['buyprice'] as num).toDouble() - (l['total'] as num).toDouble()) / (have - moved);
          if (cost > 0) back['buyprice'] = cost;
        }
        await t.update('products', back, where: '_id = ?', whereArgs: [id]);
        await _stock(t, id, (p.first['storageN'] as String?) ?? 'المخزن الرئيسي', stockUp ? -moved : moved);
        await t.update('product_traffic', {'isArchived': 2}, where: 'prodId = ? AND invoiceNum = ? AND process = ?',
            whereArgs: [id, number, '${isReturn ? 'مردود ' : ''}${kind.title}']);
      }

      final total = (inv['total'] as num).toDouble(), paid = (inv['prepayment'] as num).toDouble();
      final party = inv['client_id'] as int?;
      final boxId = inv['boxId'] as int;
      if (party != null) {
        await _party(t, kind, party, -(total - paid) * (isReturn ? -1 : 1), 'حذف $label', billNum: number as int?, invId: invId, boxId: boxId);
      }
      if (paid > 0) {
        await _box(t, boxId, sale != isReturn ? -paid : paid, 'حذف $label رقم $number', null);
      }
      if (sale) await t.delete('installments', where: 'inv_id = ?', whereArgs: [invId]);
      await t.update(kind.invTable, {'isArchived': 2}, where: '_id = ?', whereArgs: [invId]);
      await t.update(kind.transTable, {'isArchived': 2}, where: 'invoice_id = ?', whereArgs: [invId]);
  }

  // ---------- stores ----------
  static Future<void> _stock(DatabaseExecutor t, int prodId, String storage, double delta) async {
    final r = await t.query('product_stock', where: 'prodId = ? AND storage = ?', whereArgs: [prodId, storage]);
    if (r.isEmpty) {
      await t.insert('product_stock', {'prodId': prodId, 'storage': storage, 'qty': delta});
    } else {
      await t.update('product_stock', {'qty': (r.first['qty'] as num).toDouble() + delta},
          where: '_id = ?', whereArgs: [r.first['_id']]);
    }
  }

  /// kind: transfer | supply | issue
  /// One store operation (transfer / supply / issue / damage) over several products.
  /// With no [from]/[to] each product uses its own store. Damage can book its cost
  /// as an expense of [boxId].
  static Future<void> storeMove(String kind, String? from, String? to, String? notes, List<Line> lines, {bool deduct = true, int? boxId}) async {
    if (lines.isEmpty) throw 'أضف صنفًا واحدًا على الأقل';
    final d = await Db.get();
    await d.transaction((t) async {
      final c = await t.rawQuery('SELECT COALESCE(MAX(opNo),0)+1 AS n FROM store_moves');
      final opNo = (c.first['n'] as num).toInt();
      final time = nowIso();
      var total = 0.0;
      for (final l in lines) {
        final id = l.productId!;
        var src = from, dst = to;
        var cost = 0.0;
        if (kind == 'transfer') {
          final have = await t.query('product_stock', where: 'prodId = ? AND storage = ?', whereArgs: [id, from]);
          final q = have.isEmpty ? 0.0 : (have.first['qty'] as num).toDouble();
          if (q < l.qty - 1e-6) throw 'الكمية في المخزن المحوّل منه لا تكفي: ${l.name}';
          await _stock(t, id, from!, -l.qty);
          await _stock(t, id, to!, l.qty);
        } else {
          final r = (await t.query('products', where: '_id = ?', whereArgs: [id])).first;
          final own = (r['storageN'] as String?) ?? 'المخزن الرئيسي';
          final cur = (r['quantity'] as num).toDouble();
          final sign = kind == 'supply' ? 1 : -1;
          if (kind == 'supply') {
            dst = to ?? own;
          } else {
            src = from ?? own;
          }
          if (kind == 'damage') {
            cost = l.qty * ((r['buyprice'] as num?)?.toDouble() ?? 0);
            total += cost;
          }
          if (deduct || kind != 'issue') {
            if (sign < 0 && cur < l.qty - 1e-6) throw 'الكمية بالمخزن لا تكفي';
            await _stock(t, id, (kind == 'supply' ? dst : src)!, sign * l.qty);
            await t.update('products', {'quantity': snap(cur + sign * l.qty)}, where: '_id = ?', whereArgs: [id]);
          }
        }
        await t.insert('store_moves', {
          'kind': kind, 'fromStore': src, 'toStore': dst, 'notes': notes, 'time': time,
          'prodId': id, 'prodName': l.name, 'qty': l.qty, 'opNo': opNo, 'cost': cost,
        });
      }
      if (kind == 'damage' && boxId != null && total > 0) {
        final why = 'خسائر إتلاف${notes == null || notes.isEmpty ? '' : ': $notes'}';
        await t.insert('expenses', {'money': total, 'time': time, 'isArchived': 0, 'boxId': boxId, 'notes': why});
        await _box(t, boxId, -total, 'مصروف', why, time: time);
        // the loss also shows in its own account among the employees and accounts
        const account = 'تكلفة الأصناف التالفة';
        final have = await t.query('employee', columns: ['_id'], where: 'isEmp = 0 AND name = ?', whereArgs: [account], limit: 1);
        final accountId = have.isNotEmpty ? have.first['_id'] as int : await t.insert('employee', {'isEmp': 0, 'name': account, 'created': time});
        // no second expense and no second cash movement: only the statement line
        await t.insert('employeeTrans', {
          'boxId': boxId, 'money': total, 'notes': 'إتلاف الأصناف رقم العملية $opNo${notes == null || notes.isEmpty ? '' : ' : $notes'}',
          'isArchived': 0, 'time': time, 'isAbsent': 0, 'employeeId': accountId,
        });
      }
    });
  }

  static Future<void> bumpPrices(String? company, double percent, bool increase) async {
    final d = await Db.get();
    final f = 1 + (increase ? percent : -percent) / 100;
    await d.rawUpdate(
        'UPDATE products SET price = price * ?, price_1 = price_1 * ?, price_2 = price_2 * ?, price_3 = price_3 * ? ${company == null ? '' : 'WHERE company = ?'}',
        [f, f, f, f, if (company != null) company]);
  }

  // ---------- expenses & employees ----------
  static Future<void> addExpense(double amount, String notes, int boxId, {DateTime? date, int? method}) async {
    final d = await Db.get();
    final time = _onDay(date);
    await d.transaction((t) async {
      await t.insert('expenses', {'money': amount, 'time': time, 'isArchived': 0, 'boxId': boxId, 'notes': notes});
      await _box(t, boxId, -amount, 'مصروف', notes, time: time, method: method);
    });
  }

  /// Positive [amount] pays the employee, negative receives money from them.
  static Future<void> employeePay(int empId, double amount, int boxId, String? notes, {DateTime? date}) async {
    final d = await Db.get();
    final time = _onDay(date);
    await d.transaction((t) async {
      await t.insert('employeeTrans', {
        'boxId': boxId, 'money': amount, 'notes': notes, 'isArchived': 0,
        'time': time, 'isAbsent': 0, 'employeeId': empId,
      });
      await _box(t, boxId, -amount, amount > 0 ? 'سحبية موظف' : 'قبض من موظف', notes, time: time);
      if (amount > 0) {
        final e = await t.query('employee', where: '_id = ?', whereArgs: [empId]);
        final name = e.isEmpty ? '' : '${e.first['name']}';
        // salaries count as expenses, as in the expenses report of the original
        await t.insert('expenses', {'money': amount, 'time': time, 'isArchived': 0, 'boxId': boxId, 'notes': 'مصروف : للموظف : $name${(notes ?? '').isEmpty ? '' : ' : $notes'}'});
      }
    });
  }

  /// A day of absence; [deduction] is taken off the salary due and moves no cash.
  static Future<void> employeeAbsent(int empId, {String notes = '', double deduction = 0, DateTime? date}) async {
    final d = await Db.get();
    await d.insert('employeeTrans', {
      'money': deduction, 'notes': notes, 'isArchived': 0, 'time': _onDay(date), 'isAbsent': 1, 'employeeId': empId,
    });
  }

  // ---------- reports ----------
  /// [boxId] limits the period figures to one money box; debts and capital stay company-wide.
  static Future<Map<String, double>> summary(DateTime from, DateTime to, {int? boxId}) async {
    final d = await Db.get();
    final a = from.toIso8601String(), b = to.add(const Duration(days: 1)).toIso8601String();
    Future<double> sum(String sql) async {
      final r = await d.rawQuery(sql, [a, b]);
      return (r.first.values.first as num?)?.toDouble() ?? 0;
    }
    final act = '(isArchived IS NULL OR isArchived = 0) AND time >= ? AND time < ?${boxId == null ? '' : ' AND boxId = ${boxId.toInt()}'}';
    final sales = await sum('SELECT SUM(total) FROM saleinvoices WHERE returnedinvoice=0 AND $act');
    final saleRet = await sum('SELECT SUM(total) FROM saleinvoices WHERE returnedinvoice=1 AND $act');
    final buys = await sum('SELECT SUM(total) FROM buyinvoices WHERE returnedinvoice=0 AND $act');
    final buyRet = await sum('SELECT SUM(total) FROM buyinvoices WHERE returnedinvoice=1 AND $act');
    final profit = await sum('SELECT SUM(profit) FROM saleinvoices WHERE returnedinvoice=0 AND $act');
    final profitRet = await sum('SELECT SUM(profit) FROM saleinvoices WHERE returnedinvoice=1 AND $act');
    final saleTax = await sum('SELECT SUM(tax) FROM saleinvoices WHERE returnedinvoice=0 AND $act');
    final saleTaxRet = await sum('SELECT SUM(tax) FROM saleinvoices WHERE returnedinvoice=1 AND $act');
    final buyTax = await sum('SELECT SUM(tax) FROM buyinvoices WHERE returnedinvoice=0 AND $act');
    final buyTaxRet = await sum('SELECT SUM(tax) FROM buyinvoices WHERE returnedinvoice=1 AND $act');
    final exp = await sum('SELECT SUM(money) FROM expenses WHERE $act');
    final service = await sum('SELECT SUM(amount) FROM service_orders WHERE ${act.replaceAll('time ', 'paidAt ')}');
    final onClients = (await d.rawQuery('SELECT SUM(totalremainOne) s FROM clients')).first['s'] as num?;
    final forSuppliers = (await d.rawQuery('SELECT SUM(totalremainOne) s FROM suppliers')).first['s'] as num?;
    final capCost = (await d.rawQuery('SELECT SUM(buyprice*quantity) s FROM products WHERE isServProd IS NOT 1')).first['s'] as num?;
    final capSale = (await d.rawQuery('SELECT SUM(price*quantity) s FROM products WHERE isServProd IS NOT 1')).first['s'] as num?;
    return {
      'sales': sales - saleRet, 'buys': buys - buyRet, 'expenses': exp,
      'saleReturns': saleRet, 'buyReturns': buyRet,
      'salesCost': (sales - saleRet) - (saleTax - saleTaxRet) - (profit - profitRet),
      'grossProfit': profit - profitRet, 'netProfit': profit - profitRet + service - exp, 'maintenance': service,
      'saleTax': saleTax - saleTaxRet, 'buyTax': buyTax - buyTaxRet,
      'taxDue': (saleTax - saleTaxRet) - (buyTax - buyTaxRet),
      'onClients': onClients?.toDouble() ?? 0, 'forSuppliers': forSuppliers?.toDouble() ?? 0,
      'capitalCost': capCost?.toDouble() ?? 0, 'capitalSale': capSale?.toDouble() ?? 0,
    };
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}
