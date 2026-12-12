import 'package:flutter/material.dart';
import '../db.dart';
import '../notify.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';

/// Clients (Kind.sale) or suppliers (Kind.buy).
class PartiesScreen extends StatefulWidget {
  final Kind kind;
  const PartiesScreen({super.key, required this.kind});
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  List<Map<String, Object?>> rows = [];
  String q = '';

  bool get isClient => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final r = await d.query(widget.kind.partyTable,
        where: '(isArchived IS NULL OR isArchived = 0) AND (name LIKE ? OR phone LIKE ?)',
        whereArgs: ['%$q%', '%$q%'],
        orderBy: 'name COLLATE NOCASE');
    if (mounted) setState(() => rows = r);
  }

  Future<void> edit([Map<String, Object?>? p]) async {
    final name = TextEditingController(text: '${p?['name'] ?? ''}');
    final phone = TextEditingController(text: '${p?['phone'] ?? ''}');
    final addr = TextEditingController(text: '${p?['address'] ?? ''}');
    final tax = TextEditingController(text: '${p?[isClient ? 'cliTaxNum' : 'suppTaxNum'] ?? ''}');
    final notes = TextEditingController(text: '${p?['notes'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(p == null ? 'إضافة ${widget.kind.partyLabel}' : 'تعديل ${widget.kind.partyLabel}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            field(name, 'الاسم'),
            field(phone, 'رقم الهاتف'),
            field(addr, 'العنوان'),
            field(tax, 'الرقم الضريبي'),
            field(notes, 'ملاحظات', lines: 2),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final d = await Db.get();
    final data = <String, Object?>{
      'name': name.text.trim(), 'phone': phone.text.trim(), 'address': addr.text.trim(),
      isClient ? 'cliTaxNum' : 'suppTaxNum': tax.text.trim(), 'notes': notes.text.trim(),
    };
    if (p == null) {
      await d.insert(widget.kind.partyTable, {...data, 'totalremainOne': 0, 'isArchived': 0, 'time': nowIso()});
    } else {
      await d.update(widget.kind.partyTable, data, where: '_id = ?', whereArgs: [p['_id']]);
    }
    load();
  }

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (a, e) => a + (((e['totalremainOne'] as num?) ?? 0)).toDouble());
    return AppPage(
      title: isClient ? 'العملاء' : 'الموردين',
      fab: FloatingActionButton(backgroundColor: C.blue, onPressed: () => edit(), child: const Icon(Icons.person_add, color: Colors.white)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: WField(hint: 'بحث بالاسم أو الهاتف', prefix: const Icon(Icons.search, color: Colors.black45), onChanged: (v) {
            q = v;
            load();
          }),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            Text(isClient ? 'إجمالي المتبقي عند العملاء:' : 'إجمالي المتبقي للموردين:'),
            const SizedBox(width: 6),
            Text(moneyC(total), style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
        ),
        THead(const ['الرصيد', 'الهاتف', 'الاسم'], flex: const [2, 2, 3]),
        Expanded(
          child: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final p = rows[i];
              final bal = (p['totalremainOne'] as num?)?.toDouble() ?? 0;
              return TRow([
                Text(money(bal), style: TextStyle(fontWeight: FontWeight.bold, color: bal > 0 ? Colors.red : Colors.green.shade800)),
                Text('${p['phone'] ?? ''}'),
                Text('${p['name']}'),
              ], flex: const [2, 2, 3], index: i, onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PartyDetail(kind: widget.kind, party: p, onEdit: () => edit(p))));
                load();
              });
            },
          ),
        ),
      ]),
    );
  }
}

class PartyDetail extends StatefulWidget {
  final Kind kind;
  final Map<String, Object?> party;
  final VoidCallback onEdit;
  const PartyDetail({super.key, required this.kind, required this.party, required this.onEdit});
  @override
  State<PartyDetail> createState() => _PartyDetailState();
}

class _PartyDetailState extends State<PartyDetail> {
  List<Map<String, Object?>> ledger = [];
  double balance = 0;
  /// Supplier balances in other currencies: (slot, currency, amount).
  List<(int, String, double)> foreign = [];
  bool get isClient => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final id = widget.party['_id'];
    final p = await d.query(widget.kind.partyTable, where: '_id = ?', whereArgs: [id]);
    final l = await d.query(widget.kind.ledgerTable, where: '${widget.kind.partyFk} = ?', whereArgs: [id], orderBy: '_id DESC');
    if (mounted) {
      setState(() {
        ledger = l;
        foreign = [
          if (!isClient && p.isNotEmpty)
            for (final s in const [2, 3])
              if (p.first['cur$s'] != null) (s, '${p.first['cur$s']}', (p.first['bal$s'] as num?)?.toDouble() ?? 0),
        ];
        balance = p.isEmpty ? 0 : ((p.first['totalremainOne'] as num?)?.toDouble() ?? 0);
      });
    }
  }

  Future<void> settle() async {
    final amount = TextEditingController();
    final notes = TextEditingController();
    int? boxId = await defaultBoxId();
    final boxes = await listBoxes();
    int slot = 1; // 1 = the main currency
    final boxAmount = TextEditingController();
    final d = await Db.get();
    final rates = {for (final r in await d.query('currencies')) '${r['name']}': (r['rate'] as num).toDouble()};
    void convert() {
      final f = foreign.where((f) => f.$1 == slot).firstOrNull;
      if (f != null) boxAmount.text = '${num0(amount.text) * (rates[f.$2] ?? 1)}';
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(isClient ? 'سند قبض' : 'سند صرف'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (foreign.isNotEmpty)
              DropdownButtonFormField<int>(
                value: slot,
                decoration: const InputDecoration(labelText: 'عملة الرصيد', isDense: true),
                items: [DropdownMenuItem(value: 1, child: Text(Prefs.currency)), for (final f in foreign) DropdownMenuItem(value: f.$1, child: Text(f.$2))],
                onChanged: (v) => set(() {
                  slot = v!;
                  convert();
                }),
              ),
            field(amount, 'المبلغ', number: true, onChanged: (_) => convert()),
            if (slot != 1) field(boxAmount, 'المخصوم من الصندوق بالـ${Prefs.currency}', number: true),
            DropdownButtonFormField<int>(
              value: boxId,
              decoration: const InputDecoration(labelText: 'الصندوق', isDense: true),
              items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}'))],
              onChanged: (v) => set(() => boxId = v),
            ),
            field(notes, 'ملاحظات'),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    final v = num0(amount.text);
    if (ok == true && v > 0 && boxId != null) {
      final id = widget.party['_id'] as int;
      if (slot == 1) {
        await Svc.settle(widget.kind, id, v, boxId!, notes: notes.text);
      } else {
        if (num0(boxAmount.text) <= 0) return;
        await Svc.settleForeign(id, slot, v, num0(boxAmount.text), boxId!, notes: notes.text);
      }
      await load();
      if (!isClient) await notifySupplierVoucher(id, v, slot);
    }
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: '${widget.party['name']}',
        actions: [
          IconButton(icon: const Icon(Icons.edit), onPressed: () {
            Navigator.pop(context);
            widget.onEdit();
          }),
        ],
        fab: FloatingActionButton.extended(
          backgroundColor: C.blue,
          onPressed: settle,
          icon: const Icon(Icons.payments),
          label: Text(isClient ? 'سند قبض' : 'سند صرف'),
        ),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: StatCard(isClient ? 'الرصيد عليه (مستحق لكم)' : 'الرصيد له (مستحق عليكم)', moneyC(balance),
                color: balance > 0 ? Colors.red : Colors.green),
          ),
          for (final f in foreign)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: StatCard('الرصيد له بالـ${f.$2}', '${money(f.$3)} ${f.$2}', color: f.$3 > 0 ? Colors.red : Colors.green),
            ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              itemCount: ledger.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = ledger[i];
                final up = ((isClient ? e['onHim'] : e['forHim']) as num?) ?? 0;
                final down = ((isClient ? e['forHim'] : e['onHim']) as num?) ?? 0;
                return ListTile(
                  dense: true,
                  title: Text('${e['process']}${e['billnum'] != null ? ' رقم ${e['billnum']}' : ''}${e['currency'] != null ? ' (${e['currency']})' : ''}'),
                  subtitle: Text(fmtDate('${e['time']}') + ((e['notes'] ?? '').toString().isEmpty ? '' : '  •  ${e['notes']}')),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (up > 0) Text('+${money(up)}', style: const TextStyle(color: Colors.red)),
                    if (down > 0) Text('-${money(down)}', style: const TextStyle(color: Colors.green)),
                    Text('الرصيد ${money((e[isClient ? 'totalOnHim' : 'totalForHim']) as num?)}', style: const TextStyle(fontSize: 11)),
                  ]),
                );
              },
            ),
          ),
        ]),
      );
}
