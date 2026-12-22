import 'package:flutter/material.dart';
import '../ui.dart';
import '../widgets.dart';

/// Picks (sale) or types one by one (buy) exactly up to [need] serial numbers.
/// Returns null when dismissed.
Future<List<String>?> pickSerials(BuildContext context, {required bool buy, required int need, required List<String> selected, required List<String> stock}) async {
  final chosen = [...selected];
  final t = TextEditingController();
  final ok = await appDialog(context, 'الأرقام التسلسلية',
      ok: 'حفظ',
      content: StatefulBuilder(builder: (c, set) {
        void add(String v) {
          v = v.trim();
          if (v.isEmpty || chosen.contains(v)) return;
          if (chosen.length >= need) return blockToast(c, 'تم تحديد العدد المطلوب ($need)');
          set(() => chosen.add(v));
        }

        void submit() {
          add(t.text);
          t.clear();
        }

        final found = stock.where((n) => n.contains(t.text.trim())).toList();
        return SizedBox(
          width: 320,
          height: 340,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            WField(
              c: t,
              center: true,
              hint: buy ? 'ادخل الرقم التسلسلي' : 'ابحث عن رقم تسلسلي',
              onChanged: (_) => set(() {}),
              onSubmitted: (_) {
                if (buy) submit();
              },
              suffix: buy ? IconButton(icon: const Icon(Icons.add_circle, color: C.blue), onPressed: submit) : null,
            ),
            Expanded(
              child: ListView(children: [
                Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${buy ? 'المضاف' : 'المختار'} (${chosen.length}/$need):', style: const TextStyle(fontWeight: FontWeight.bold))),
                if (chosen.isEmpty && buy) const Text('لم تتم إضافة أي رقم تسلسلي بعد', textAlign: TextAlign.center),
                for (var i = 0; i < chosen.length; i++)
                  ListTile(
                    dense: true,
                    leading: CircleAvatar(radius: 11, backgroundColor: buy ? C.blue : C.green, child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11))),
                    title: Text(chosen[i]),
                    trailing: IconButton(icon: const Icon(Icons.remove_circle_outline, color: C.red2), onPressed: () => set(() => chosen.removeAt(i))),
                  ),
                if (!buy) ...[
                  Text('المتاح في المخزن (${stock.length}):', style: const TextStyle(fontWeight: FontWeight.bold)),
                  for (final n in found)
                    CheckboxListTile(dense: true, value: chosen.contains(n), title: Text(n), onChanged: (v) {
                      if (v!) {
                        add(n);
                      } else {
                        set(() => chosen.remove(n));
                      }
                    }),
                ],
              ]),
            ),
          ]),
        );
      }));
  return ok ? chosen : null;
}
