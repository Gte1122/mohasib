import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/thermal.dart';

void main() {
  test('dark pixels become set bits, transparent and white stay blank', () {
    // 3×1: black, white, transparent
    final rgba = Uint8List.fromList([0, 0, 0, 255, 255, 255, 255, 255, 0, 0, 0, 0]);
    expect(escPosImage(3, 1, rgba), [0x1D, 0x76, 0x30, 0, 1, 0, 1, 0, 0x80]);
  });

  test('tall images are split into bands', () {
    expect(escPosImage(8, 300, Uint8List(8 * 300 * 4)).length, 8 + 255 + 8 + 45);
  });
}
