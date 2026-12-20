import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mohasib/app_assets.dart';

void main() {
  test('every asset listed in AppAssets exists in the project folders', () {
    final missing = [for (final p in [...AppAssets.expected, ...AppAssets.expectedFonts]) if (!File(p).existsSync()) p];
    expect(missing, isEmpty, reason: 'unzip the asset pack at the project root first');
  });

  test('pubspec declares the asset folders and every font file that is bundled', () {
    final yaml = File('pubspec.yaml').readAsStringSync();
    expect(yaml, contains('- assets/'));
    expect(yaml, contains('- assets/images/'));
    for (final f in AppAssets.expectedFonts) {
      // MaterialIcons comes with `uses-material-design`, so it is not declared again
      if (f.endsWith('MaterialIcons-Regular.otf')) continue;
      expect(yaml, contains(f), reason: f);
    }
  });

  test('image constants point into images/ and sounds into assets/', () {
    expect(AppAssets.tileImages.values.every((p) => p.startsWith('assets/images/')), isTrue);
    expect([AppAssets.beep, AppAssets.uploaded, AppAssets.errorSoftBlock].every((p) => p.startsWith('assets/')), isTrue);
  });
}
