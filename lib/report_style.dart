import 'package:pdf/pdf.dart';
import 'prefs.dart';

/// The look chosen in «تنسيق التقارير», read by every PDF and by the preview.
class ReportStyle {
  static const defaults = {
    'h1': 0xFF1F5A75, 'h2': 0xFF53B7CF, 'hText': 0xFFFFFFFF, 'docTitle': 0xFF000000, 'nameAr': 0xFF1F5A75, 'nameEn': 0xFF53B7CF,
    'titleText': 0xFFFFFFFF, 'titleFill': 0xFF53B7CF, 'thText': 0xFFFFFFFF, 'thFill': 0xFF53B7CF,
    'cellText': 0xFF000000, 'row1': 0xFFE6F6FA, 'row2': 0xFFFFFFFF, 'text': 0xFF000000,
  };
  static const fonts = {
    'Expo': ('Expo-Regular-Pdf', 'Expo-Regular-Pdf'),
    'Tajawal': ('Tajawal-Regular-Fixed', 'Tajawal-Bold-Fixed'),
    'NotoSansArabic': ('NotoSansArabic', 'NotoSansArabic-Bold'),
    'Cairo': ('Cairo-Regular', 'Cairo-Bold'),
    'IBMPlexSansArabic': ('IBMPlexSansArabic', 'IBMPlexSansArabic-Bold'),
    'Hacen-Tunisia': ('Hacen-Tunisia', 'Hacen-Tunisia-Bold'),
  };
  static int value(String k) => Prefs.i('rs_$k', defaults[k]!);
  static PdfColor color(String k) => PdfColor.fromInt(value(k));
  static String get fontA4 => Prefs.s('rs_fontA4', 'Expo');
  static String get fontRoll => Prefs.s('rs_fontRoll', 'Expo');
  static double get rollScale => Prefs.i('rs_scale', 100) / 100;
  static double get rollTop => Prefs.i('rs_top', 1) * PdfPageFormat.mm;
  static double get rollBottom => Prefs.i('rs_bottom', 1) * PdfPageFormat.mm;

  /// A narrower page that the printer stretches back, which enlarges everything on it.
  static PdfPageFormat roll(double widthMm, {double side = 2}) =>
      PdfPageFormat(widthMm / rollScale * PdfPageFormat.mm, double.infinity, marginLeft: side * PdfPageFormat.mm, marginRight: side * PdfPageFormat.mm, marginTop: rollTop, marginBottom: rollBottom);
}
