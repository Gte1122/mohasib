import 'boxes_screen.dart';
import 'package:flutter/material.dart';
import '../app_feedback.dart';
import '../db.dart';
import '../money_words.dart';
import '../prefs.dart';
import '../services.dart';
import '../sound_service.dart';
import '../ui.dart';
import '../widgets.dart';

/// Moves a balance from one client or supplier account to another.
class AccountTransferScreen extends StatefulWidget {
  const AccountTransferScreen({super.key});
  @override
  State<AccountTransferScreen> createState() => _AccountTransferScreenState();
}

class _AccountTransferScreenState extends State<AccountTransferScreen> {
  static const modes = [('من عميل إلى عميل', Kind.sale, Kind.sale), ('من عميل إلى مورد', Kind.sale, Kind.buy), ('من مورد إلى مورد', Kind.buy, Kind.buy), ('من مورد إلى عميل', Kind.buy, Kind.sale)];
  int mode = 0;
  String currency = Prefs.currency;
  Map<Kind, List<Map<String, Object?>>> parties = {Kind.sale: [], Kind.buy: []};
  Map<String, Object?>? from, to;
  final fromName = TextEditingController(), toName = TextEditingController(), amount = TextEditingController(), notes = TextEditingController();
  DateTime date = DateTime.now();

  Kind get fromKind => modes[mode].$2;
  Kind get toKind => modes[mode].$3;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final found = {for (final k in const [Kind.sale, Kind.buy]) k: await d.query(k.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name')};
    final found2 = await activeCurrencies();
    if (mounted) {
      setState(() {
        parties = found;
        active = found2;
      });
    }
  }

  List<String> active = [Prefs.currency];

  /// Those the source account deals in; empty until one is chosen.
  List<String> get currencies => from == null
      ? const []
      : [
          for (final c in active)
            if (c == Prefs.currency || c == from!['cur2'] || c == from!['cur3']) c
        ];

  /// The balance in the chosen currency, or null when the account does not hold it.
  num? balance(Map<String, Object?> p) {
    if (currency == Prefs.currency) return (p['totalremainOne'] as num?) ?? 0;
    for (final s in const [2, 3]) {
      if (p['cur$s'] == currency) return (p['bal$s'] as num?) ?? 0;
    }
    return null;
  }

  Widget side(String title, Color color, Kind k, TextEditingController c, Map<String, Object?>? chosen, void Function(Map<String, Object?>?) set) {
    final who = k == Kind.sale ? 'العميل' : 'المورد';
    final q = c.text.trim();
    final value = chosen == null ? null : balance(chosen);
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$title $who', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
            WField(c: c, hint: 'ابحث باسم $who', center: true, onChanged: (_) => setState(() => set(null))),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${k == Kind.sale ? 'الرصيد عليه' : 'الرصيد له'}${value == null ? '' : ' (${currencySymbol(currency)})'}', style: const TextStyle(color: Colors.white, fontSize: 12)),
            WField(c: TextEditingController(text: value == null ? '' : money(value)), readOnly: true, center: true),
          ]),
        ),
      ]),
      // names appear once a letter is typed
      if (chosen == null && q.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 2),
          constraints: const BoxConstraints(maxHeight: 180),
          decoration: BoxDecoration(color: C.blue, borderRadius: BorderRadius.circular(12)),
          child: SingleChildScrollView(
            child: Column(children: [
              for (final p in parties[k]!.where((p) => '${p['name']}'.contains(q))) ...[
                InkWell(
                  onTap: () => setState(() {
                    set(p);
                    c.text = '${p['name']}';
                    if (!currencies.contains(currency)) currency = Prefs.currency;
                    FocusScope.of(context).unfocus();
                  }),
                  child: Padding(padding: const EdgeInsets.all(10), child: SizedBox(width: double.infinity, child: Text('${p['name']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))),
                ),
                const Divider(height: 1, color: Colors.white24, indent: 10, endIndent: 10),
              ],
            ]),
          ),
        ),
    ]);
  }

  Future<void> run() async {
    final value = num0(amount.text).toDouble();
    if (from == null || to == null) return fail(context, 'اختر الحسابين');
    if (fromKind == toKind && from!['_id'] == to!['_id']) return fail(context, 'اختر حسابين مختلفين');
    if (value <= 0) return fail(context, 'أدخل المبلغ');
    if (balance(from!) == null || balance(to!) == null) return fail(context, 'أحد الحسابين لا يتعامل بعملة $currency');
    if (!await appDialog(context, 'إتمام العملية', content: Text('تحويل ${money(value)} $currency من ${from!['name']} إلى ${to!['name']}', textAlign: TextAlign.center))) return;
    await Svc.transferBalance(fromKind, from!['_id'] as int, toKind, to!['_id'] as int, amount: value, currency: currency, notes: notes.text.trim(), date: date);
    SoundService.scan();
    from = to = null;
    for (final c in [fromName, toName, amount, notes]) {
      c.clear();
    }
    await load();
    if (mounted) await AppFeedback.success(context, 'تمت العملية بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final value = num0(amount.text);
    final fils = ((value - value.floor()) * 100).round();
    return AppPage(
      title: 'التحويل بين الحسابات',
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: C.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var row = 0; row < 2; row++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              for (var i = row * 2; i < row * 2 + 2; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GradBtn(modes[i].$1, height: 40, width: double.infinity, outlined: mode != i, on: mode == i, onTap: () => setState(() {
                          mode = i;
                          from = to = null;
                          currency = Prefs.currency;
                          fromName.clear();
                          toName.clear();
                        })),
                  ),
                ),
            ]),
          ),
        Row(children: [
          const Text('العملة : ', style: TextStyle(color: Colors.white)),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [C.blue, C.blue2]), border: Border.all(color: Colors.white54), borderRadius: BorderRadius.circular(22)),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: from == null ? null : currency,
                  isExpanded: true,
                  isDense: true,
                  iconEnabledColor: Colors.white,
                  dropdownColor: C.blue2,
                  disabledHint: Center(child: Text('ابحث عن ${fromKind == Kind.sale ? 'عميل' : 'مورد'} أولًا', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold))),
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                  items: [for (final c in currencies) DropdownMenuItem(value: c, child: Center(child: Text('$c   ${currencySymbol(c)}')))],
                  onChanged: from == null ? null : (v) => setState(() => currency = v!),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        side('من حساب', const Color(0xFFEF9A9A), fromKind, fromName, from, (p) => from = p),
        const SizedBox(height: 10),
        side('إلى حساب', const Color(0xFF81C784), toKind, toName, to, (p) => to = p),
        const SizedBox(height: 18),
        WField(c: amount, hint: 'المبلغ', number: true, center: true, suffix: from == null ? null : Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text(currencySymbol(currency), style: const TextStyle(color: Color(0xFF00ACC1), fontWeight: FontWeight.bold))), onChanged: (_) => setState(() {})),
        if (value > 0)
          Text("'${moneyWords(value)} $currency${fils > 0 ? ' و${moneyWords(fils)} فلس' : ''}'", textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 12)),
        const SizedBox(height: 8),
        WField(c: notes, hint: 'البيان', center: true),
        const SizedBox(height: 10),
        Center(
          child: GradBtn('${date.day}-${date.month}-${date.year}   ${date.hour % 12 == 0 ? 12 : date.hour % 12}:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'ص' : 'م'}', width: 220, height: 38, onTap: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d != null && mounted) setState(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
          }),
        ),
        const SizedBox(height: 12),
        GradBtn('إتمام عملية التحويل', height: 44, width: double.infinity, onTap: run),
          ]),
        ),
      ]),
    );
  }
}
