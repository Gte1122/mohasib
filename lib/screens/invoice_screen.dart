import 'package:flutter/material.dart';
import '../db.dart';
import '../app_theme.dart';
import '../lock.dart';
import '../notify.dart';
import '../pdf_service.dart';
import '../prefs.dart';
import '../screen_on.dart';
import '../scanner.dart';
import '../services.dart';
import '../thermal.dart';
import '../ui.dart';
import '../widgets.dart';
import 'boxes_screen.dart';
import 'invoice_dialogs.dart';
import 'product_screens.dart';
import 'party_form.dart';
import 'box_settings.dart';

/// Sale / purchase / return invoice, laid out like the original app.
class InvoiceScreen extends StatefulWidget {
  final Kind kind;
  final bool isReturn;
  /// A line already on the invoice, e.g. the item being returned.
  final Line? initial;
  /// The saved invoice being edited.
  final Map<String, Object?>? editing;
  /// The invoice a return is taken from.
  final int? origInvoice;
  const InvoiceScreen({super.key, required this.kind, this.isReturn = false, this.initial, this.editing, this.origInvoice});
  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  final lines = <Line>[];
  final search = TextEditingController();
  final discount = TextEditingController();
  bool discountPct = false;
  List<Map<String, Object?>> products = [];
  Map<String, double> rates = {};
  late String invCur = Prefs.currency; // the currency prices and totals are shown in

  /// How much of [to] one [from] is worth; 0 when no rate was saved.
  double conv(String from, String to) => from == to ? 1 : (savedRate(from, to, rates) ?? 0);

  String ownCurrency(Map<String, Object?> p) => '${p['currency'] ?? ''}'.isEmpty ? Prefs.currency : '${p['currency']}';
  List<Map<String, Object?>> boxes = [];
  List<String> stores = [];
  String store = 'جميع المخازن';
  int number = 10000;
  DateTime date = DateTime.now();
  String currency = 'الكل';
  List<String> currencies = [];
  String notes = '';
  bool leaveArmed = false;
  double? hiddenTotal; // the top total the user tapped away
  // «تقسيم شاشة الفاتورة»: other open invoices, swapped into [lines]
  static final boards = <String, List<ScreenSlot>>{}; // per company
  static int active = 0;
  List<ScreenSlot> get slots => boards.putIfAbsent(Prefs.company, () => []);
  ScreenSlot? slot; // the one shown here
  bool get multi => sale && widget.editing == null && widget.initial == null && Prefs.b('splitScreen', true);
  int? invPartyId;
  String? invPartyName;
  final listPrice = <Line, double>{};
  late bool mini = Prefs.b('miniTotal', true);
  final searchFocus = FocusNode();

  Kind get kind => widget.kind;
  bool get sale => kind == Kind.sale;
  // «عادية» sales invoices carry no tax, «ضريبية» ones use the tax settings
  late bool taxInvoice = widget.editing == null ? Prefs.b('taxInvoiceDefault') : ((widget.editing!['tax'] as num?) ?? 0) > 0;
  double get taxPct => Prefs.taxEnabled && (!sale || taxInvoice) ? Prefs.taxPercent : 0;

  double get discountValue {
    final v = num0(discount.text);
    final sub = lines.fold<double>(0, (a, l) => a + l.total);
    return discountPct ? sub * v / 100 : v;
  }

  bool get taxIncluded => taxPct > 0 && Prefs.b('taxIncluded');
  InvoiceTotals get totals => InvoiceTotals.of(lines, discountValue, taxPct, inclusive: taxIncluded);

  String get title {
    if (widget.isReturn) return sale ? 'مردود مبيعات' : 'مردود مشتريات';
    return sale ? (Prefs.taxEnabled && taxInvoice ? 'فاتورة ضريبية' : 'فاتورة مبيعات') : 'فاتورة مشتريات';
  }

  /// Unsaved invoices, kept while the app is running.
  static final drafts = <String, (List<Line>, String)>{};
  String get draftKey => '${Prefs.company}_${widget.kind}_${widget.isReturn}';
  bool scanning = false;

  @override
  void dispose() {
    if (slot != null) {
      keep();
    } else if (widget.editing == null) {
      drafts[draftKey] = ([...lines], invCur);
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final draft = multi ? null : drafts[draftKey];
    if (multi) {
      final all = slots;
      var i = active < all.length && all[active].isReturn == widget.isReturn ? active : all.indexWhere((x) => x.isReturn == widget.isReturn);
      if (i < 0) {
        all.add(ScreenSlot(widget.isReturn));
        i = all.length - 1;
      }
      active = i;
      slot = all[i];
      lines.addAll(slot!.lines);
      invCur = slot!.currency ?? invCur;
    }
    if (widget.editing == null && draft != null) {
      lines.addAll(draft.$1);
      invCur = draft.$2;
    }
    if (widget.initial != null) lines.add(widget.initial!);
    if (widget.editing != null) loadOld();
    load();
  }

  Future<void> loadOld() async {
    final inv = widget.editing!;
    final d = await Db.get();
    final rows = await d.query(kind.transTable, where: 'invoice_id = ?', whereArgs: [inv['_id']]);
        final old = <Line>[];
    for (final r in rows) {
      final line = Line(
        productId: r['product_id'] as int?,
        name: '${r['brandname']}',
        qty: (r['quantity'] as num).toDouble(),
        price: (r['price'] as num).toDouble(),
        unit: '${r['unitName'] ?? ''}',
        factor: ((r['unitQty'] as num?) ?? 1).toDouble(),
        barcode: r['prodBarcode'] as String?,
      )
        ..bonus = ((r['bonus'] as num?) ?? 0).toDouble()
        ..serials = '${r['serials'] ?? ''}'.split('\n').where((e) => e.isNotEmpty).toList();
      final prod = await d.query('products', where: '_id = ?', whereArgs: [line.productId]);
      if (prod.isNotEmpty) line.taxRate = InvoiceTotals.rateFor(prod.first, sale, taxPct);
      final moved = line.qty + line.bonus;
      // the cost the sale was saved with, recovered from its profit
      if (sale && moved > 0) line.cost = (line.price * line.qty * InvoiceTotals.netOf(line, taxPct, inv['isIncTax'] == 1 && taxPct > 0) - ((r['profit'] as num?) ?? 0)) / moved;
      old.add(line);
    }
    if (!mounted) return;
    setState(() {
      lines.addAll(old);
      final off = (inv['discount'] as num?) ?? 0;
      if (off > 0) discount.text = '$off';
      notes = '${inv['notes'] ?? ''}';
      date = DateTime.tryParse('${inv['time']}') ?? date;
    });
  }

  Future<void> load() async {
    final d = await Db.get();
    final p = await d.query('products', orderBy: 'name COLLATE NOCASE');
    final b = await listBoxes();
    final st = [for (final r in await d.query('product_storage', orderBy: '_id')) '${r['name']}'];
    final cur = [for (final r in await d.query('currencies', orderBy: '_id')) '${r['name']}'];
    final rt = {for (final r in await d.query('currencies')) '${r['name']}': (r['rate'] as num).toDouble()};
    if (!mounted) return;
    final upcoming = await Svc.nextNumber(await Db.get(), kind);
    if (!mounted) return;
    setState(() {
      products = p;
      boxes = b;
      stores = st;
      currencies = cur;
      rates = rt;
      number = typedNumber ?? (widget.editing == null ? upcoming : widget.editing!['invoiceNum'] as int);
      numberCtl.text = '$number';
    });
  }

  void addProduct(Map<String, Object?> p) {
    final price = (sale ? p['price'] : p['buyprice']) as num;
    if (sale && !widget.isReturn && (p['isServProd'] ?? 0) != 1 && ((p['quantity'] as num?) ?? 0) <= 0) {
      if (Prefs.b('blockOutOfStock')) return toast(context, 'نفدت كمية الصنف ${p['name']}');
      if (!Prefs.b('noLowStockAlert')) toast(context, 'تنبيه: نفدت كمية الصنف ${p['name']}');
    }
    // a purchase return that is not tied to an invoice can only take what the store holds
    final stock = (!sale && widget.isReturn && widget.origInvoice == null && (p['isServProd'] ?? 0) != 1) ? ((p['quantity'] as num?) ?? 0).toDouble() : null;
    if (stock != null && stock <= 0) return toast(context, 'لا توجد كمية من ${p['name']} في المخزون لإرجاعها');
    final k = conv(ownCurrency(p), invCur);
    if (k == 0) return toast(context, 'أدخل سعر صرف ${ownCurrency(p)} مقابل $invCur من أسعار الصرف أولًا');
    beep();
    if (sale && !widget.isReturn && Prefs.b('showLastPrice')) showLastPrice(p);
    final unit = defaultUnit(p);
    final i = lines.indexWhere((l) => l.productId == p['_id'] && l.unit == unit.$1 && !Prefs.b('repeatItems'));
    setState(() {
      if (i >= 0 && !widget.isReturn) {
        lines[i].qty += 1;
      } else {
        lines.add(Line(
          productId: p['_id'] as int,
          name: '${p['name']}',
          // saved prices are per first unit
          price: price.toDouble() * unit.$2 * k,
          cost: (p['buyprice'] as num).toDouble() * unit.$2 * k,
          unit: unit.$1,
          factor: unit.$2,
          barcode: p['barcode'] as String?,
        )
          ..taxRate = InvoiceTotals.rateFor(p, sale, taxPct)
          ..maxBase = stock);
        lines.last.price *= gross(lines.last);
        listPrice[lines.last] = lines.last.price;
      }
      search.clear();
    });
  }

  List<Map<String, Object?>> get visible => products
      .where((p) => (store == 'جميع المخازن' || p['storageN'] == store) && (currency == 'الكل' || p['currency'] == currency))
      .toList();

  List<Map<String, Object?>> get matches {
    final q = search.text.trim().toLowerCase();
    if (q.isEmpty) return [];
    return visible.where((p) => '${p['name']} ${p['barcode'] ?? ''}'.toLowerCase().contains(q)).take(8).toList();
  }

  void submitSearch(String v) {
    final exact = products.where((p) => p['barcode'] == v.trim()).toList();
    if (exact.length == 1) addProduct(exact.first);
    // a keyboard-wedge scanner types the next code straight away
    if (Prefs.b('extScanner')) searchFocus.requestFocus();
  }

  /// A row of the suggestions under the search field: letter, name and stock, price in its currency.
  Widget suggestion(Map<String, Object?> p) {
    final qty = ((p['quantity'] as num?) ?? 0).toDouble();
    final service = (p['isServProd'] ?? 0) == 1;
    final name = '${p['name']}';
    final own = ownCurrency(p);
    final price = ((sale ? p['price'] : p['buyprice']) as num).toDouble();
    // the same price in the main currency, when the item is kept in another one
    final rate = own == invCur ? null : savedRate(own, invCur, rates);
    final out = !service && qty <= 0;
    return InkWell(
      onTap: () => addProduct(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFE3EEF8), borderRadius: BorderRadius.circular(10)),
            child: Text(name.isEmpty ? '' : name.characters.first, style: const TextStyle(color: C.blue2, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 14)),
              if (!service) Text(out ? 'نفد من المخزن' : '${money(qty)} حبة متوفر بالمخزن', style: TextStyle(color: out ? C.red : Colors.black45, fontSize: 11)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text.rich(TextSpan(children: [TextSpan(text: money(price), style: const TextStyle(color: C.blue2, fontWeight: FontWeight.bold)), TextSpan(text: ' ${currencySymbol(own)}', style: const TextStyle(color: C.blue2, fontSize: 11))])),
            if (rate != null) Text('${money(price * rate)} ${currencySymbol(invCur)}', style: const TextStyle(color: Colors.black45, fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  bool get priceLocked => sale ? !Prefs.b('allowEditPrice', true) || !can('تعديل سعر بيع الصنف في فواتير المبيعات') : Prefs.b('blockBuyPriceEdit') || !can('تعديل سعر شراء الصنف في فواتير المشتريات');

  void keep() {
    slot!.lines = [...lines];
    slot!.currency = invCur;
  }

  /// Shows another screen; a screen of the other type replaces this page.
  void switchTo(ScreenSlot next) {
    keep();
    active = slots.indexOf(next);
    if (next.isReturn != widget.isReturn) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => InvoiceScreen(kind: widget.kind, isReturn: next.isReturn)));
      return;
    }
    setState(() {
      slot = next;
      lines
        ..clear()
        ..addAll(next.lines);
      invCur = next.currency ?? invCur;
    });
  }

  /// «عملة الفاتورة»: only the currencies of the boxes can be chosen.
  Future<void> pickInvoiceCurrency() async {
    final all = {Prefs.currency, for (final b in boxes) boxCurrency(b)}.toList();
    if (all.length < 2) return toast(context, 'تنبيه: لتغيير عملة الفاتورة أضف صناديق بعملات مختلفة من الإعدادات، إعدادات الصناديق');
    final chosen = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: C.bg,
        surfaceTintColor: C.bg,
        title: const Text('عملة الفاتورة', textAlign: TextAlign.center, style: TextStyle(fontSize: 17)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final x in all) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: GradBtn(x, height: 40, width: double.infinity, outlined: true, on: x == invCur, onTap: () => Navigator.pop(c, x))),
        ]),
      ),
    );
    if (chosen == null || chosen == invCur || !mounted) return;
    // every line is priced again from its item, so all rates are checked first
    final prices = <Line, (double, double)>{};
    for (final l in lines) {
      final p = products.where((x) => x['_id'] == l.productId).firstOrNull;
      final k = p == null ? conv(invCur, chosen) : conv(ownCurrency(p), chosen);
      if (k == 0) return toast(context, 'أدخل سعر صرف ${p == null ? invCur : ownCurrency(p)} مقابل $chosen من أسعار الصرف أولًا');
      prices[l] = p == null
          ? (l.price * k, l.cost * k)
          : (((sale ? p['price'] : p['buyprice']) as num).toDouble() * l.factor * k, (p['buyprice'] as num).toDouble() * l.factor * k);
    }
    if (!await navyDialog(context, 'تغيير عملة الفاتورة', ok: 'متابعة', cancel: 'إلغاء', content: Text('سيتم تحويل أسعار جميع الأصناف من أسعارها الأصلية إلى $chosen، وتُلغى تعديلات السعر اليدوية والخصم. هل تريد المتابعة؟', textAlign: TextAlign.center)) || !mounted) return;
    setState(() {
      invCur = chosen;
      for (final l in lines) {
        l.price = prices[l]!.$1 * (products.any((x) => x['_id'] == l.productId) ? gross(l) : 1);
        l.cost = prices[l]!.$2;
        listPrice[l] = l.price;
        l.rev++;
      }
      discount.clear();
    });
  }

  Future<void> screensDialog() async {
    if (slot == null) return;
    keep();
    final all = slots;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          backgroundColor: C.bg,
          surfaceTintColor: C.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('للتبديل بين شاشات فواتير المبيعات', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16)),
          content: SizedBox(
            width: 300,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < all.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    if (all[i] != slot)
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          all.removeAt(i);
                          active = all.indexOf(slot!);
                          set(() {});
                          setState(() {});
                        },
                      ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.pop(c);
                          if (all[i] != slot) switchTo(all[i]);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(color: all[i] == slot ? C.green : C.blue2, borderRadius: BorderRadius.circular(22)),
                          child: Text('شاشة ${i + 1}${all[i].isReturn ? ' مردود' : ''}${all[i] == slot ? ' (الحالية)' : ''}', style: const TextStyle(color: Colors.white)),
                        ),
                      ),
                    ),
                  ]),
                ),
              GradBtn('+ إضافة شاشة جديدة', height: 36, onTap: () {
                final added = ScreenSlot(widget.isReturn);
                all.add(added);
                Navigator.pop(c);
                switchTo(added);
              }),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> pickParty() async {
    final who = sale ? 'العميل' : 'المورد';
    final d = await Db.get();
    final all = await d.query(kind.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name COLLATE NOCASE');
    if (!mounted) return;
    final q = TextEditingController();
    final chosen = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final shown = all.where((p) => '${p['name']}'.contains(q.text)).take(30).toList();
          return AlertDialog(
            backgroundColor: C.bg,
            surfaceTintColor: C.bg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Text('اضافة ${sale ? 'عميل' : 'مورد'} للفاتورة', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
            content: SizedBox(
              width: 300,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: q,
                  autofocus: true,
                  onChanged: (_) => set(() {}),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black87),
                  decoration: InputDecoration(hintText: 'ابحث باسم $who', filled: true, fillColor: Colors.white, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: C.blue2, width: 2))),
                ),
                Flexible(child: ListView(shrinkWrap: true, children: [for (final p in shown) ListTile(dense: true, title: Text('${p['name']}', style: const TextStyle(color: Colors.white)), onTap: () => Navigator.pop(c, p))])),
                const SizedBox(height: 8),
                GradBtn('لم تجد ${sale ? 'العميل' : 'المورد'}؟ أضفه الآن', height: 30, onTap: () async {
                  final id = await Navigator.push<int>(c, MaterialPageRoute(builder: (_) => PartyForm(kind: kind)));
                  if (id == null || !c.mounted) return;
                  final r = await d.query(kind.partyTable, where: '_id = ?', whereArgs: [id]);
                  if (r.isNotEmpty && c.mounted) Navigator.pop(c, r.first);
                }),
              ]),
            ),
          );
        },
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        invPartyId = chosen['_id'] as int;
        invPartyName = '${chosen['name']}';
      });
      toast(context, 'تمت إضافة ${chosen['name']} للفاتورة');
    }
  }

  Future<void> editLine(Line l) async {
    final p = products.where((p) => p['_id'] == l.productId).firstOrNull;
    final remove = await editLineDialog(context, l, p, buy: !sale, priceLocked: priceLocked, isReturn: widget.isReturn, rate: p == null ? 0 : conv(ownCurrency(p), invCur).toDouble() * gross(l), sym: currencySymbol(invCur), ownSym: p == null ? '' : currencySymbol(ownCurrency(p)));
    if (!mounted || remove == null) return;
    setState(() {
      if (remove) {
        lines.remove(l);
      } else {
        l.rev++;
      }
    });
  }

  Future<void> pickDate() async {
    final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'), helpText: 'اختيار التاريخ', cancelText: 'الإلغاء', confirmText: 'حسنًا');
    if (d != null) setState(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
  }

  /// The + beside the search: a quick form for a new item; «خيارات أكثر» opens the full one.
  Future<void> addNewProduct() async {
    if (!await allowed(context, 'إضافة / تعديل الأصناف') || !mounted) return;
    final name = TextEditingController(), price = TextEditingController(), buy = TextEditingController(), qty = TextEditingController();
    var tried = false;
    final act = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 14, 14 + MediaQuery.viewInsetsOf(c).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('إضافة صنف سريعة', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            WField(c: name, label: 'اسم الصنف', center: true, autofocus: true, error: tried && name.text.trim().isEmpty, onChanged: (_) => set(() {})),
            WField(c: price, label: 'سعر البيع (${currencySymbol(invCur)})', number: true, center: true, error: tried && num0(price.text) <= 0, onChanged: (_) => set(() {})),
            WField(c: buy, label: 'سعر الشراء', number: true, center: true),
            WField(c: qty, label: 'الكمية المتوفرة', number: true, center: true),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: GradBtn('حفظ وإضافة للفاتورة', height: 42, onTap: () {
                if (name.text.trim().isEmpty || num0(price.text) <= 0) {
                  set(() => tried = true);
                  shakeRequired();
                } else {
                  Navigator.pop(c, 'save');
                }
              })),
              const SizedBox(width: 8),
              Expanded(child: GradBtn('خيارات أكثر', height: 42, outlined: true, onTap: () => Navigator.pop(c, 'more'))),
            ]),
          ]),
        ),
      ),
    );
    if (act == null || !mounted) return;
    if (act == 'more') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ProductForm()));
      return load();
    }
    final d = await Db.get();
    final sellAt = num0(price.text).toDouble(), buyAt = num0(buy.text).toDouble(), q = num0(qty.text).toDouble();
    final store = stores.isEmpty ? null : stores.first;
    final id = await d.insert('products', {
      'name': name.text.trim(), 'currency': invCur == Prefs.currency ? '' : invCur, 'storageN': store, 'unit': 'حبة',
      'buyprice': buyAt, 'price': sellAt, 'price_1': sellAt, 'price_2': sellAt, 'price_3': sellAt,
      'quantity': q, 'isServProd': 0, 'time': nowIso(),
    });
    if (store != null) await d.insert('product_stock', {'prodId': id, 'storage': store, 'qty': q});
    if (q > 0) {
      await d.insert('product_traffic', {
        'isArchived': 0, 'isIn': 1, 'prodId': id, 'accountName': '', 'time': nowIso(), 'process': 'رصيد افتتاحي',
        'price': buyAt, 'quantity': q, 'prodUnit': 'حبة', 'total': q * buyAt, 'storageName': store,
      });
    }
    final fresh = await d.query('products', where: '_id = ?', whereArgs: [id]);
    await load();
    if (mounted && fresh.isNotEmpty) addProduct(fresh.first);
  }

  bool emptyTried = false;

  double gross(Line l) => Prefs.b('taxIncluded') ? 1 + (l.taxRate ?? taxPct) / 100 : 1;
  final numberCtl = TextEditingController();
  int? typedNumber; // set when the invoice number was edited by hand

  /// No items yet: the search field turns red and shakes.
  void needItems() {
    setState(() => emptyTried = true);
    shakeRequired();
    toast(context, 'أضف صنفًا واحدًا على الأقل');
  }

  Future<bool> serialsOk() async {
    if (typedNumber != null && typedNumber != widget.editing?['invoiceNum']) {
      final used = typedNumber! > 0 ? await (await Db.get()).query(kind.invTable, where: 'invoiceNum = ?', whereArgs: [typedNumber]) : null;
      if (used == null || used.isNotEmpty) {
        if (mounted) blockToast(context, used == null ? 'أدخل رقم فاتورة صحيحًا' : 'رقم الفاتورة $typedNumber مستخدم من قبل');
        return false;
      }
    }
    if (sale && !widget.isReturn && widget.editing == null && Prefs.b('blockOutOfStock')) {
      final d = await Db.get();
      final asked = <int, double>{};
      for (final l in lines) {
        final id = l.productId;
        if (id == null) continue;
        asked[id] = (asked[id] ?? 0) + (l.qty + l.bonus) * l.factor;
        final r = await d.query('products', where: '_id = ?', whereArgs: [id]);
        if (r.isEmpty || r.first['isServProd'] == 1) continue;
        if (asked[id]! > ((r.first['quantity'] as num?) ?? 0) + 1e-6) {
          if (mounted) blockToast(context, 'الكمية بالمخزن لا تكفي للصنف "${l.name}"');
          return false;
        }
      }
    }
    if (Prefs.b('prodSerial')) {
      final d = await Db.get();
      for (final l in lines) {
        final p = await d.query('products', columns: ['useSerial'], where: '_id = ?', whereArgs: [l.productId]);
        if (p.isEmpty || p.first['useSerial'] != 1) continue;
        final need = ((l.qty + l.bonus) * l.factor).round();
        if (l.serials.length != need) {
          if (mounted) blockToast(context, 'الرجاء تحديد $need أرقام تسلسلية للصنف "${l.name}"');
          return false;
        }
      }
    }
    return true;
  }

  Future<void> checkout() async {
    if (lines.isEmpty) return needItems();
    if (!await serialsOk()) return;
    boxes = await listBoxes(); // may have changed from the dialog's + last time
    if (!mounted) return;
    final res = await showDialog<_PayResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentDialog(initialPartyId: invPartyId, kind: kind, isReturn: widget.isReturn, number: number, total: totals.total, boxes: boxes, old: widget.editing, cur: invCur),
    );
    if (res == null) return;
    await save(res);
  }

  /// البيع السريع: cash into the first box, no dialog.
  Future<void> quickSale() async {
    if (lines.isEmpty) return needItems();
    if (boxes.isEmpty) return toast(context, 'اختر الصندوق');
    if (!await serialsOk()) return;
    await save(_PayResult(boxes.first['_id'] as int, totals.total, 0, null, null, null, const []));
  }

  Future<void> save(_PayResult res) async {
    double netOf(Line l) => InvoiceTotals.netOf(l, taxPct, taxIncluded);
    final sub = lines.fold<double>(0, (a, l) => a + l.total);
    final discountNet = sub > 0 ? lines.fold<double>(0, (a, l) => a + l.total * netOf(l)) / sub : 1.0;
    final profit = lines.fold<double>(0, (a, l) => a + l.price * l.qty * netOf(l) - l.cost * (l.qty + l.bonus)) - discountValue * discountNet;
    // prices, discount and payments are typed in the invoice currency; the books stay in the main one
    final f = conv(invCur, Prefs.currency);
    if (f == 0) return toast(context, 'أدخل سعر صرف $invCur مقابل ${Prefs.currency} من أسعار الصرف أولًا');
    final dv = discountValue;
    void scale(double k) {
      if (k == 1) return;
      for (final l in lines) {
        l.price *= k;
        l.cost *= k;
      }
    }
    scale(f);
    try {
      final id = await Svc.saveInvoice(
        kind: kind,
        number: typedNumber,
        isReturn: widget.isReturn,
        partyId: res.partyId,
        partyName: res.partyName,
        lines: lines,
        discount: dv * f,
        taxPercent: taxPct,
        taxIncluded: taxIncluded,
        paid: res.paid * f,
        boxId: res.boxId,
        notes: [notes, res.reference ?? ''].where((e) => e.isNotEmpty).join(' - '),
        date: date,
        cashier: widget.editing == null ? Prefs.cashier : '${widget.editing!['cashier'] ?? ''}',
        replaces: widget.editing?['_id'] as int?,
        origInvoice: widget.origInvoice ?? widget.editing?['origInv'] as int?,
        payMeth: res.method,
        installments: [for (final (d, a) in res.installments) (d, a * f)],
      );
      typedNumber = null;
      if (!mounted) return;
      if (widget.editing != null) {
        toast(context, 'تم تعديل الفاتورة');
        setState(() => lines.clear());
        leaveArmed = true;
        Navigator.pop(context, true);
        return;
      }
      if (sale && !widget.isReturn && Prefs.b('lowStockAlert')) {
        final min = Prefs.i('lowStockMin', 5);
        for (final l in lines) {
          final p = products.where((x) => x['_id'] == l.productId).firstOrNull;
          if (p == null || (p['isServProd'] ?? 0) == 1) continue;
          final left = ((p['quantity'] as num?) ?? 0) - (l.qty + l.bonus) * l.factor;
          if (left <= min) {
            toast(context, 'تنبيه: وصلت كمية ${l.name} إلى ${money(left)} (الحد الأدنى $min)');
            break;
          }
        }
      }
      if (sale && !widget.isReturn && Prefs.b('showProfit') && can('عرض أرباح فواتير المبيعات')) toast(context, 'ربح الفاتورة: ${money(profit)}');
      // the report chosen on the home screen (58, 80 or A4) prints by itself
      if (Prefs.b(sale ? 'autoPrintSale' : 'autoPrintBuy', true)) {
        await PdfService.print(kind, id, roll: !Thermal.a4);
      } else {
        menuDialog(context, 'تم حفظ الفاتورة', [
          ('عرض / طباعة PDF', () => PdfService.print(kind, id)),
          ('طباعة إيصال 58مم', () => PdfService.print(kind, id, roll: true)),
          ('مشاركة PDF', () => PdfService.share(kind, id)),
        ]);
      }
      if (!mounted) return;
      if (!widget.isReturn && res.partyId != null) {
        await (sale ? notifyClientInvoice : notifySupplierInvoice)(res.partyId!, id);
        if (!mounted) return;
      }
      setState(() {
        lines.clear();
        discount.clear();
        hiddenTotal = null;
        notes = '';
        date = DateTime.now();
      });
      load();
    } catch (e) {
      scale(1 / f);
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = totals;
    final found = matches;
    final wide = sale && Prefs.b('splitScreen', true) && MediaQuery.orientationOf(context) == Orientation.landscape;
    final typing = Prefs.b('showTotalTopKeys') && MediaQuery.viewInsetsOf(context).bottom > 0;
    final buttonLabel = widget.isReturn ? 'إتمام إضافة فاتورة المردود' : (sale ? 'إتمام عملية البيع' : 'إتمام عملية الشراء');
    return PopScope(
      canPop: widget.editing == null || lines.isEmpty || leaveArmed,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() => leaveArmed = true);
        toast(context, 'إضغط مرة أخرى للرجوع');
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) setState(() => leaveArmed = false);
        });
      },
      child: Scaffold(
      appBar: AppBar(
        title: Prefs.b('showTotalTop') && t.total > 0 && hiddenTotal != t.total
            ? GestureDetector(
                onTap: () => setState(() => hiddenTotal = t.total),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text('الإجمالي : ${money(t.total)}', style: const TextStyle(color: C.blue2, fontWeight: FontWeight.bold, fontSize: 24))),
                ),
              )
            : FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(title),
          if (sale && widget.editing == null && Prefs.taxEnabled) ...[
            const SizedBox(width: 8),
            PopupMenuButton<bool>(
              color: C.card,
              onSelected: (v) => setState(() {
                taxInvoice = v;
                for (final l in lines) {
                  final p = products.where((x) => x['_id'] == l.productId).firstOrNull;
                  if (p != null) {
                    l.price /= gross(l);
                    l.taxRate = InvoiceTotals.rateFor(p, sale, taxPct);
                    l.price *= gross(l);
                    listPrice[l] = l.price;
                    l.rev++;
                  }
                }
              }),
              itemBuilder: (_) => [
                for (final v in [false, true]) PopupMenuItem(value: v, child: Row(children: [Icon(Icons.check, size: 16, color: taxInvoice == v ? Colors.white : Colors.transparent), const SizedBox(width: 6), Text(v ? 'ضريبية' : 'عادية', style: const TextStyle(color: Colors.white))])),
              ],
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(14)), child: Text(taxInvoice ? 'ضريبية' : 'عادية', style: const TextStyle(fontSize: 13))),
            ),
          ],
          const SizedBox(width: 10),
          SizedBox(
            width: 92,
            child: TextField(
              controller: numberCtl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(filled: false, contentPadding: const EdgeInsets.symmetric(vertical: 5), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Colors.white54)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: Colors.white54))),
              onChanged: (v) {
                typedNumber = int.tryParse(v) ?? 0;
                number = typedNumber!;
              },
            ),
          ),
        ])),
        actions: [
          IconButton(
            tooltip: sale ? 'إنشاء عرض سعر' : 'إنشاء أمر شراء',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () async {
              notes = await quoteDialog(context, sale: sale, number: number, lines: lines, notes: notes);
            },
          ),
        ],
      ),
      body: _layout(wide, [
        if (scanning)
          InlineScanner(onCode: (v) {
            search.text = v;
            submitSearch(v);
            setState(() {});
          }),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(textDirection: TextDirection.rtl, children: [
            if (lines.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 14), child: Text('${lines.length}')),
            InkWell(onTap: pickDate, child: Padding(padding: const EdgeInsets.all(4), child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [
              Text('${date.hour % 12 == 0 ? 12 : date.hour % 12}:${date.minute.toString().padLeft(2, '0')} ${date.hour < 12 ? 'ص' : 'م'}', style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 10),
              Text('${date.day.toString().padLeft(2, '0')}-${date.month.toString().padLeft(2, '0')}-${date.year}', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 13)),
            ]))),
            const SizedBox(width: 8),
            InkWell(onTap: pickInvoiceCurrency, borderRadius: BorderRadius.circular(12), child: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(border: Border.all(color: Colors.white70), borderRadius: BorderRadius.circular(12)), child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.arrow_drop_down, size: 16), Text(invCur, style: const TextStyle(fontSize: 12))]))),
            const Spacer(),
            if (slot != null && slots.length > 1) InkWell(onTap: screensDialog, child: Padding(padding: const EdgeInsets.all(4), child: Text('شاشة ${slots.indexOf(slot!) + 1}', style: const TextStyle(fontSize: 13)))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Row(children: [
            IconButton(tooltip: 'قراءة الباركود بالكاميرا', icon: const Icon(Icons.qr_code_scanner), onPressed: () => setState(() => scanning = !scanning)),
            IconButton(
              tooltip: sale ? 'إضافة عميل للفاتورة' : 'إضافة مورد للفاتورة',
              icon: Icon(Icons.contact_page, color: invPartyId == null ? Colors.white : Colors.lightGreenAccent),
              onPressed: pickParty,
            ),
            Expanded(
              child: Shake(on: emptyTried && lines.isEmpty, child: WField(
                error: emptyTried && lines.isEmpty,
                c: search,
                focus: searchFocus,
                autofocus: Prefs.b('extScanner'),
                hint: 'ابحث عن صنف',
                fill: Colors.white,
                prefix: const Icon(Icons.search, color: Colors.black38, size: 18),
                suffix: search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 16, color: Colors.black54), onPressed: () => setState(search.clear)),
                onChanged: (_) => setState(() {}),
                onSubmitted: submitSearch,
              )),
            ),
            IconButton(tooltip: 'عرض الأصناف بالصور', icon: const Icon(Icons.photo_library), onPressed: openPicker),
            IconButton(tooltip: 'إضافة صنف جديد', icon: const Icon(Icons.add_business_outlined), onPressed: addNewProduct),
          ]),
        ),
        if (found.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 300),
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 3))]),
            clipBehavior: Clip.antiAlias,
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [for (final p in found) suggestion(p)]),
          ),
        const THead(['الإجمالي', 'الكمية', 'السعر', 'الصنف'], flex: [2, 2, 2, 3]),
        Expanded(
          child: ListView.builder(
            itemCount: lines.length,
            itemBuilder: (_, i) {
              final l = lines[i];
              return Dismissible(
                key: ObjectKey(l),
                direction: Prefs.b('noSwipeDelete') ? DismissDirection.none : DismissDirection.horizontal,
                background: Container(color: Colors.red),
                onDismissed: (_) => removeLine(i),
                child: TRow([
                  Text(money(l.total)),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    GestureDetector(onTap: () => typeQty(l), child: Text('${money(l.qty)}${l.bonus > 0 ? ' +${money(l.bonus)}' : ''} ${l.unit}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12))),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      _step(Icons.remove, Colors.red, () => stepQty(l, -1)),
                      _step(Icons.add, Colors.green, () => stepQty(l, 1)),
                    ]),
                  ]),
                  SizedBox(
                    width: 64,
                    child: TextFormField(
                      key: ValueKey((l, l.rev)),
                      readOnly: priceLocked,
                      initialValue: money(l.price).replaceAll(',', ''),
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(color: Colors.black87, fontSize: 12),
                      decoration: const InputDecoration(isDense: true, filled: true, fillColor: C.field, border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide.none), contentPadding: EdgeInsets.symmetric(vertical: 6)),
                      onChanged: (v) => setState(() {
                        final base = listPrice[l] ?? 0;
                        // «السعر حسب الكمية»: the typed amount sets the quantity instead of the price
                        if (sale && !widget.isReturn && Prefs.b('priceByQty') && base > 0) {
                          l.qty = num0(v) / base;
                        } else {
                          l.price = num0(v);
                        }
                      }),
                    ),
                  ),
                  Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                ], flex: const [2, 2, 2, 3], index: i, onTap: () => editLine(l)),
              );
            },
          ),
        ),
      ], typing
          ? Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Text('الإجمالي: ${money(t.total)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
            )
          : Container(
          decoration: BoxDecoration(color: C.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(22)), border: Border.all(color: Colors.white12)),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontSize: 12),
            child: mini ? miniPanel(t, buttonLabel) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white), onPressed: () => setState(() => mini = true)),
              Row(children: [
                _dropPill(store, ['جميع المخازن', ...stores], (v) => setState(() => store = v)),
                const Spacer(),
                IconButton(
                  tooltip: 'عرض الأصناف بالصور',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.grid_view, color: Colors.white),
                  onPressed: openPicker,
                ),
                if (multi)
                  IconButton(
                    tooltip: 'شاشات الفواتير',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.format_list_numbered, color: Colors.white),
                    onPressed: screensDialog,
                  ),
                const Spacer(),
                _dropPill(currency, ['الكل', ...currencies], (v) => setState(() => currency = v)),
              ]),
              if (Prefs.taxEnabled) Text('الضريبة : ${money(t.tax)} ${currencySymbol(invCur)}', style: const TextStyle(color: Colors.lightBlueAccent)),
              const SizedBox(height: 8),
              profitLine(),
              if (!sale)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF1E9BC9), width: 1.5)),
                  child: Text('الإجمالي : ${money(t.total)} ${currencySymbol(invCur)}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.bold)),
                )
              else
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('الإجمالي :', style: TextStyle(fontSize: 14)), const SizedBox(height: 4), _box(money(lines.fold<double>(0, (a, l) => a + l.total)), cur: true)])),
                if (sale && !Prefs.b('blockDiscount') && can('السماح بالخصومات عند عملية البيع')) ...[
                  const SizedBox(width: 8),
                  Expanded(child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      _pill('خ مبلغ', !discountPct, () => setState(() => discountPct = false)),
                      const SizedBox(width: 4),
                      _pill('خصم %', discountPct, () => setState(() => discountPct = true)),
                    ]),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 44,
                      child: TextField(
                        controller: discount,
                        onChanged: (_) => setState(() {}),
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: const TextStyle(color: Colors.black87),
                        decoration: InputDecoration(isDense: true, filled: true, fillColor: Colors.white, hintText: discountPct ? 'خصم %' : 'خصم مبلغ', hintStyle: const TextStyle(color: Colors.black38), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E9BC9), width: 1.5)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF1E9BC9), width: 2.5))),
                      ),
                    ),
                  ])),
                  const SizedBox(width: 8),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('بعد الخصم :', style: TextStyle(fontSize: 14)), const SizedBox(height: 4), _box(money(t.total))])),
                ],
              ]),
              const SizedBox(height: 8),
              panelButtons(buttonLabel),
            ]),
          ),
        )),
    ),
    );
  }

  double get profitNow {
    double netOf(Line l) => InvoiceTotals.netOf(l, taxPct, taxIncluded);
    final sub = lines.fold<double>(0, (a, l) => a + l.total);
    final discountNet = sub > 0 ? lines.fold<double>(0, (a, l) => a + l.total * netOf(l)) / sub : 1.0;
    return lines.fold<double>(0, (a, l) => a + l.price * l.qty * netOf(l) - l.cost * (l.qty + l.bonus)) - discountValue * discountNet;
  }

  Widget profitLine() => sale && lines.isNotEmpty && can('عرض أرباح فواتير المبيعات')
      ? Text('الربح : ${money(profitNow)} ${currencySymbol(invCur)}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Colors.white70))
      : const SizedBox.shrink();

  Widget panelButtons(String buttonLabel) => Row(children: [
        if (sale && widget.editing == null && Prefs.b('quickSale', true)) ...[
          Expanded(child: GradBtn(widget.isReturn ? 'مردود سريع' : 'بيع سريع', height: 42, red: widget.isReturn, onTap: quickSale)),
          const SizedBox(width: 8),
        ],
        Expanded(child: GradBtn(buttonLabel, height: 42, red: widget.isReturn, onTap: checkout)),
      ]);

  Widget miniPanel(InvoiceTotals t, String buttonLabel) => Column(mainAxisSize: MainAxisSize.min, children: [
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.keyboard_arrow_up, color: Colors.white), onPressed: () => setState(() => mini = false)),
        Text('الإجمالي : ${money(t.total)} ${currencySymbol(invCur)}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        profitLine(),
        const SizedBox(height: 6),
        panelButtons(buttonLabel),
      ]);

  Widget _step(IconData i, Color c, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: Container(margin: const EdgeInsets.symmetric(horizontal: 2), width: 22, height: 22, decoration: BoxDecoration(color: c, shape: BoxShape.circle), child: Icon(i, size: 16, color: Colors.white)),
      );

  Future<void> openPicker() => productPicker(
              context, visible,
              buy: !sale,
              onPick: addProduct,
              qtyOf: (p) => lines.where((l) => l.productId == p['_id']).fold<double>(0, (a, l) => a + l.qty),
              unitOf: (p) => lines.where((l) => l.productId == p['_id']).firstOrNull?.unit ?? '',
              onStep: (p, d) {
                final l = lines.where((l) => l.productId == p['_id']).firstOrNull;
                if (l != null) stepQty(l, d);
              },
              totals: () => (count: lines.length, total: lines.fold<double>(0, (a, l) => a + l.total)),
            );

  Future<void> showLastPrice(Map<String, Object?> p) async {
    final r = await (await Db.get()).query('saleinvoicestrans',
        columns: ['price'], where: 'product_id = ? AND returnedinvoice = 0', whereArgs: [p['_id']], orderBy: '_id DESC', limit: 1);
    if (!mounted || r.isEmpty) return;
    toast(context, 'آخر سعر بيع لـ ${p['name']}: ${money(r.first['price'] as num)}');
  }

  Future<void> typeQty(Line l) async {
    final t = TextEditingController(text: money(l.qty).replaceAll(',', ''));
    if (!await appDialog(context, 'الكمية', content: WField(c: t, number: true, center: true, autofocus: true), ok: 'حفظ')) return;
    final v = num0(t.text);
    if (v <= 0 || !mounted) return;
    if (l.maxBase != null && v * l.factor > l.maxBase! + 1e-6) return toast(context, 'لا يمكن إرجاع أكثر من الكمية المتاحة');
    setState(() {
      l.qty = v;
      l.rev++;
    });
  }

  void stepQty(Line l, int d) {
    final i = lines.indexOf(l);
    if (d < 0 && l.qty <= 1) return removeLine(i);
    if (d > 0) beep();
    setState(() => l.qty += d);
  }

  void removeLine(int i) {
    final l = lines[i];
    setState(() => lines.removeAt(i));
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: const Text('تم حذف الصنف من القائمة'),
        action: SnackBarAction(label: 'تراجع', onPressed: () => setState(() => lines.insert(i.clamp(0, lines.length), l))),
      ));
  }

  Widget _layout(bool wide, List<Widget> top, Widget panel) => wide
      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(children: top)),
          SizedBox(width: 300, child: SingleChildScrollView(child: panel)),
        ])
      : Column(children: [...top, panel]);

  Widget _filter(String value, List<String> items, ValueChanged<String> on) => DropdownButton<String>(
        value: items.contains(value) ? value : items.first,
        isDense: true,
        dropdownColor: C.card,
        iconEnabledColor: Colors.white,
        underline: const SizedBox(),
        style: const TextStyle(color: Colors.white, fontSize: 13),
        items: [for (final s in items) DropdownMenuItem(value: s, child: Text(s))],
        onChanged: (v) => on(v!),
      );

  Widget _dropPill(String value, List<String> items, ValueChanged<String> on) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white24)),
        child: DropdownButton<String>(
          value: items.contains(value) ? value : items.first,
          isDense: true,
          dropdownColor: C.card,
          iconEnabledColor: Colors.white,
          underline: const SizedBox(),
          style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold, fontFamily: AppTheme.uiFamily),
          items: [for (final s in items) DropdownMenuItem(value: s, child: Text(s == 'جميع المخازن' ? 'كل المخازن' : (s == 'الكل' ? 'كل العملات' : s)))],
          onChanged: (v) => on(v!),
        ),
      );

  Widget _box(String v, {bool cur = false}) => Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
        child: cur
            ? Text.rich(TextSpan(children: [TextSpan(text: '$v ', style: const TextStyle(color: Colors.black87)), TextSpan(text: currencySymbol(invCur), style: const TextStyle(color: C.blue2))]))
            : Text(v, style: const TextStyle(color: Colors.black87)),
      );

  Widget _pill(String t, bool on, VoidCallback tap) => GestureDetector(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: on ? Colors.transparent : C.blue, border: Border.all(color: on ? Colors.white : Colors.transparent), borderRadius: BorderRadius.circular(12)),
          child: Text(t, style: const TextStyle(fontSize: 10, color: Colors.white)),
        ),
      );
}

class _PayResult {
  final int boxId;
  final double paid;
  final int method;
  final String? reference;
  final int? partyId;
  final String? partyName;
  final List<(DateTime, double)> installments;
  _PayResult(this.boxId, this.paid, this.method, this.reference, this.partyId, this.partyName, this.installments);
}

class PaymentDialog extends StatefulWidget {
  final Kind kind;
  final bool isReturn;
  final int number;
  final double total;
  final List<Map<String, Object?>> boxes;
  final int? initialPartyId;
  final Map<String, Object?>? old;
  /// The currency of the invoice, for the symbols beside the amounts.
  final String cur;
  const PaymentDialog({super.key, required this.kind, required this.isReturn, required this.number, required this.total, required this.boxes, this.old, this.initialPartyId, this.cur = ''});
  @override
  State<PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<PaymentDialog> {
  int mode = 0; // 0 cash, 1 credit, 2 installments (sales only)
  int method = 0; // 0 cash, 1 card, 2 bank transfer
  int? boxId;
  late List<Map<String, Object?>> boxes = widget.boxes;
  bool tried = false; // submit was pressed: mark the empty required fields
  final countFocus = FocusNode();
  final paid = TextEditingController();
  final ref = TextEditingController();
  final first = TextEditingController();
  final count = TextEditingController();
  bool monthly = true;
  DateTime firstDate = DateTime.now();
  Map<String, Object?>? party;
  List<Map<String, Object?>> parties = [];

  bool get sale => widget.kind == Kind.sale;

  @override
  void initState() {
    super.initState();
    boxId = widget.boxes.isEmpty ? null : widget.boxes.first['_id'] as int;
    paid.text = money(widget.total).replaceAll(',', '');
    final old = widget.old;
    if (old != null) {
      if (widget.boxes.any((b) => b['_id'] == old['boxId'])) boxId = old['boxId'] as int;
      method = (old['payMeth'] as int?) ?? 0;
      if (old['type'] != 1) {
        mode = 1;
        paid.text = '${old['prepayment']}';
      }
    }
    if (old == null && sale && !widget.isReturn) {
      final pref = Prefs.s('saleMode');
      mode = pref == 'نقدا' ? 0 : pref == 'آجل' ? 1 : pref == 'تقسيط' ? 2 : Prefs.i('lastSaleMode');
      if (mode == 1) paid.text = '0';
    }
    loadParties();
  }

  Future<void> loadParties() async {
    final d = await Db.get();
    final r = await d.query(widget.kind.partyTable, where: 'isArchived IS NULL OR isArchived = 0', orderBy: 'name COLLATE NOCASE');
    if (!mounted) return;
    setState(() {
      parties = r;
      party ??= r.where((p) => p['_id'] == (widget.initialPartyId ?? widget.old?['client_id'])).firstOrNull;
    });
  }

  double get paidV => mode == 2 ? num0(first.text) : num0(paid.text);
  double get remain {
    final left = widget.total - paidV;
    return left < 0.01 ? 0 : left;
  }
  double get instAmount {
    final n = num0(count.text);
    return n <= 0 ? 0 : remain / n;
  }

  Widget row(String label, Widget field) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [SizedBox(width: 70, child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))), Expanded(child: field)]),
      );

  OutlineInputBorder _redBorder(double r) => OutlineInputBorder(borderRadius: BorderRadius.circular(r), borderSide: const BorderSide(color: C.red, width: 1.5));

  Widget numField(TextEditingController c, {bool ro = false, void Function(String)? on, String? hint, bool error = false, FocusNode? focus}) => SizedBox(
        height: 36,
        child: Shake(on: error, child: TextField(
          controller: c,
          focusNode: focus,
          readOnly: ro,
          onChanged: on ?? (_) => setState(() {}),
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(color: Colors.black87),
          decoration: InputDecoration(isDense: true, hintText: hint, hintStyle: const TextStyle(color: Colors.black38), filled: true, fillColor: ro ? C.field : Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
              enabledBorder: error ? _redBorder(4) : null, focusedBorder: error ? _redBorder(4) : null),
        )),
      );

  Future<void> newParty() async {
    if (!await guard(context, 'lockAddParty') || !mounted) return;
    final id = await Navigator.push<int>(context, MaterialPageRoute(builder: (_) => PartyForm(kind: widget.kind)));
    if (id == null) return;
    await loadParties();
    if (mounted) setState(() => party = parties.firstWhere((p) => p['_id'] == id));
  }

  Future<void> newBox() async {
    if (!await guard(context, 'lockSettings') || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const BoxSettings(addNow: true)));
    final b = await listBoxes();
    if (!mounted) return;
    setState(() {
      boxes = b;
      if (!b.any((x) => x['_id'] == boxId)) boxId = b.isEmpty ? null : b.first['_id'] as int;
    });
  }

  @override
  void dispose() {
    countFocus.dispose();
    super.dispose();
  }

  String get submitLabel {
    if (widget.isReturn) return sale ? 'تسجيل كمردود مبيعات' : 'تسجيل كمردود مشتريات';
    return sale ? 'تسجيل عملية البيع' : 'تسجيل عملية الشراء';
  }

  void submit() {
    final needParty = mode != 0 || remain > 0.0001;
    final noParty = needParty && party == null;
    final noCount = mode == 2 && num0(count.text).toInt() <= 0;
    setState(() => tried = true);
    shakeRequired();
    if (noCount) countFocus.requestFocus();
    if (noParty) return toast(context, 'الرجاء اختيار ${widget.kind.partyLabel}');
    if (noCount) return toast(context, monthly ? 'أدخل عدد الأشهر' : 'أدخل عدد الأسابيع');
    if (boxId == null) return toast(context, 'اختر الصندوق');
    final limit = (party?['money_limitOne'] as num?)?.toDouble() ?? 0;
    if (sale && !widget.isReturn && remain > 0.0001 && limit > 0 && ((party?['totalremainOne'] as num?) ?? 0) + remain > limit) {
      return toast(context, 'تجاوز العميل الحد الأقصى للمديونية (${money(limit)})');
    }
    final insts = <(DateTime, double)>[];
    if (mode == 2) {
      final n = num0(count.text).toInt();
      for (var i = 0; i < n; i++) {
        final due = monthly ? DateTime(firstDate.year, firstDate.month + i, firstDate.day) : firstDate.add(Duration(days: 7 * i));
        insts.add((due, instAmount));
      }
    }
    if (sale && !widget.isReturn) Prefs.setI('lastSaleMode', mode);
    Navigator.pop(context, _PayResult(boxId!, paidV, method, ref.text.trim().isEmpty ? null : ref.text.trim(), party?['_id'] as int?, party?['name'] as String?, insts));
  }

  /// Pill segment of the payment dialog: the chosen one is blue with a white outline.
  Widget seg(String label, bool on, VoidCallback tap) => Expanded(
        child: GestureDetector(
          onTap: tap,
          child: Container(
            alignment: Alignment.center,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: on ? C.blue2 : Colors.transparent,
              border: Border.all(color: on ? Colors.white : Colors.white54, width: on ? 2 : 1),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.white)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final names = ['نقدا', 'آجل', if (sale && !widget.isReturn) 'تقسيط'];
    return Dialog(
      backgroundColor: C.bg,
      insetPadding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${widget.isReturn ? (sale ? 'مردود مبيعات' : 'مردود مشتريات') : (sale ? 'فاتورة مبيعات' : 'فاتورة مشتريات')} رقم ${widget.number}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Row(children: [
            Text(widget.isReturn == (sale) ? 'خصم من :' : 'إضافة لـ :', style: const TextStyle(fontSize: 12)),
            const SizedBox(width: 8),
            DropdownButton<int>(
              value: boxId,
              isDense: true,
              dropdownColor: C.card,
              items: [for (final b in boxes) DropdownMenuItem(value: b['_id'] as int, child: Text('${b['name']}', style: const TextStyle(fontSize: 12)))],
              onChanged: (v) => setState(() => boxId = v),
            ),
            const Spacer(),
            IconButton(tooltip: 'إضافة صندوق', icon: const Icon(Icons.add_circle_outline, color: Colors.white), onPressed: newBox),
          ]),
          Row(children: [
            for (var i = 0; i < names.length; i++)
              seg(names[i], mode == i, () => setState(() {
                    mode = i;
                    tried = false;
                    // credit starts with nothing paid, cash with the full amount
                    paid.text = i == 0 ? money(widget.total).replaceAll(',', '') : '';
                  })),
          ]),
          const Padding(padding: EdgeInsets.only(top: 8, bottom: 4), child: Text('طريقة الدفع :', style: TextStyle(fontSize: 11))),
          Row(children: [
            seg('دفع نقدي', method == 0, () => setState(() => method = 0)),
            seg('بطاقة/شبكة', method == 1, () => setState(() => method = 1)),
            seg('تحويل بنكي', method == 2, () => setState(() => method = 2)),
          ]),
          if (method != 0) Padding(padding: const EdgeInsets.only(top: 8), child: WField(c: ref, hint: method == 2 ? 'ادخل رقم الحوالة أو مرجع التحويل (اختياري)' : 'ادخل رقم الإيصال (اختياري)')),
          row('الإجمالي', numField(TextEditingController(text: money(widget.total).replaceAll(',', '')), ro: true)),
          if (mode != 2) row('مدفوع', numField(paid, hint: '0')),
          if (mode == 2) ...[
            row('الدفعة الأولى', numField(first)),
            row('المتبقي', numField(TextEditingController(text: money(remain).replaceAll(',', '')), ro: true)),
            Row(children: [seg('اسبوعي', !monthly, () => setState(() => monthly = false)), seg('شهري', monthly, () => setState(() => monthly = true))]),
            row(monthly ? 'عدد الأشهر' : 'عدد الأسابيع', numField(count, focus: countFocus, error: tried && num0(count.text).toInt() <= 0)),
            row('قيمة القسط', numField(TextEditingController(text: money(instAmount).replaceAll(',', '')), ro: true)),
            row('تاريخ أول قسط', GestureDetector(
              onTap: () async {
                final d = await showDatePicker(context: context, initialDate: firstDate, firstDate: DateTime(2000), lastDate: DateTime(2100), locale: const Locale('ar'));
                if (d != null) setState(() => firstDate = d);
              },
              child: Container(height: 36, alignment: Alignment.center, color: Colors.white, child: Text('${firstDate.year}-${firstDate.month}-${firstDate.day}', style: const TextStyle(color: Colors.black87))),
            )),
          ] else ...[
            row('باقي', numField(TextEditingController(text: money(remain).replaceAll(',', '')), ro: true)),
          ],
          const SizedBox(height: 10),
          Row(children: [
            GradBtn(sale ? 'عميل جديد' : 'مورد جديد', height: 28, onTap: newParty),
            const Spacer(),
            Text('تسجيل الفاتورة لحساب ${sale ? 'عميل' : 'مورد'}', style: const TextStyle(fontSize: 12)),
          ]),
          Text('يظهر ${sale ? 'العملاء' : 'الموردين'} حسب عملة الصندوق المحدد', style: const TextStyle(fontSize: 9, color: Colors.white54)),
          const SizedBox(height: 4),
          Shake(on: tried && party == null && (mode != 0 || remain > 0.0001), child: Autocomplete<Map<String, Object?>>(
            // rebuilt after "new party" so the field shows the chosen name
            key: ValueKey(parties.length),
            initialValue: TextEditingValue(text: '${party?['name'] ?? ''}'),
            displayStringForOption: (o) => '${o['name']}',
            optionsBuilder: (v) => parties.where((p) => '${p['name']}'.contains(v.text)),
            onSelected: (o) => setState(() => party = o),
            fieldViewBuilder: (c, ctl, fn, _) => TextField(
              controller: ctl,
              focusNode: fn,
              style: const TextStyle(color: Colors.black87),
              onChanged: (v) {
                if (party != null && v != party!['name']) setState(() => party = null);
              },
              decoration: InputDecoration(hintText: 'ابحث أو اكتب اسم ${sale ? 'العميل' : 'المورد'}', hintStyle: TextStyle(color: tried && party == null && (mode != 0 || remain > 0.0001) ? C.red : Colors.black38, fontSize: 13), filled: true, fillColor: C.field, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                  enabledBorder: tried && party == null && (mode != 0 || remain > 0.0001) ? _redBorder(8) : null,
                  focusedBorder: tried && party == null && (mode != 0 || remain > 0.0001) ? _redBorder(8) : null),
            ),
            optionsViewBuilder: (c, onSel, opts) => Align(
              alignment: Alignment.topRight,
              child: Material(
                color: Colors.white,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180, maxWidth: 280),
                  child: ListView(shrinkWrap: true, children: [for (final o in opts) ListTile(dense: true, title: Text('${o['name']}', style: const TextStyle(color: Colors.black87)), onTap: () => onSel(o))]),
                ),
              ),
            ),
          )),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            GradBtn('إلغاء', red: true, onTap: () => Navigator.pop(context)),
            GradBtn(submitLabel, onTap: submit),
          ]),
        ]),
      ),
    );
  }
}

/// One open sales screen: an invoice or a return, with its unsaved lines.
class ScreenSlot {
  final bool isReturn;
  List<Line> lines = [];
  String? currency;
  ScreenSlot(this.isReturn);
}
