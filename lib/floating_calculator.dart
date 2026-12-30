import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'calc.dart';
import 'prefs.dart';

/// Bumped when «زر الحاسبة العائم» changes, so the button appears at once.
final calcSetting = ValueNotifier<int>(0);

/// Where the button rests after it is let go: against the nearest of the four edges of [area],
/// the rectangle its top left corner may move in.
Offset dockOffset(Offset p, Rect area) {
  final gaps = <double, Offset>{
    p.dx - area.left: Offset(area.left, p.dy),
    area.right - p.dx: Offset(area.right, p.dy),
  };
  gaps.putIfAbsent(p.dy - area.top, () => Offset(p.dx, area.top));
  gaps.putIfAbsent(area.bottom - p.dy, () => Offset(p.dx, area.bottom));
  return gaps[gaps.keys.reduce((a, b) => a < b ? a : b)]!;
}

/// The draggable calculator button shown above every screen, moved like a chat bubble.
class FloatingCalculator extends StatefulWidget {
  const FloatingCalculator({super.key});
  @override
  State<FloatingCalculator> createState() => _FloatingCalculatorState();
}

class _FloatingCalculatorState extends State<FloatingCalculator> {
  static const size = 56.0, purple = Color(0xFF6A6CF0), blue = Color(0xFF3B6FEA), keyColor = Color(0xFF2A2A2E);
  Offset? at;
  Offset grabbed = Offset.zero;
  bool dragging = false, closer = false;
  Timer? closerTimer;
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
    closerTimer?.cancel();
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

  /// Hides the button by switching the setting off; «إعدادات النظام» brings it back.
  Future<void> dismiss() async {
    closerTimer?.cancel();
    await Prefs.setB('calcFloat', false);
    if (!mounted) return;
    setState(() {
      open = closer = dragging = false;
      at = null;
    });
    calcSetting.value++;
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
              final area = Rect.fromLTRB(4, top + 4, within(box.maxWidth - size - 4, 4, box.maxWidth), within(bottom - size - 4, top + 4, box.maxHeight));
              Offset inside(Offset o) => Offset(within(o.dx, area.left, area.right), within(o.dy, area.top, area.bottom));
              final p = inside(at ?? Offset(area.right, bottom - size - 110));
              // the «×» at the bottom: dropping the button on it closes the button
              final target = Offset(box.maxWidth / 2, bottom - 56);
              bool onTarget(Offset o) => (o + const Offset(size / 2, size / 2) - target).distance < 56;
              void grab() {
                wake();
                closerTimer?.cancel();
                grabbed = at ?? p;
                dragging = closer = true;
              }

              void drop(Velocity v) {
                wake();
                final here = at ?? p;
                if (onTarget(here)) {
                  dismiss();
                  return;
                }
                setState(() {
                  dragging = closer = false;
                  // a flick carries the button towards where it was thrown
                  at = dockOffset(inside(here + v.pixelsPerSecond * .12), area);
                });
              }

              final over = dragging && onTarget(p);
              return Stack(children: [
                if (open)
                  Positioned.fill(
                    top: top,
                    bottom: mq.padding.bottom + size + 16,
                    child: Center(child: Transform.translate(offset: panelShift, child: FittedBox(fit: BoxFit.scaleDown, child: panel()))),
                  ),
                if (closer)
                  Positioned(
                    left: target.dx - 36,
                    top: target.dy - 36,
                    width: 72,
                    height: 72,
                    child: Center(
                      child: GestureDetector(
                        onTap: dismiss,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: over ? 72 : 56,
                          height: over ? 72 : 56,
                          decoration: BoxDecoration(color: over ? Colors.red : Colors.black87, shape: BoxShape.circle, border: Border.all(color: Colors.white70, width: 2)),
                          child: const Icon(Icons.close, color: Colors.white, size: 30),
                        ),
                      ),
                    ),
                  ),
                AnimatedPositioned(
                  // follows the finger with no delay, then glides to the edge
                  duration: dragging ? Duration.zero : const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  left: p.dx,
                  top: p.dy,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (_) => setState(grab),
                    onPanUpdate: (d) => setState(() => at = inside((at ?? p) + d.delta)),
                    onPanEnd: (d) => drop(d.velocity),
                    onPanCancel: () {
                      if (dragging) drop(Velocity.zero);
                    },
                    // a long press shows the «×», and the button can be carried to it
                    onLongPressStart: (_) {
                      HapticFeedback.mediumImpact();
                      setState(grab);
                    },
                    onLongPressMoveUpdate: (d) => setState(() => at = inside(grabbed + d.offsetFromOrigin)),
                    onLongPressEnd: (d) {
                      // held without moving: the «×» stays for a moment so it can be tapped
                      if (((at ?? p) - grabbed).distance < 8) {
                        setState(() => dragging = false);
                        closerTimer = Timer(const Duration(seconds: 3), () {
                          if (mounted) setState(() => closer = false);
                        });
                      } else {
                        drop(d.velocity);
                      }
                    },
                    onTap: () => setState(() {
                      wake();
                      closerTimer?.cancel();
                      closer = false;
                      open = !open;
                    }),
                    child: Opacity(
                      opacity: idle && !open && !closer ? .55 : 1,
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
