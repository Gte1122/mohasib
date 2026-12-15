import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/label_settings.dart';
import 'package:mohasib/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
  });

  test('default sticker is 40 wide by 30 high and the grid splits an A4 page', () async {
    expect(LabelSettings.caption, '(40 × 30 مم)');
    await Prefs.setS('bc_pdfShape', LabelSettings.gridKey);
    expect(LabelSettings.caption, '(70 × 37.125 مم)');
  });

  test('custom size uses the typed width and height, offsets move in half millimetres', () async {
    await Prefs.setS('bc_size', 'custom');
    await Prefs.setI('bc_w', 50);
    await Prefs.setI('bc_h', 30);
    await Prefs.setI('bc_offX2', 3);
    expect(LabelSettings.caption, '(50 × 30 مم)');
    expect(LabelSettings.offsetX, 1.5);
  });
}
