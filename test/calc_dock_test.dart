import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/floating_calculator.dart';

void main() {
  const area = Rect.fromLTRB(4, 40, 300, 700);

  test('rests on the nearest edge', () {
    expect(dockOffset(const Offset(100, 350), area), const Offset(4, 350));
    expect(dockOffset(const Offset(220, 350), area), const Offset(300, 350));
    expect(dockOffset(const Offset(150, 80), area), const Offset(150, 40));
    expect(dockOffset(const Offset(150, 660), area), const Offset(150, 700));
  });

  test('the middle still goes to an edge', () {
    expect(dockOffset(const Offset(152, 370), area).dx, anyOf(4.0, 300.0));
  });
}
