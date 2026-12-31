import 'package:flutter/material.dart';

import '../names.dart';
import '../prefs.dart';
import '../ui.dart';
import '../widgets.dart';

/// «تخصيص مسميات النظام»: the words of the system, renamed to suit the business.
class NamesScreen extends StatefulWidget {
  const NamesScreen({super.key});
  @override
  State<NamesScreen> createState() => _NamesScreenState();
}

class _NamesScreenState extends State<NamesScreen> {
  static const icons = [Icons.people, Icons.storefront, Icons.receipt_long, Icons.inventory_2, Icons.account_balance_wallet, Icons.badge];
  final fields = <String, TextEditingController>{
    for (final g in nameGroups)
      for (final f in g.$2) f.$1: TextEditingController(text: Prefs.s('nm_${f.$1}', f.$3)),
  };
  final open = <int>{};

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    FocusScope.of(context).unfocus();
    for (final g in nameGroups) {
      for (final f in g.$2) {
        final v = fields[f.$1]!.text.trim();
        // an empty or unchanged field means the built-in word
        await Prefs.setS('nm_${f.$1}', v == f.$3 ? '' : v);
        if (v.isEmpty) fields[f.$1]!.text = f.$3;
      }
    }
    if (mounted) toast(context, 'تم الحفظ');
  }

  Future<void> restore() async {
    final ok = await navyDialog(context, 'استعادة المسميات الافتراضية؟',
        ok: 'استعادة', content: const Text('سيتم إعادة جميع المسميات إلى قيمها الافتراضية، هل تريد المتابعة؟', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)));
    if (!ok) return;
    for (final g in nameGroups) {
      for (final f in g.$2) {
        await Prefs.setS('nm_${f.$1}', '');
        fields[f.$1]!.text = f.$3;
      }
    }
    if (mounted) setState(() {});
  }

  void help() => showDialog(
        context: context,
        builder: (_) => const BlurDialog(title: 'تخصيص مسميات النظام', children: [
          Text(
            'تتيح لك هذه الشاشة تخصيص مسميات الحقول داخل النظام بما يناسب طبيعة عملك\n'
            'يمكنك تغيير الأسماء مثل (عميل، مورد، فاتورة، سند قبض، مدين، دائن...) إلى أي مسمى تفضله\n'
            'ملاحظة: يمكنك دائمًا استعادة جميع المسميات إلى وضعها الافتراضي في أي وقت',
            style: TextStyle(color: Colors.white, height: 1.8),
          ),
        ]),
      );

  Widget group(int i) {
    final (title, list) = nameGroups[i];
    final shown = open.contains(i);
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF11314B), Color(0xFF163957)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(children: [
        InkWell(
          onTap: () => setState(() => shown ? open.remove(i) : open.add(i)),
          child: SizedBox(
            height: 46,
            child: Row(children: [
              Icon(icons[i], color: Colors.white70, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
              Icon(shown ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up, color: Colors.white70),
            ]),
          ),
        ),
        if (shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: LayoutBuilder(
              builder: (_, box) => Wrap(spacing: 8, runSpacing: 4, children: [
                for (final f in list) SizedBox(width: (box.maxWidth - 8) / 2, child: WField(c: fields[f.$1], label: f.$2, center: true)),
              ]),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'تخصيص مسميات النظام',
        actions: [
          IconButton(icon: const Icon(Icons.help_outline), onPressed: help),
          IconButton(icon: const Icon(Icons.history), onPressed: restore),
        ],
        fab: GradBtn('حفظ التغييرات', height: 40, width: 130, onTap: save),
        body: ListView(padding: const EdgeInsets.only(bottom: 80), children: [for (var i = 0; i < nameGroups.length; i++) group(i)]),
      );
}
