import 'report_style.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'app_assets.dart';

/// Fonts for the generated PDF files, kept apart from the UI fonts: Cairo for the text and
/// Expo as the fallback for glyphs Cairo lacks. They are read from the bundle, so reports
/// no longer need an internet connection the first time.
class PdfFontService {
  PdfFontService._();

  static pw.Font? _regular, _bold, _expo;

  static Future<pw.Font> _load(String path) async => pw.Font.ttf(await rootBundle.load(path));

  /// (regular, bold). Falls back to the bundled Expo, never to a download.
  /// The font picked in «تنسيق التقارير», for A4 or for the roll.
  static Future<(pw.Font, pw.Font)> chosen({bool roll = false}) async {
    await cairo(); // loaded as the fallback of every font
    final files = ReportStyle.fonts[roll ? ReportStyle.fontRoll : ReportStyle.fontA4];
    if (files == null) return cairo();
    _expo ??= await _load(AppAssets.pdfExpo);
    try {
      return (await _load('assets/fonts/${files.$1}.ttf'), await _load('assets/fonts/${files.$2}.ttf'));
    } catch (_) {
      return cairo();
    }
  }

  static Future<(pw.Font, pw.Font)> cairo() async {
    _expo ??= await _load(AppAssets.pdfExpo);
    try {
      _regular ??= await _load(AppAssets.pdfCairoRegular);
      _bold ??= await _load(AppAssets.pdfCairoBold);
    } catch (_) {
      _regular = _bold = _expo;
    }
    return (_regular!, _bold!);
  }

  /// The theme of every PDF document of the app.
  static pw.ThemeData theme(pw.Font base, pw.Font? bold) => pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [if (_expo != null) _expo!, if (_regular != null) _regular!]);
}
