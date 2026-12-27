import 'db.dart';
import 'prefs.dart';
import 'services.dart';

/// The app starts with «ريال» as its main currency. When the main box was given a named
/// currency (say «ريال يمني»), that is the same money: adopt the name everywhere, once.
Future<void> adoptMainBoxCurrency() async {
  const unnamed = 'ريال';
  if (Prefs.currency != unnamed) return;
  final d = await Db.get();
  final box = await d.query('moneyboxes', orderBy: '_id', limit: 1);
  final name = box.isEmpty ? '' : '${box.first['currency'] ?? ''}';
  if (name.isEmpty || name == unnamed) return;
  await d.transaction((t) async {
    for (final table in [Kind.sale.invTable, Kind.buy.invTable, 'products', 'employee', 'moneyboxes']) {
      await t.update(table, {'currency': name}, where: 'currency = ?', whereArgs: [unnamed]);
    }
    for (final k in const [Kind.sale, Kind.buy]) {
      // ledger lines in the main currency carry none
      await t.update(k.ledgerTable, {'currency': null}, where: 'currency = ? OR currency = ?', whereArgs: [unnamed, name]);
      // a party's second or third account in this currency joins the main balance
      for (final s in const [2, 3]) {
        await t.rawUpdate('UPDATE ${k.partyTable} SET totalremainOne = COALESCE(totalremainOne, 0) + COALESCE(bal$s, 0), bal$s = 0, cur$s = NULL WHERE cur$s = ?', [name]);
      }
    }
  });
  // exchange rates saved against the old name follow the new one
  final settings = Prefs.export();
  await Prefs.restore({
    for (final e in settings.entries)
      if (e.key.startsWith('fx_') && e.key.substring(3).split('|').contains(unnamed))
        pairKeyOf([for (final c in e.key.substring(3).split('|')) c == unnamed ? name : c]):
            '${e.value}'.startsWith('$unnamed;') ? '${e.value}'.replaceFirst(unnamed, name) : e.value,
  });
  Prefs.currency = name;
}

String pairKeyOf(List<String> pair) => 'fx_${(pair..sort()).join('|')}';
