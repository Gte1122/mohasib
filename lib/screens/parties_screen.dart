import '../voucher_pdf.dart';
import 'invoices_list.dart' show InvoiceDetail;
import 'home_icons.dart';
import '../xlsx.dart';
import '../open_file.dart';
import '../app_feedback.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db.dart';
import '../lock.dart';
import '../party_logic.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../services.dart';
import '../ui.dart';
import '../widgets.dart';
import 'party_form.dart';
import 'report_widgets.dart';
import 'voucher_dialog.dart';

Future<List<Map<String, Object?>>> _parties(Kind k) async =>
    (await Db.get()).query(k.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name COLLATE NOCASE');

Future<void> _addParty(BuildContext context, Kind k) async {
  if (!await guard(context, 'lockAddParty') || !context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => PartyForm(kind: k, stayOpen: true)));
}

String _day(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '—' : '${d.day}-${d.month}-${d.year}';
}

/// "المبالغ المتبقية عند العملاء / للموردين" (Kind.sale = clients).
class PartiesScreen extends StatefulWidget {
  final Kind kind;
  const PartiesScreen({super.key, required this.kind});
  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  List<Map<String, Object?>> rows = [];
  List<String> currencies = [Prefs.currency];
  String currency = Prefs.currency;
  String q = '';
  int sort = 0; // index in [sortNames]
  bool excel = false;
  static final sortNames = ['أعلى رصيد', 'أقل رصيد', ...partySorts.skip(3)];
  DateTimeRange? period;

  bool get client => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await _parties(widget.kind);
    final d = await Db.get();
    final cur = [for (final c in await d.query('currencies', orderBy: '_id')) '${c['name']}'];
    if (mounted) {
      setState(() {
        rows = r;
        currencies = [Prefs.currency, ...cur.where((c) => c != Prefs.currency)];
      });
    }
  }

  List<Map<String, Object?>> get shown {
    final found = rows.where((p) => '${p['name']}'.contains(q) && inPeriod(p['lastTransaction'])).toList();
    if (sort > 1) return sortParties(found, sort + 1);
    double of(Map<String, Object?> p) => balanceIn(p, currency, Prefs.currency);
    return found..sort((a, b) => sort == 0 ? of(b).compareTo(of(a)) : of(a).compareTo(of(b)));
  }

  bool inPeriod(Object? iso) {
    if (period == null) return true;
    final t = DateTime.tryParse('${iso ?? ''}');
    return t != null && !t.isBefore(period!.start) && t.isBefore(period!.end.add(const Duration(days: 1)));
  }

  Future<void> report({required bool preview, bool image = false}) async {
    final title = '${client ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين'} ($currency)';
    final header = <String>['آخر تعامل', client ? 'العميل' : 'المورد', 'المبلغ المتبقي'];
    final table = <List<String>>[
          for (final p in shown) [_day(p['lastTransaction']), '${p['name']}', money(balanceIn(p, currency, Prefs.currency))],
          ['', 'الإجمالي', money(shown.fold<double>(0, (a, p) => a + balanceIn(p, currency, Prefs.currency)))],
        ];
    if (!excel) return PdfService.report(title, header, table, preview: preview, image: image);
    final bytes = xlsxBytes([header, ...table]);
    if (preview) {
      await openWithApp(bytes, 'report.xlsx', xlsxMime);
    } else {
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: xlsxMime)], fileNameOverrides: ['report.xlsx']));
    }
  }

  void filter() => showDialog(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, set) => BlurDialog(
            title: 'فرز ${client ? 'العملاء' : 'الموردين'} حسب :',
            children: [
              for (var i = 0; i < sortNames.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GradBtn(sortNames[i], width: double.infinity, height: 34, outlined: true, on: sort == i, onTap: () {
                    setState(() => sort = i);
                    set(() {});
                  }),
                ),
              Row(children: [
                for (final (name, value) in const [('PDF', false), ('إكسل', true)])
                  Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn(name, height: 34, outlined: true, on: excel == value, onTap: () => set(() => excel = value)))),
              ]),
              const SizedBox(height: 6),
              Text(client ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين', style: const TextStyle(color: Colors.white38, fontSize: 12)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: GradBtn('فتح', height: 40, onTap: () => report(preview: true))),
                const SizedBox(width: 6),
                Expanded(child: GradBtn('مشاركة', height: 40, onTap: () => report(preview: false))),
              ]),
              const SizedBox(height: 10),
              if (!excel) GradBtn('مشاركة كصورة', width: double.infinity, height: 40, onTap: () => report(preview: false, image: true)),
            ],
          ),
        ),
      );

  void nextCurrency() {
    setState(() => currency = currencies[(currencies.indexOf(currency) + 1) % currencies.length]);
  }

  @override
  Widget build(BuildContext context) {
    final list = shown;
    final total = list.fold<double>(0, (a, p) => a + balanceIn(p, currency, Prefs.currency));
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(child: Text('${client ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين'} بالـ$currency', style: const TextStyle(fontSize: 14))),
        actions: [
          IconButton(tooltip: 'فرز', icon: const Icon(Icons.filter_alt), onPressed: filter),
          IconButton(tooltip: 'تغيير العملة', icon: const Icon(Icons.currency_exchange), onPressed: nextCurrency),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(client ? 'إجمالي المتبقي عند العملاء :' : 'إجمالي المتبقي للموردين :', style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
              child: Text('${money(total)} $currency', style: const TextStyle(color: Colors.black87, fontSize: 13)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: searchBox(client ? 'العميل' : 'المورد', (v) => setState(() => q = v)),
        ),
        PeriodBar(onChanged: (r) => setState(() => period = r)),
        THead(['آخر تعامل', client ? 'العميل' : 'المورد', 'الإجمالي', ''], flex: const [2, 3, 2, 2]),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final p = list[i];
              final bal = balanceIn(p, currency, Prefs.currency);
              final phone = '${p['phone'] ?? ''}'.trim();
              final address = '${p['address'] ?? ''}'.trim();
              final today = _day(p['lastTransaction']) == _day(DateTime.now().toIso8601String());
              return TRow([
                Text(today ? 'اليوم' : p['lastTransaction'] == null ? '' : _day(p['lastTransaction']), style: const TextStyle(fontSize: 11)),
                Column(children: [
                  Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (address.isNotEmpty) Text(address, style: const TextStyle(fontSize: 11, color: Colors.black45)),
                ]),
                Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(6)),
                  child: Text(money(bal), style: TextStyle(color: bal > 0 ? Colors.red : Colors.black87)),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  InkWell(onTap: phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: phone)), child: const Icon(Icons.phone, size: 22, color: Colors.black87)),
                  InkWell(onTap: phone.isEmpty ? null : () => launchUrl(Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication), child: whatsappMark),
                ]),
              ], flex: const [2, 3, 2, 2], index: i, onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PartyStatement(kind: widget.kind, partyId: p['_id'] as int)));
                load();
              });
            },
          ),
        ),
      ]),
    );
  }
}

/// "عرض العملاء / الموردين": contact list with call, edit and delete.
class PartyDirectory extends StatefulWidget {
  final Kind kind;
  final bool deleting;
  const PartyDirectory({super.key, required this.kind, this.deleting = false});
  @override
  State<PartyDirectory> createState() => _PartyDirectoryState();
}

class _PartyDirectoryState extends State<PartyDirectory> {
  List<Map<String, Object?>> rows = [];
  String q = '';

  bool get client => widget.kind == Kind.sale;
  String get lockKey => client ? 'lockClients' : 'lockSuppliers';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final r = await _parties(widget.kind);
    if (mounted) setState(() => rows = r);
  }

  Future<void> remove(Map<String, Object?> p) async {
    if (!await guard(context, lockKey) || !mounted || !await allowed(context, client ? 'حذف العملاء' : 'حذف الموردين') || !mounted) return;
    final owes = [p['totalremainOne'], p['bal2'], p['bal3']].any((v) => ((v as num?) ?? 0).abs() > 0.001);
    if (owes) return toast(context, 'لا يمكن الحذف: على الحساب رصيد متبقٍ');
    final who = client ? 'العميل' : 'المورد';
    Future<bool> ask(String title, [String? body]) async =>
        await showDialog<bool>(
          context: context,
          builder: (d) => BlurDialog(
            title: title,
            actions: [
              GradBtn('إلغاء', red: true, width: 88, height: 36, onTap: () => Navigator.pop(d, false)),
              GradBtn('حذف', width: 88, height: 36, onTap: () => Navigator.pop(d, true)),
            ],
            children: [if (body != null) Text(body, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13))],
          ),
        ) ??
        false;
    if (!await ask('حذف $who ${p['name']}')) return;
    if (!mounted || !await ask('حذف ${p['name']} ؟', 'في حالة حذف $who ${p['name']} سيتم حذف المبالغ المتبقية عليه وكشف حسابه.\nهل تريد حذف حساب $who؟')) return;
    await (await Db.get()).update(widget.kind.partyTable, {'isArchived': 1}, where: '_id = ?', whereArgs: [p['_id']]);
    load();
    if (mounted) await AppFeedback.success(context, 'تم حذف $who');
  }

  @override
  Widget build(BuildContext context) {
    final list = rows.where((p) => '${p['name']}'.contains(q)).toList();
    if (widget.deleting) {
      return AppPage(
        title: 'قائمة ${client ? 'العملاء' : 'الموردين'}',
        body: Column(children: [
          Padding(padding: const EdgeInsets.all(8), child: searchBox(client ? 'العميل' : 'المورد', (v) => setState(() => q = v))),
          Expanded(
            child: ListView(children: [
              for (final p in list) ...[
                ListTile(title: Text('${p['name']}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)), onTap: () => remove(p)),
                const Divider(height: 1, color: Colors.white24),
              ]
            ]),
          ),
        ]),
      );
    }
    return AppPage(
      title: 'جميع ${client ? 'العملاء' : 'الموردين'} : ${list.length}',
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: searchBox(client ? 'العميل' : 'المورد', (v) => setState(() => q = v)),
        ),
        THead(['تعديل', 'بيانات ${client ? 'العميل' : 'المورد'}', 'رقم الهاتف', ''], flex: const [2, 4, 4, 1]),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) {
              final p = list[i];
              final phone = '${p['phone'] ?? ''}'.replaceAll(RegExp(r'\s'), '');
              void openAccount() async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PartyStatement(kind: widget.kind, partyId: p['_id'] as int)));
                load();
              }
              final address = '${p['address'] ?? ''}'.trim();
              return GestureDetector(
                onLongPress: () => remove(p),
                child: TRow([
                  IconButton(
                    icon: const Icon(Icons.edit, size: 22, color: Colors.black87),
                    onPressed: () async {
                      if (!await guard(context, lockKey) || !mounted) return;
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => PartyForm(kind: widget.kind, party: p)));
                      load();
                    },
                  ),
                  InkWell(
                    onTap: openAccount,
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(children: [
                        Text('${p['name']}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        if (address.isNotEmpty) Text(address, style: const TextStyle(fontSize: 11, color: Colors.black45)),
                      ]),
                    ),
                  ),
                  InkWell(
                    onTap: phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: phone)),
                    child: Container(
                      width: double.infinity, // one size for short and long numbers
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(8)),
                      child: Text(phone.isEmpty ? '📞' : '📞 $phone', textDirection: TextDirection.ltr, textAlign: TextAlign.center, maxLines: 1, style: const TextStyle(color: Colors.black87)),
                    ),
                  ),
                  InkWell(
                    onTap: phone.isEmpty ? null : () => launchUrl(Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication),
                    child: whatsappMark,
                  ),
                ], flex: const [2, 4, 4, 1], index: i, divider: true, onTap: phone.isEmpty ? openAccount : () => launchUrl(Uri(scheme: 'tel', path: phone))),
              );
            },
          ),
        ),
      ]),
    );
  }
}

final Widget whatsappMark = Image.asset('assets/images/whatsapp.png', width: 30, height: 30);

/// The list screens' search: a dark box with a light outline.
Widget searchBox(String who, ValueChanged<String> onChanged) {
  final line = OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Colors.white54));
  return TextField(
    onChanged: onChanged,
    textAlign: TextAlign.center,
    style: const TextStyle(color: Colors.white),
    decoration: InputDecoration(hintText: 'البحث باسم $who', hintStyle: const TextStyle(color: Colors.white60), filled: true, fillColor: C.card, prefixIcon: const Icon(Icons.search, color: Colors.white60), enabledBorder: line, focusedBorder: line),
  );
}

const _payNames = ['دفع نقدي', 'بطاقة/شبكة', 'تحويل بنكي'];

/// Account statement of one client or supplier.
class PartyStatement extends StatefulWidget {
  final Kind kind;
  final int partyId;
  const PartyStatement({super.key, required this.kind, required this.partyId});
  @override
  State<PartyStatement> createState() => _PartyStatementState();
}

class _PartyStatementState extends State<PartyStatement> {
  Map<String, Object?> party = {};
  List<Map<String, Object?>> ledger = [];
  DateTimeRange? range;
  String currency = Prefs.currency;
  String q = '';
  bool newestFirst = true;
  int? payFilter; // null = every payment method

  bool get client => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final d = await Db.get();
    final p = await d.query(widget.kind.partyTable, where: '_id = ?', whereArgs: [widget.partyId]);
    final l = await d.query(widget.kind.ledgerTable,
        where: '${widget.kind.partyFk} = ? AND (isArchived IS NULL OR isArchived = 0)', whereArgs: [widget.partyId], orderBy: '_id DESC');
    if (mounted && p.isNotEmpty) {
      setState(() {
        party = p.first;
        ledger = l;
      });
    }
  }

  List<String> get currencies => [Prefs.currency, for (final s in const [2, 3]) if (party['cur$s'] != null) '${party['cur$s']}'];

  /// A movement that only adds to the debt is a credit one; the rest moved money.
  bool onCredit(Map<String, Object?> e) {
    double v(String k) => ((e[k] as num?) ?? 0).toDouble();
    return client ? v('onHim') > 0 && v('forHim') == 0 : v('forHim') > 0 && v('onHim') == 0;
  }

  Future<void> editEntry(Map<String, Object?> e) async {
    if (!await guard(context, client ? 'lockClients' : 'lockSuppliers') || !mounted) return;
    double n(Object? v) => ((v as num?) ?? 0).toDouble();
    final amount = TextEditingController(text: money(n(e['forHim']) + n(e['onHim'])).replaceAll(',', ''));
    final notes = TextEditingController(text: '${e['notes'] ?? ''}');
    var date = DateTime.tryParse('${e['time']}') ?? DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => BlurDialog(title: 'تعديل السند', children: [
          WField(c: amount, hint: 'المبلغ', number: true, center: true),
          const SizedBox(height: 8),
          WField(c: notes, hint: 'البيان', center: true),
          const SizedBox(height: 8),
          GradBtn('${date.day}-${date.month}-${date.year}', width: double.infinity, onTap: () async {
            final d = await showDatePicker(context: c, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d != null) set(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute, date.second));
          }),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            GradBtn('إلغاء', red: true, width: 110, onTap: () => Navigator.pop(c, false)),
            GradBtn('تعديل', width: 110, onTap: () {
              if (num0(amount.text) <= 0) return fail(c, 'أدخل المبلغ');
              Navigator.pop(c, true);
            }),
          ]),
        ]),
      ),
    );
    if (ok != true) return;
    await Svc.editVoucher(widget.kind, e['_id'] as int, amount: num0(amount.text).toDouble(), notes: notes.text.trim(), date: date);
    await load();
    if (mounted) await AppFeedback.success(context, 'تم تعديل السند');
  }

  /// An invoice line opens the invoice; any other movement opens its voucher.
  Future<void> openEntry(Map<String, Object?> e) async {
    final kind = widget.kind;
    if (e['inv_id'] != null) {
      final r = await (await Db.get()).query(kind.invTable, where: '_id = ?', whereArgs: [e['inv_id']]);
      if (r.isEmpty || !mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceDetail(kind: kind, invoice: r.first)));
      return;
    }
    double n(Object? v) => ((v as num?) ?? 0).toDouble();
    final currency = '${e['currency'] ?? Prefs.currency}';
    final at = DateTime.tryParse('${e['time']}') ?? DateTime.now();
    final amount = n(e['forHim']) + n(e['onHim']);
    // the balance as it stood after this movement
    final balance = ledger.where((x) => '${x['currency'] ?? Prefs.currency}' == currency && '${x['time']}'.compareTo('${e['time']}') <= 0).fold<double>(0, (t, x) => t + n(x['onHim']) - n(x['forHim']));
    final number = (e['billnum'] as num?)?.toInt() ?? 0;
    final title = '${e['process']}';
    final text = '${n(e['forHim']) > 0 ? 'لكم' : 'عليكم'} مبلغ : ${money(amount)} $currency\n$title رقم $number\n${e['notes'] ?? ''}\n'
        'إجمالي الرصيد ${balance >= 0 ? 'عليكم' : 'لكم'} : ${money(balance.abs())} $currency\n${Prefs.shopName}';
    final phone = '${party['phone'] ?? ''}'.trim();
    Future<void> send(Uri uri) async {
      if (phone.isEmpty) return toast(context, 'لا يوجد رقم هاتف');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }

    await printReport(
      context,
      () => ReportDoc('$title $number ${party['name']}',
          pdf: (roll) => voucherPdf(title: title, number: number, date: at, account: '${party['name']}', box: '${e['boxId'] ?? '-'}', amount: amount, currency: currency, statement: '${e['notes'] ?? ''}', balance: balance, roll: roll),
          sections: [ReportSection(const ['الرقم', 'البيان', 'المبلغ', 'العملة'], [['$number', '${e['notes'] ?? title}', money(amount), currency]])]),
      footer: Builder(
        builder: (d) => Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(iconSize: 34, icon: whatsappMark, onPressed: () => send(Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}?text=${Uri.encodeComponent(text)}'))),
        IconButton(iconSize: 34, icon: const Icon(Icons.sms, color: Colors.amber), onPressed: () => send(Uri.parse('sms:$phone?body=${Uri.encodeComponent(text)}'))),
      ]),
          if ((title == 'سند قبض' || title == 'سند صرف') && currency == Prefs.currency && e['boxId'] != null)
            GradBtn('تعديل السند', width: double.infinity, onTap: () {
              Navigator.pop(d);
              editEntry(e);
            }),
        ]),
      ),
    );
  }

  void contactAndFilter() {
    final who = client ? 'العميل' : 'المورد';
    final phone = '${party['phone'] ?? ''}'.trim();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    Widget contact(IconData icon, Color color, Uri uri) => IconButton(
        iconSize: 34,
        icon: Icon(icon, color: color),
        onPressed: phone.isEmpty ? () => toast(context, 'لا يوجد رقم هاتف') : () => launchUrl(uri, mode: LaunchMode.externalApplication));
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => BlurDialog(
          title: 'تواصل مع $who',
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              contact(Icons.sms, Colors.amber, Uri(scheme: 'sms', path: phone)),
              contact(Icons.chat, Colors.green, Uri.parse('https://wa.me/$digits')),
              contact(Icons.phone, Colors.lightBlueAccent, Uri(scheme: 'tel', path: phone)),
            ]),
            const SizedBox(height: 10),
            const Text('الفرز حسب نوع العملية', style: TextStyle(color: Colors.white)),
            const SizedBox(height: 8),
            Row(children: [
              for (final (name, value) in const [('الكل', null), ('نقدا', 0), ('آجل', 1)])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: GradBtn(name, height: 36, outlined: true, on: payFilter == value, onTap: () {
                      setState(() => payFilter = value);
                      set(() {});
                    }),
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              const Text('ترتيب العمليات : ', style: TextStyle(color: Colors.white)),
              Expanded(
                child: DropdownButton<bool>(
                  value: newestFirst,
                  isExpanded: true,
                  dropdownColor: C.blue2,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  items: const [DropdownMenuItem(value: true, child: Text('الأحدث أولًا')), DropdownMenuItem(value: false, child: Text('الأقدم أولًا'))],
                  onChanged: (v) {
                    setState(() => newestFirst = v!);
                    set(() {});
                  },
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  List<Map<String, Object?>> get shown {
    final from = range?.start.toIso8601String(), to = range?.end.add(const Duration(days: 1)).toIso8601String();
    final list = ledger.where((e) {
      final time = '${e['time']}';
      return (payFilter == null || (payFilter == 1) == onCredit(e)) &&
          ('${e['currency'] ?? Prefs.currency}') == currency &&
          (from == null || (time.compareTo(from) >= 0 && time.compareTo(to!) < 0)) &&
          '${e['process']} ${e['notes'] ?? ''}'.contains(q);
    }).toList();
    return newestFirst ? list : list.reversed.toList();
  }

  /// Signed change of the balance made by a ledger row.
  double change(Map<String, Object?> e) {
    final on = ((e['onHim'] as num?) ?? 0).toDouble(), forr = ((e['forHim'] as num?) ?? 0).toDouble();
    return client ? on - forr : forr - on;
  }

  double after(Map<String, Object?> e) => ((e[client ? 'totalOnHim' : 'totalForHim'] as num?) ?? 0).toDouble();

  String describe(Map<String, Object?> e) =>
      '${e['process']}${e['billnum'] != null ? ' رقم ${e['billnum']}' : ''}${(e['notes'] ?? '').toString().isEmpty ? '' : ' : ${e['notes']}'}';

  void printDialog() {
    var excel = false, merge = false, withItems = false;
    final who = client ? 'العميل' : 'المورد';
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        const head = ['التاريخ', 'العملة', 'البيان', 'له', 'عليه'];
        List<List<String>> rows() => [
              for (final e in merge ? ledger : shown)
                [_day(e['time']), '${e['currency'] ?? Prefs.currency}', describe(e), money((e['forHim'] as num?) ?? 0), money((e['onHim'] as num?) ?? 0)]
            ];
        // each invoice row is followed by its lines when asked
        Future<List<List<String>>> detailed() async {
          if (!withItems) return rows();
          final d = await Db.get();
          final out = <List<String>>[];
          final source = merge ? ledger : shown;
          final base = rows();
          for (var i = 0; i < source.length; i++) {
            out.add(base[i]);
            final inv = source[i]['inv_id'];
            if (inv == null) continue;
            for (final l in await d.query(widget.kind.transTable, where: 'invoice_id = ?', whereArgs: [inv])) {
              out.add(['', '', '• ${l['brandname']} × ${money((l['quantity'] as num?) ?? 0)} بسعر ${money((l['price'] as num?) ?? 0)} = ${money((l['total'] as num?) ?? 0)}', '', '']);
            }
          }
          return out;
        }

        Future<void> statement(bool preview, [bool image = false]) async {
          final body = await detailed();
          if (!excel) {
            return PdfService.report('كشف حساب $who: ${party['name']}', head, body, note: Prefs.s('statementNote'), preview: preview, image: image);
          }
          // CSV with a BOM opens in Excel with the Arabic intact
          final csv = [head, ...body].map((r) => r.map((v) => '"${v.replaceAll('"', '""')}"').join(',')).join('\r\n');
          await SharePlus.instance.share(ShareParams(files: [XFile.fromData(utf8.encode('\uFEFF$csv'), mimeType: 'text/csv')], fileNameOverrides: ['statement_${widget.partyId}.csv']));
        }

        Future<void> confirmation(bool preview, [bool image = false]) {
          final rows = [
            for (final x in currencies)
              [money(balanceIn(party, x, Prefs.currency).abs()), x, (balanceIn(party, x, Prefs.currency) >= 0) == client ? 'الرصيد عليكم' : 'الرصيد لكم']
          ];
          final today = DateTime.now();
          return PdfService.report('مصادقة الأرصدة - $who: ${party['name']}', const ['المبلغ', 'العملة', 'البيان'], rows,
              note: 'تحية طيبة وبعد،\nنرجو مطابقة الرصيد أعلاه المسجل لدينا حتى تاريخ ${today.day}/${today.month}/${today.year} والمصادقة عليه.\n'
                  'يعد الرصيد صحيحا إذا لم يصلنا اعتراض خلال خمسة عشر يوما.\n\n'
                  'مدير الحسابات: ....................        عن ${party['name']}: ....................\n'
                  'التوقيع: ....................        التوقيع: ....................',
              preview: preview, image: image);
        }

        Widget pick(String label, bool on, VoidCallback tap) =>
            Expanded(child: Padding(padding: const EdgeInsets.all(3), child: GradBtn(label, height: 34, outlined: true, on: on, onTap: () => set(tap))));
        Widget actions(String title, Future<void> Function(bool, [bool]) run, bool sheet) => Column(children: [
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 6),
              Row(children: [
                if (!sheet) Expanded(child: GradBtn('فتح', height: 34, onTap: () => run(true))),
                const SizedBox(width: 5),
                Expanded(child: GradBtn('مشاركة', height: 34, onTap: () => run(false))),
                const SizedBox(width: 5),
                if (!sheet) Expanded(child: GradBtn('كصورة', height: 34, onTap: () => run(false, true))),
              ]),
            ]);

        return BlurDialog(title: 'تقرير $who', children: [
          Row(children: [pick('PDF', !excel, () => excel = false), pick('إكسل', excel, () => excel = true)]),
          Row(children: [pick('${merge ? '☑' : '☐'} جمع العملات في كشف واحد', merge, () => merge = !merge)]),
          Row(children: [pick('${withItems ? '☑' : '☐'} تضمين بيانات الأصناف في الكشف', withItems, () => withItems = !withItems)]),
          actions('كشف حساب $who ${excel ? 'إكسل' : 'PDF'}', statement, excel),
          if (!excel) actions('مصادقة الحساب', confirmation, false),
          if ('${party['phone'] ?? ''}'.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            GradBtn('إرسال الرصيد عبر واتساب', width: double.infinity, height: 34, onTap: () {
              final text = 'كشف حساب ${party['name']}\n${[for (final x in currencies) '$x: ${money(balanceIn(party, x, Prefs.currency))}'].join('\n')}';
              launchUrl(Uri.parse('https://wa.me/${'${party['phone']}'.replaceAll(RegExp(r'\D'), '')}?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
            }),
          ],
        ]);
      }),
    );
  }

  /// A discount the supplier gave us, in the main currency.
  Future<void> discount() async {
    final amount = TextEditingController(), note = TextEditingController();
    final ok = await appDialog(context, 'خصم مكتسب من المورد (${Prefs.currency})',
        content: Column(mainAxisSize: MainAxisSize.min, children: [WField(c: amount, hint: 'المبلغ', number: true, center: true), const SizedBox(height: 6), WField(c: note, hint: 'البيان', center: true)]),
        ok: 'حفظ');
    if (!ok || num0(amount.text) <= 0) return;
    await Svc.supplierDiscount(widget.partyId, num0(amount.text), note.text.trim());
    load();
  }

  Future<void> voucher(bool receipt) async {
    await voucherDialog(context, widget.kind, receipt: receipt, party: party);
    load();
  }

  @override
  Widget build(BuildContext context) {
    final list = shown;
    final balance = balanceIn(party, currency, Prefs.currency);
    final all = currencies;
    return Scaffold(
      appBar: AppBar(
        title: Text('${client ? 'العميل' : 'المورد'} ${party['name'] ?? ''}'),
        actions: [
          if (all.length > 1)
            IconButton(tooltip: 'تغيير العملة', icon: const Icon(Icons.currency_exchange), onPressed: () => setState(() => currency = all[(all.indexOf(currency) + 1) % all.length])),
          IconButton(tooltip: 'تواصل وفرز', icon: const Icon(Icons.filter_list), onPressed: contactAndFilter),
          IconButton(tooltip: 'طباعة', icon: const Icon(Icons.print), onPressed: printDialog),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            GradBtn(voucherTitle(widget.kind, client), height: 34, onTap: () => voucher(client)),
            const Spacer(),
            const Text('إجمالي الرصيد : ', style: TextStyle(fontSize: 13)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              child: Text('${money(balance)} $currency', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: WField(hint: 'البحث بالبيان/الرقم', center: true, onChanged: (v) => setState(() => q = v)),
        ),
        PeriodBar(onChanged: (r) => setState(() => range = r)),
        THead([
          'التاريخ',
          'الرقم',
          'البيان',
          'له\n${money(list.fold<double>(0, (a, e) => a + ((e['forHim'] as num?) ?? 0)))}',
          'عليه\n${money(list.fold<double>(0, (a, e) => a + ((e['onHim'] as num?) ?? 0)))}',
        ], flex: const [3, 2, 3, 2, 2]),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('لا توجد حركات في الحساب', style: TextStyle(fontWeight: FontWeight.bold)))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final e = list[i];
                    return TRow([
                      Text(_day(e['time']), style: const TextStyle(fontSize: 11)),
                      Text('${e['billnum'] ?? '-'}'),
                      Text('${e['process']}${(e['notes'] ?? '').toString().isEmpty ? '' : ' : ${e['notes']}'}', style: const TextStyle(fontSize: 11)),
                      Text(money((e['forHim'] as num?) ?? 0), style: const TextStyle(color: Colors.green)),
                      Text(money((e['onHim'] as num?) ?? 0), style: const TextStyle(color: Colors.red)),
                    ], flex: const [3, 2, 3, 2, 2], index: i, divider: true, onTap: () => openEntry(e));
                  },
                ),
        ),
        if (!client)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: GradBtn('خصم مكتسب', width: double.infinity, onTap: discount),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Center(child: GradBtn(voucherTitle(widget.kind, !client), height: 38, onTap: () => voucher(!client))),
          ),
        ),
      ]),
    );
  }
}

/// "إدارة العملاء / الموردين": the four entries the home tile opens.
class PartiesHub extends StatelessWidget {
  final Kind kind;
  const PartiesHub({super.key, required this.kind});

  @override
  Widget build(BuildContext context) {
    final client = kind == Kind.sale;
    final one = client ? 'عميل' : 'مورد', many = client ? 'العملاء' : 'الموردين';
    void open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    // the same row as the reports screen: icon box on the right, then the title
    Widget item(IconData icon, String title, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: tap,
            child: Ink(
              height: 31,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(begin: AlignmentDirectional.centerEnd, end: AlignmentDirectional.centerStart, colors: [C.blue, C.blue2]),
                  border: Border.all(color: Colors.white12),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))]),
              child: Row(children: [
                Container(width: 39, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(12)), child: Center(child: Icon(icon, size: 17, color: Colors.white))),
                const SizedBox(width: 9),
                Expanded(child: Text(title, maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
      );
    return AppPage(
      title: client ? 'عملاء' : 'موردين',
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 36),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .05), border: Border.all(color: Colors.white12), borderRadius: BorderRadius.circular(28)),
          child: Column(children: [
            TileIcon(many, size: 88), // the home screen's own icon
            const SizedBox(height: 14),
            Text('إدارة $many', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('سجلات $many والمدفوعات والمبالغ المتبقية', style: const TextStyle(color: Colors.white54, fontSize: 13)),
            const SizedBox(height: 8),
            item(Icons.person_add_alt, 'إضافة $one جديد', () => _addParty(context, kind)),
            item(Icons.monetization_on_outlined, client ? 'المبالغ المتبقية عند العملاء' : 'المبالغ المتبقية للموردين', () => open(PartiesScreen(kind: kind))),
            item(Icons.contacts_outlined, 'عرض $many الحاليين', () => open(PartyDirectory(kind: kind))),
            item(Icons.delete_forever, 'حذف $one حالي', () => open(PartyDirectory(kind: kind, deleting: true))),
          ]),
        ),
      ]),
    );
  }
}
