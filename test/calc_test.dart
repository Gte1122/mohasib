import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/calc.dart';

String type(String keys) => keys.split(' ').fold('0', calcPress);

void main() {
  test('precedence, brackets and percent', () {
    expect(type('2 + 3 × 4 ='), '14');
    expect(type('() 2 + 3 () × 4 ='), '20');
    expect(type('2 0 0 × 1 5 % ='), '30');
    expect(type('0 . 1 + 0 . 2 ='), '0.3');
    expect(type('- 5 + 2 ='), '-3');
  });

  test('keeps the expression when it cannot be computed', () {
    expect(type('5 ÷ 0 ='), '5÷0');
    expect(type('5 + ='), '5+');
    expect(type('5 + × 2 ='), '10');
    expect(type('7 ⌫'), '0');
  });
}
