import 'package:flutter/material.dart';
import '../import_logic.dart';
import '../ui.dart';
import '../widgets.dart';

/// Lets the user decide what happens to each clashing row; pops true to go on with the import.
class DuplicatesScreen extends StatefulWidget {
  final List<ImportItem> items;
  final List<Map<String, Object?>> saved;
  const DuplicatesScreen({super.key, required this.items, required this.saved});
  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  static const labels = {'skip': 'تخطي', 'replace': 'استبدال السابق', 'merge': 'إضافة الكمية للموجود', 'edit': 'تعديل الاسم أو الرقم'};
  late final dups = widget.items.where((i) => i.found.isNotEmpty).toList();

  void all(String a) => setState(() {
        for (final i in dups) {
          if (a == 'skip' || i.canUpdate) i.action = a;
        }
      });

  Widget field(String label, String value, void Function(String) set) => TextFormField(
        initialValue: value,
        style: const TextStyle(color: Colors.black87, fontSize: 13),
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (v) => set(v.trim()),
      );

  Widget card(ImportItem i) => Container(
        key: ObjectKey(i),
        margin: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
        child: Theme(
          data: ThemeData(brightness: Brightness.light, useMaterial3: true),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('في الملف: ${i.data['name']}  ${i.data['barcode'] ?? ''}', style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 13)),
            for (final p in i.found)
              Text('${p['_id'] == null ? 'مكرر داخل الملف' : 'موجود'}: ${p['name']}  ${p['barcode'] ?? ''}', style: const TextStyle(color: Colors.red, fontSize: 12)),
            Wrap(spacing: 6, children: [
              for (final e in labels.entries)
                if (i.canUpdate || e.key == 'skip' || e.key == 'edit')
                  ChoiceChip(label: Text(e.value, style: const TextStyle(fontSize: 11)), selected: i.action == e.key, onSelected: (_) => setState(() => i.action = e.key)),
            ]),
            if (i.action == 'edit') ...[
              field('اسم الصنف', i.name, (v) => i.name = v),
              field('رقم الصنف (الباركود)', i.barcode, (v) => i.barcode = v),
            ],
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'أصناف مكررة (${dups.length})',
        body: Column(children: [
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            const Text('للكل:', style: TextStyle(fontSize: 12)),
            for (final a in const ['skip', 'replace', 'merge']) TextButton(onPressed: () => all(a), child: Text(labels[a]!, style: const TextStyle(fontSize: 12))),
          ]),
          // not a ListView.builder: typed names must survive scrolling
          Expanded(child: SingleChildScrollView(child: Column(children: [for (final i in dups) card(i)]))),
          Padding(
            padding: const EdgeInsets.all(8),
            child: GradBtn('متابعة الاستيراد', width: double.infinity, height: 44, onTap: () {
              final error = checkChoices(widget.items, widget.saved);
              if (error != null) return toast(context, error);
              Navigator.pop(context, true);
            }),
          ),
        ]),
      );
}
