import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'calc.dart';
import 'prefs.dart';

/// Bumped when «زر الحاسبة العائم» changes, so the button appears at once.
final calcSetting = ValueNotifier<int>(0);

/// The draggable calculator button shown above every screen.
class FloatingCalculator extends StatefulWidget {
  const FloatingCalculator({super.key});
  @override
  State<FloatingCalculator> createState() => _FloatingCalculatorState();
}

class _FloatingCalculatorState extends State<FloatingCalculator> {
  static const size = 56.0, purple = Color(0xFF6A6CF0), blue = Color(0xFF3B6FEA), keyColor = Color(0xFF2A2A2E);
  Offset? at;
  Offset panelShift = Offset.zero;
  bool open = false, idle = false;
  String text = '0';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    wake();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  /// Full colour now, faded again after a few seconds without a touch.
  void wake() {
    timer?.cancel();
    idle = false;
    timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => idle = true);
    });
  }

  Widget key(String k) {
    final op = const ['÷', '×', '-', '+', '='].contains(k);
    final red = k == 'C' || k == '⌫';
    return Padding(
      padding: const EdgeInsets.all(3),
      child: Material(
        color: op ? blue : keyColor,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => text = calcPress(text, k)),
          child: SizedBox(
            width: 60,
            height: 52,
            child: Center(
              child: k == '⌫'
                  ? const Icon(Icons.backspace_outlined, color: Colors.redAccent)
                  : Text(k, style: TextStyle(color: red ? Colors.redAccent : Colors.white, fontSize: 22)),
            ),
          ),
        ),
      ),
    );
  }

  Widget panel() => Material(
        color: const Color(0xFF161618),
        elevation: 12,
        borderRadius: BorderRadius.circular(24),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: 264,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // the handle and title move the panel
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => setState(() => panelShift += d.delta),
                  child: Column(children: [
                    Container(width: 36, height: 4, color: Colors.white24),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      IconButton(icon: const Icon(Icons.close, color: Colors.white70, size: 18), onPressed: () => setState(() => open = false)),
                      const Text('الحاسبة', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ]),
                  ]),
                ),
                Container(
                  height: 70,
                  alignment: Alignment.centerRight,
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 36))),
                ),
                for (final row in const [
                  ['C', '⌫', '%', '÷'],
                  ['7', '8', '9', '×'],
                  ['4', '5', '6', '-'],
                  ['1', '2', '3', '+'],
                  ['()', '0', '.', '='],
                ])
                  Row(mainAxisSize: MainAxisSize.min, children: [for (final k in row) key(k)]),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: calcSetting,
        builder: (context, _, __) {
          if (!Prefs.b('calcFloat')) return const SizedBox.shrink();
          final mq = MediaQuery.of(context);
          return SizedBox.expand(
            child: LayoutBuilder(builder: (context, box) {
              double within(double v, double min, double max) => v.clamp(min, max < min ? min : max).toDouble();
              final top = mq.padding.top, bottom = box.maxHeight - mq.padding.bottom;
              Offset inside(Offset o) => Offset(within(o.dx, 0, box.maxWidth - size), within(o.dy, top, bottom - size));
              final p = inside(at ?? Offset(box.maxWidth - size - 16, bottom - size - 110));
              return Stack(children: [
                if (open)
                  Positioned.fill(
                    top: top,
                    bottom: mq.padding.bottom + size + 16,
                    child: Center(child: Transform.translate(offset: panelShift, child: FittedBox(fit: BoxFit.scaleDown, child: panel()))),
                  ),
                Positioned(
                  left: p.dx,
                  top: p.dy,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    // the movement before the drag is recognised counts too, so the button stays under the finger
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (_) => setState(wake),
                    // add to the saved place, not to the one of the last frame: several moves arrive per frame
                    onPanUpdate: (d) => setState(() => at = inside((at ?? p) + d.delta)),
                    onPanEnd: (_) => setState(wake),
                    onTap: () => setState(() {
                      wake();
                      open = !open;
                    }),
                    child: Opacity(
                      opacity: idle && !open ? .55 : 1,
                      child: Container(
                        width: size,
                        height: size,
                        decoration: const BoxDecoration(color: purple, shape: BoxShape.circle),
                        child: Icon(open ? Icons.close : Icons.calculate, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ]);
            }),
          );
        },
      );
}
