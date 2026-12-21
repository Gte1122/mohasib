import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../prefs.dart';
import '../thermal.dart';
import '../ui.dart';
import '../widgets.dart';

/// "إعدادات الطابعة" at the bottom of the home screen.
class PrinterPanel extends StatefulWidget {
  /// Asked before the panel opens (the settings lock).
  final Future<bool> Function() allow;
  const PrinterPanel({super.key, required this.allow});
  @override
  State<PrinterPanel> createState() => _PrinterPanelState();
}

class _PrinterPanelState extends State<PrinterPanel> {
  Future<void> run(Future<void> Function() action, [String? done]) async {
    try {
      await action();
      if (done != null && mounted) toast(context, done);
    } on PlatformException catch (e) {
      if (mounted) fail(context, e.message ?? 'طابعة البلوتوث غير متصلة، اختر طابعة ثم حاول مرة أخرى');
    }
  }

  /// "بحث عن طابعة": paired Bluetooth devices, or a USB connection attempt.
  Future<void> search() async {
    final usb = Thermal.usb;
    var list = <(String, String)>[];
    var busy = false;
    Future<void> load() async {
      if (usb) return Thermal.connect();
      list = await Thermal.devices();
    }

    if (!usb) await run(() => load());
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => BlurDialog(
          title: usb ? 'بحث عن طابعة USB' : 'بحث عن طابعة بلوتوث',
          actions: [
            GradBtn('رجوع', red: true, width: 88, height: 36, onTap: () => Navigator.pop(d)),
            GradBtn('تحديث', width: 88, height: 36, onTap: () async {
              set(() => busy = true);
              try {
                await load();
                if (d.mounted) toast(d, 'تم التحديث');
              } on PlatformException catch (e) {
                if (d.mounted) fail(d, e.message ?? 'تعذر البحث عن الطابعة');
              }
              if (d.mounted) set(() => busy = false);
            }),
          ],
          children: [
            Text(usb ? "اضغط 'تحديث' للبحث عن طابعات USB" : 'إذا لم تظهر الطابعات، تأكد من تشغيل البلوتوث ثم الاتصال بالطابعة من إعدادات الهاتف أولا', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 13)),
            if (busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            for (final x in list)
              Card(
                color: Colors.white10,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.print, color: Colors.white70),
                  trailing: const Icon(Icons.bluetooth, color: Colors.white70),
                  title: Text(x.$1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
                  subtitle: Text(x.$2, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  onTap: () async {
                    await Prefs.setS('btName', x.$1);
                    await Prefs.setS('btAddress', x.$2);
                    if (d.mounted) Navigator.pop(d);
                  },
                ),
              ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  static const names = {'bt': 'بلوتوث', 'usb': 'USB', 'wifi': 'Wifi Network', 'ext': 'خارج التطبيق', 'sunmi': 'جهاز Sunmi'};

  /// Runs [f] after the settings lock allows it.
  Future<void> guarded(Future<void> Function() f) async {
    if (await widget.allow() && mounted) await f();
    if (mounted) setState(() {});
  }

  Future<void> setType(String v) => guarded(() async {
        await Prefs.setB('thermalSunmi', v == 'sunmi');
        await Prefs.setS('printerType', v);
      });

  Future<void> wifi() async {
    final c = TextEditingController(text: Thermal.ip);
    await showDialog<void>(
      context: context,
      builder: (d) => Dialog(
        backgroundColor: C.card,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('بحث طابعة وايفاي او شبكة', style: TextStyle(color: Colors.white, fontSize: 17)),
            const SizedBox(height: 10),
            const Text('ادخل عنوان IP للطابعة الخاص بالطابعة بالشبكة\n(يمكنك معرفته من ورقة الإعدادات للطابعة)', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 14),
            WField(c: c, hint: 'IP Address', number: true, center: true),
            const SizedBox(height: 10),
            GradBtn('اتصال بالطابعة', width: double.infinity, onTap: () async {
              await Prefs.setS('printerIp', c.text.trim());
              await run(Thermal.connect, 'تم الاتصال بالطابعة');
            }),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(d), child: const Text('رجوع')),
              const SizedBox(width: 14),
              FilledButton(style: FilledButton.styleFrom(backgroundColor: C.blue2), onPressed: () => c.text = Thermal.ip, child: const Text('تحديث')),
            ]),
          ]),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> a4Dialog() => showDialog<void>(
        context: context,
        builder: (d) => StatefulBuilder(builder: (d, set) {
          final v = Prefs.s('a4Action', 'open');
          const acts = {'open': 'فتح كمستند A4', 'share': 'مشاركة كمستند A4', 'image': 'مشاركة كصورة'};
          const notes = {
            'open': 'سيتم فتح الفواتير والسندات بصيغة A4 مباشرة بعد العملية عند تفعيل الطباعة التلقائية من الاعدادات > اعدادات الطباعة > طباعة الفواتير/السندات تلقائيا.',
            'share': 'سيتم مشاركة الفواتير والسندات كملف A4 جاهز للطباعة عند تفعيل الطباعة التلقائية من الاعدادات > اعدادات الطباعة > طباعة الفواتير/السندات تلقائيا.',
            'image': 'سيتم إرسال الفواتير والسندات كصورة عند تفعيل الطباعة التلقائية من الاعدادات > اعدادات الطباعة > طباعة الفواتير/السندات تلقائيا.',
          };
          const white = TextStyle(color: Colors.white, fontSize: 13);
          return Dialog(
            backgroundColor: C.card,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('اختر الطريقة المفضلة للطباعة', style: TextStyle(color: Colors.white, fontSize: 17)),
                const SizedBox(height: 10),
                const Text('عند اختيار تنسيق A4 لطباعة المستندات، يمكنك تحديد الإجراء المطلوب بعد كل عملية، مثل:\n- فتح المستند تلقائيا\n- أو مشاركته كملف\n- أو كصورة', style: white),
                Row(children: [
                  const Text('الاجراء الحالي: ', style: white),
                  DropdownButton<String>(
                    value: v,
                    dropdownColor: C.blue2,
                    style: white,
                    items: [for (final a in acts.entries) DropdownMenuItem(value: a.key, child: Text(a.value))],
                    onChanged: (x) async {
                      await Prefs.setS('a4Action', x!);
                      set(() {});
                    },
                  ),
                ]),
                Text(notes[v]!, style: white),
              ]),
            ),
          );
        }),
      );

  Widget paper(int mm) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: GradBtn(mm == 210 ? 'A4' : '$mm مم', height: 36, outlined: true, on: Prefs.i('paper', 58) == mm, onTap: () => guarded(() async {
                await Prefs.setI('paper', mm);
                if (mm == 210) await a4Dialog();
              })),
        ),
      );

  Widget pair(Widget a, Widget b) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Row(children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]),
      );

  @override
  Widget build(BuildContext context) {
    final type = Thermal.type;
    final name = type == 'wifi' ? Thermal.ip : Prefs.s('btName');
    final direct = type == 'bt' || type == 'usb' || type == 'wifi';
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [C.panelTop, C.panelBottom]), border: Border.all(color: C.panelBorder, width: 1.7), borderRadius: BorderRadius.circular(18)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          SizedBox(width: 32, child: type == 'sunmi' || type == 'ext' ? null : Icon(type == 'wifi' ? Icons.wifi : type == 'usb' ? Icons.usb : Icons.bluetooth, color: Colors.red, size: 20)),
          const Expanded(child: Text('إعدادات الطباعة', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 13))),
          PopupMenuButton<String>(
            color: C.blue2,
            onSelected: setType,
            itemBuilder: (_) => [for (final n in names.entries) CheckedPopupMenuItem(value: n.key, checked: n.key == type, child: Text(n.value, style: const TextStyle(color: Colors.white)))],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: C.blue2, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [Text(names[type] ?? type, style: const TextStyle(color: Colors.white, fontSize: 12)), const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 16)]),
            ),
          ),
        ]),
        Row(children: [paper(58), paper(80), paper(210)]),
        if (direct) ...[
          pair(
            Container(height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(12)), child: Text(name.isEmpty ? 'اسم الطابعة' : name, maxLines: 1, style: const TextStyle(color: Colors.white70, fontSize: 12))),
            GradBtn('اختر طابعة ${names[type]}', height: 36, onTap: () => guarded(type == 'wifi' ? wifi : search)),
          ),
          pair(
            GradBtn('قطع الاتصال', height: 36, onTap: () => run(Thermal.disconnect, 'تم قطع الاتصال')),
            GradBtn('تجربة الطباعة', height: 36, onTap: () => run(() => Thermal.test(), 'تم إرسال تجربة الطباعة')),
          ),
        ] else
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(type == 'sunmi' ? 'سيتم الطباعة مباشرة عبر طابعة جهاز Sunmi' : 'سيتم فتح الفواتير في برامج خارجية او عرض PDF', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ),
      ]),
    );
  }
}
