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
  bool open = false;

  Future<void> run(Future<void> Function() action, [String? done]) async {
    try {
      await action();
      if (done != null && mounted) toast(context, done);
    } on PlatformException catch (e) {
      if (mounted) toast(context, e.message ?? 'تعذر الاتصال بالطابعة');
    }
  }

  Future<void> choose() => run(() async {
        final list = await Thermal.devices();
        if (!mounted) return;
        if (list.isEmpty) return toast(context, 'اقرن الطابعة أولاً من إعدادات البلوتوث في الجهاز');
        final picked = await showDialog<(String, String)>(
          context: context,
          builder: (c) => SimpleDialog(
            backgroundColor: Colors.white,
            title: const Text('اختر طابعة بلوتوث', style: TextStyle(color: Colors.black87, fontSize: 15)),
            children: [
              for (final d in list)
                SimpleDialogOption(onPressed: () => Navigator.pop(c, d), child: Text(d.$1, style: const TextStyle(color: Colors.black87))),
            ],
          ),
        );
        if (picked == null) return;
        await Prefs.setS('btName', picked.$1);
        await Prefs.setS('btAddress', picked.$2);
        if (mounted) setState(() {});
      });

  Widget paper(int mm) => InkWell(
        onTap: () async {
          await Prefs.setI('paper', mm);
          setState(() {});
        },
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Prefs.i('paper', 58) == mm ? Icons.radio_button_checked : Icons.radio_button_off, color: C.blue2, size: 18),
            const SizedBox(width: 6),
            Text('$mm مم', style: const TextStyle(color: Colors.white)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final name = Prefs.s('btName');
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      decoration: BoxDecoration(color: C.card, border: Border.all(color: const Color(0xFF2B6F99)), borderRadius: BorderRadius.circular(12)),
      child: Column(children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.bluetooth, color: Colors.red),
          title: const Text('إعدادات الطابعة', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
          trailing: Icon(open ? Icons.arrow_drop_up : Icons.arrow_drop_down, color: Colors.white70),
          onTap: () async {
            if (!open && !await widget.allow()) return;
            if (mounted) setState(() => open = !open);
          },
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(children: [
              DropdownButton<String>(
                value: Prefs.s('printerType', 'bt'),
                dropdownColor: C.blue2,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                items: const [DropdownMenuItem(value: 'bt', child: Text('بلوتوث')), DropdownMenuItem(value: 'usb', child: Text('USB'))],
                onChanged: (v) async {
                  await Prefs.setS('printerType', v!);
                  setState(() {});
                },
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [paper(58), paper(80)]),
              if (!Thermal.usb)
                Row(children: [
                  Expanded(child: Text(name.isEmpty ? 'اسم الطابعة' : name, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70))),
                  Expanded(child: GradBtn('اختر طابعة بلوتوث', onTap: choose)),
                ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: GradBtn('قطع الاتصال', onTap: () => run(Thermal.disconnect, 'تم قطع الاتصال'))),
                const SizedBox(width: 6),
                Expanded(child: GradBtn('اتصال', onTap: () => !Thermal.usb && Thermal.address.isEmpty ? choose() : run(Thermal.connect, 'تم الاتصال بالطابعة'))),
              ]),
            ]),
          ),
      ]),
    );
  }
}
