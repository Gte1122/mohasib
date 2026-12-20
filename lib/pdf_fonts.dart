import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'app_assets.dart';

/// Fonts for the generated PDF files, kept apart from the UI fonts: Cairo for the text and
/// Expo as the fallback for glyphs Cairo lacks. They are read from the bundle, so reports
/// no longer need an internet connection the first time.
class PdfFontService {
  PdfFontService._();

  static pw.Font? _regular, _bold, _expo;

  static Future<pw.Font> _load(String path) async => pw.Font.ttf(await rootBundle.load(path));

  /// (regular, bold). Falls back to the Google download only when the bundled files are missing.
  static Future<(pw.Font, pw.Font)> cairo() async {
    try {
      _regular ??= await _load(AppAssets.pdfCairoRegular);
      _bold ??= await _load(AppAssets.pdfCairoBold);
      _expo ??= await _load(AppAssets.pdfExpo);
    } catch (_) {
      _regular = await PdfGoogleFonts.cairoRegular();
      _bold = await PdfGoogleFonts.cairoBold();
    }
    return (_regular!, _bold!);
  }

  /// The theme of every PDF document of the app.
  static pw.ThemeData theme(pw.Font base, pw.Font? bold) => pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [if (_expo != null) _expo!]);
}
