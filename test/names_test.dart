import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/names.dart';

void main() {
  test('every field has its own key', () {
    final keys = [for (final g in nameGroups) for (final f in g.$2) f.$1];
    expect(keys.toSet().length, keys.length);
  });
}
