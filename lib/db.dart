import 'dart:convert';
import 'prefs.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite layer. Table/column names follow the schema recovered from the
/// original app's compiled code so the data model stays familiar.
class Db {
  static Database? _db;

  static String _file(String company) => company.isEmpty ? 'mohasib.db' : 'mohasib_$company.db';
  /// Writes the settings into the database so that a copy of the file carries them.
  static Future<void> packPrefs() async {
    final d = await get();
    await d.execute('CREATE TABLE IF NOT EXISTS app_prefs (k TEXT PRIMARY KEY, v TEXT)');
    await d.delete('app_prefs');
    for (final e in Prefs.export().entries) {
      await d.insert('app_prefs', {'k': e.key, 'v': jsonEncode(e.value)});
    }
  }

  /// Applies the settings found in a restored file; older backups have none.
  static Future<void> unpackPrefs() async {
    final d = await get();
    if ((await d.query('sqlite_master', where: "name = 'app_prefs'")).isEmpty) return;
    await Prefs.restore({for (final r in await d.query('app_prefs')) '${r['k']}': jsonDecode('${r['v']}')});
  }

  static Future<String> filePath() async => p.join(await getDatabasesPath(), _file(Prefs.company));
  static Future<void> deleteCompany(String id) async => deleteDatabase(p.join(await getDatabasesPath(), _file(id)));

  static Future<Database> get() async =>
      _db ??= await openDatabase(
        await filePath(),
        version: 2,
        onCreate: (d, v) async {
          await _create(d, v);
          await _v2(d, fresh: true);
        },
        onUpgrade: (d, o, n) async {
          if (o < 2) await _v2(d, fresh: false);
        },
        onOpen: (d) async {
          await d.execute('CREATE TABLE IF NOT EXISTS product_serials (_id INTEGER PRIMARY KEY AUTOINCREMENT, prodId INTEGER, serial TEXT, sold INTEGER DEFAULT 0)');
          await d.execute('CREATE TABLE IF NOT EXISTS attendance (_id INTEGER PRIMARY KEY AUTOINCREMENT, employeeId INTEGER, day TEXT, inTime TEXT, outTime TEXT, shift INTEGER)');
          final cols = await d.rawQuery('PRAGMA table_info(products)');
          if (!cols.any((c) => c['name'] == 'image')) await d.execute('ALTER TABLE products ADD COLUMN image TEXT');
          for (final (table, col) in const [
            ('saleinvoicestrans', 'unitQty REAL'),
            ('buyinvoicestrans', 'unitQty REAL'),
            ('suppliers', 'commercialNo TEXT'),
            ('suppliers', 'notifyVia TEXT'),
            ('employee', 'notifyVia TEXT'),
            ('employee', 'empCode TEXT'),
            ('employee', 'perms TEXT'),
            ('employee', 'created TEXT'),
            ('saleinvoicestrans', 'bonus REAL'),
            ('buyinvoicestrans', 'bonus REAL'),
            ('suppliers', 'cur2 TEXT'),
            ('suppliers', 'bal2 REAL'),
            ('suppliers', 'cur3 TEXT'),
            ('suppliers', 'bal3 REAL'),
            ('clients', 'commercialNo TEXT'),
            ('clients', 'notifyVia TEXT'),
            ('clients', 'cur2 TEXT'),
            ('clients', 'bal2 REAL'),
            ('clients', 'cur3 TEXT'),
            ('clients', 'bal3 REAL'),
            ('clientstrans', 'payMeth INTEGER'),
            ('suppliertrans', 'payMeth INTEGER'),
            ('products', 'unitDesc INTEGER'),
            ('products', 'defUnit INTEGER'),
            ('products', 'consumerPrice REAL'),
            ('products', 'consumerPct REAL'),
            ('products', 'buyTaxed INTEGER'),
            ('saleinvoices', 'origInv INTEGER'),
            ('buyinvoices', 'origInv INTEGER'),
            ('products', 'unit1Qty REAL'),
            ('saleinvoicestrans', 'serials TEXT'),
            ('buyinvoicestrans', 'expiry TEXT'),
            ('buyinvoicestrans', 'serials TEXT'),
            ('store_moves', 'opNo INTEGER'),
            ('store_moves', 'cost REAL'),
            ('service_orders', 'type TEXT'),
            ('service_orders', 'amount REAL'),
            ('service_orders', 'paidAt TEXT'),
            ('service_orders', 'boxId INTEGER'),
            ('service_orders', 'isArchived BOOLEAN'),
            ('service_orders', 'dueDate TEXT'),
            ('service_orders', 'clientId INTEGER'),
            ('service_orders', 'currency TEXT'),
          ]) {
            final have = await d.rawQuery('PRAGMA table_info($table)');
            if (!have.any((c) => c['name'] == col.split(' ').first)) await d.execute('ALTER TABLE $table ADD COLUMN $col');
          }
        },
      );

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static const _invoiceCols = '''
    _id INTEGER PRIMARY KEY AUTOINCREMENT,
    boxId INTEGER, tax REAL, cashier TEXT, notes TEXT, isArchived BOOLEAN,
    isIncTax BOOLEAN, invoiceNum INTEGER, client_id INTEGER,
    type BOOLEAN NOT NULL, returnedinvoice BOOLEAN NOT NULL,
    prepayment REAL NOT NULL, total REAL NOT NULL, profit REAL,
    time TEXT NOT NULL, name TEXT, currency TEXT, cliTaxNum TEXT,
    payMeth INTEGER, discounttype INTEGER, discount REAL''';

  static const _transCols = '''
    _id INTEGER PRIMARY KEY AUTOINCREMENT,
    prodBarcode TEXT, storageName TEXT, unitName TEXT,
    returnedinvoice BOOLEAN NOT NULL, isArchived BOOLEAN,
    brandname TEXT NOT NULL, quantity REAL NOT NULL, price REAL NOT NULL,
    profit REAL, total REAL NOT NULL, time TEXT, tax REAL, taxPrecen REAL,
    batchNum TEXT, invoice_id INTEGER, product_id INTEGER''';

  static Future<void> _create(Database d, int v) async {
    final stmts = <String>[
      'CREATE TABLE moneyboxes (_id INTEGER PRIMARY KEY AUTOINCREMENT, currency TEXT, name TEXT, total REAL)',
      '''CREATE TABLE moneybox (_id INTEGER PRIMARY KEY AUTOINCREMENT, process TEXT,
         money REAL NOT NULL, moneyafter REAL NOT NULL, time TEXT, isArchived BOOLEAN,
         payMethod INTEGER, notes TEXT, boxId INTEGER)''',
      'CREATE TABLE product_category (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, time TEXT NOT NULL)',
      'CREATE TABLE product_storage (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, time TEXT NOT NULL)',
      'CREATE TABLE product_units (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, time TEXT NOT NULL)',
      '''CREATE TABLE products (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
         notes TEXT, category TEXT, storageN TEXT, currency TEXT, barcode TEXT,
         buyprice REAL NOT NULL, price REAL NOT NULL, price_1 REAL NOT NULL, price_2 REAL NOT NULL,
         price_3 REAL NOT NULL, quantity REAL NOT NULL, unit TEXT, minQty REAL,
         taxValue REAL, isServProd BOOLEAN, time TEXT NOT NULL, expairy TEXT)''',
      '''CREATE TABLE product_traffic (_id INTEGER PRIMARY KEY AUTOINCREMENT, isArchived BOOLEAN,
         isIn BOOLEAN, prodId INTEGER, accountName TEXT, invoiceNum INTEGER, time TEXT,
         process TEXT, price REAL, tax REAL, quantity REAL, prodUnit TEXT, total REAL, storageName TEXT)''',
      '''CREATE TABLE clients (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
         address TEXT, phone TEXT, notes TEXT, totalremainOne REAL, money_limitOne REAL,
         cliTaxNum TEXT, lastTransaction TEXT, isArchived BOOLEAN, time TEXT NOT NULL)''',
      '''CREATE TABLE suppliers (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
         address TEXT, phone TEXT, notes TEXT, totalremainOne REAL,
         suppTaxNum TEXT, lastTransaction TEXT, isArchived BOOLEAN, time TEXT NOT NULL)''',
      '''CREATE TABLE clientstrans (_id INTEGER PRIMARY KEY AUTOINCREMENT, process TEXT NOT NULL,
         forHim REAL, onHim REAL, time TEXT NOT NULL, billnum INTEGER, totalOnHim REAL,
         client_id INTEGER, inv_id INTEGER, boxId INTEGER, notes TEXT, isArchived BOOLEAN, currency TEXT)''',
      '''CREATE TABLE suppliertrans (_id INTEGER PRIMARY KEY AUTOINCREMENT, process TEXT NOT NULL,
         forHim REAL, onHim REAL, time TEXT NOT NULL, billnum INTEGER, totalForHim REAL,
         supplier_id INTEGER, inv_id INTEGER, boxId INTEGER, notes TEXT, isArchived BOOLEAN, currency TEXT)''',
      'CREATE TABLE saleinvoices ($_invoiceCols)',
      'CREATE TABLE buyinvoices ($_invoiceCols)',
      'CREATE TABLE saleinvoicestrans ($_transCols)',
      'CREATE TABLE buyinvoicestrans ($_transCols)',
      '''CREATE TABLE expenses (_id INTEGER PRIMARY KEY AUTOINCREMENT, money REAL NOT NULL,
         time TEXT NOT NULL, isArchived BOOLEAN, boxId INTEGER, notes TEXT NOT NULL)''',
      '''CREATE TABLE employee (_id INTEGER PRIMARY KEY AUTOINCREMENT, isEmp BOOLEAN, name TEXT,
         notes TEXT, phone TEXT, currency TEXT, salary REAL)''',
      '''CREATE TABLE employeeTrans (_id INTEGER PRIMARY KEY AUTOINCREMENT, boxId INTEGER, money REAL,
         notes TEXT, isArchived BOOLEAN, time TEXT NOT NULL, isAbsent BOOLEAN NOT NULL, employeeId INTEGER)''',
      '''CREATE TABLE purchase_orders (_id INTEGER PRIMARY KEY AUTOINCREMENT, productName TEXT NOT NULL,
         notes TEXT, quantity TEXT, clientName TEXT, time TEXT NOT NULL)''',
    ];
    for (final s in stmts) {
      await d.execute(s);
    }
    final now = DateTime.now().toIso8601String();
    await d.insert('moneyboxes', {'name': 'الصندوق الرئيسي', 'currency': '', 'total': 0});
    await d.insert('product_storage', {'name': 'المخزن الرئيسي', 'time': now});
    for (final u in ['قطعة', 'كرتون', 'كيلو', 'متر']) {
      await d.insert('product_units', {'name': u, 'time': now});
    }
  }

  /// v2: companies, per-store stock, store movements, instalments, service orders.
  static Future<void> _v2(Database d, {required bool fresh}) async {
    const stmts = [
      'ALTER TABLE products ADD COLUMN company TEXT',
      'ALTER TABLE products ADD COLUMN details TEXT',
      'ALTER TABLE products ADD COLUMN batchNum TEXT',
      'ALTER TABLE products ADD COLUMN unit2 TEXT',
      'ALTER TABLE products ADD COLUMN unit3 TEXT',
      'ALTER TABLE products ADD COLUMN unit2Qty REAL',
      'ALTER TABLE products ADD COLUMN unit3Qty REAL',
      'ALTER TABLE products ADD COLUMN isTaxed BOOLEAN',
      'ALTER TABLE products ADD COLUMN useSerial BOOLEAN',
      'CREATE TABLE product_company (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, time TEXT NOT NULL)',
      'CREATE TABLE product_stock (_id INTEGER PRIMARY KEY AUTOINCREMENT, prodId INTEGER NOT NULL, storage TEXT NOT NULL, qty REAL NOT NULL)',
      '''CREATE TABLE store_moves (_id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, fromStore TEXT,
         toStore TEXT, notes TEXT, time TEXT NOT NULL, prodId INTEGER, prodName TEXT, qty REAL)''',
      '''CREATE TABLE installments (_id INTEGER PRIMARY KEY AUTOINCREMENT, inv_id INTEGER, client_id INTEGER,
         dueDate TEXT NOT NULL, amount REAL NOT NULL, paid REAL NOT NULL, isPaid BOOLEAN NOT NULL)''',
      '''CREATE TABLE service_orders (_id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT NOT NULL, name TEXT NOT NULL,
         phone TEXT, address TEXT, notes TEXT, balance REAL, limitDebt REAL, commercialNo TEXT,
         notifyVia TEXT, status TEXT, time TEXT NOT NULL)''',
      'CREATE TABLE accounts (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)',
      'CREATE TABLE currencies (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, rate REAL NOT NULL)',
    ];
    for (final s in stmts) {
      await d.execute(s);
    }
    await d.insert('currencies', {'name': 'ريال يمني', 'rate': 1});
    await d.insert('currencies', {'name': 'ريال سعودي', 'rate': 1});
    await d.insert('currencies', {'name': 'دولار', 'rate': 1});
    if (!fresh) {
      await d.execute(
          "INSERT INTO product_stock(prodId, storage, qty) SELECT _id, COALESCE(storageN,'المخزن الرئيسي'), quantity FROM products");
    }
  }
}
