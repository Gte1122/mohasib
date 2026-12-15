import 'prefs.dart';

/// Sticker settings chosen in «إعدادات توليد الباركود»; read by the preview and the printing.
class LabelSettings {
  static const presets = [(20, 30), (30, 40), (25, 50), (30, 50), (40, 58)];
  static const dpis = [203, 300];
  static const gridKey = 'grid';
  static const pageKey = 'page';

  static bool get pdf => Prefs.b('bc_pdf', true);
  static bool get showName => Prefs.b('bc_name', true);
  static bool get showPrice => Prefs.b('bc_price', true);
  static bool get showCurrency => Prefs.b('bc_cur');
  static bool get showNumber => Prefs.b('bc_num', true);
  static bool get qr => Prefs.b('bc_qr');
  static bool get grid => Prefs.s('bc_pdfShape', pageKey) == gridKey;
  static int get dpi => Prefs.i('bc_dpi', 203);
  static int get columns => Prefs.i('bc_cols', 3).clamp(1, 6);
  static int get rows => Prefs.i('bc_rows', 8).clamp(1, 20);

  /// «مخصص» when the size is typed by hand, otherwise one of [presets].
  static bool get custom => Prefs.s('bc_size', '30x40') == 'custom';
  static (int, int) get preset {
    final p = Prefs.s('bc_size', '30x40').split('x');
    return (int.tryParse(p.first) ?? 30, int.tryParse(p.last) ?? 40);
  }

  /// Sticker height and width in millimetres, as (h, w).
  static (double, double) get size {
    if (grid) return (297.0 / rows, 210.0 / columns);
    if (custom) return (Prefs.i('bc_h', 30).toDouble(), Prefs.i('bc_w', 50).toDouble());
    final p = preset;
    return (p.$1.toDouble(), p.$2.toDouble());
  }

  /// Nudge of the printed content, in millimetres (positive: right / down).
  static double get offsetX => Prefs.i('bc_offX2', 0) / 2;
  static double get offsetY => Prefs.i('bc_offY2', 0) / 2;

  static String mm(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  static String get caption => '(${mm(size.$2)} × ${mm(size.$1)} مم)';
  static String get sizeLabel => custom ? 'مخصص' : '${preset.$1}×${preset.$2} مم';
}
