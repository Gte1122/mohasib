import 'dart:math';
import 'package:flutter/material.dart';
import '../app_assets.dart';

/// The illustrated icons of the home tiles, drawn on a 48×48 grid.
class TileIcon extends StatelessWidget {
  final String name;
  final double size;
  const TileIcon(this.name, {super.key, this.size = 48});
  @override
  Widget build(BuildContext context) {
    final image = AppAssets.tileImages[name];
    final drawn = CustomPaint(size: Size(size, size), painter: _TilePainter(name));
    // the pack's image when there is one; the drawn icon if the file cannot be read
    return image == null ? drawn : Image.asset(image, width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => drawn);
  }
}

class _TilePainter extends CustomPainter {
  final String name;
  const _TilePainter(this.name);

  static const white = 0xFFF2F5F8, blue = 0xFF3FA0E8, navy = 0xFF2F5D8C, orange = 0xFFF0A030, red = 0xFFD9534F, green = 0xFF5BA55B, grey = 0xFF8A96A3, dark = 0xFF46525E, skin = 0xFFF2C29B, gold = 0xFFF5C542, brown = 0xFFB9824A;

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 48);
    Paint p(int color) => Paint()..color = Color(color);
    void box(double l, double t, double w, double h, int color, [double r = 2]) => c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)), p(color));
    void dot(double x, double y, double r, int color) => c.drawCircle(Offset(x, y), r, p(color));
    void line(double x1, double y1, double x2, double y2, int color, [double w = 2]) => c.drawLine(Offset(x1, y1), Offset(x2, y2), p(color)..strokeWidth = w..strokeCap = StrokeCap.round);
    void shoulders(double x, double y, double w, int color) => c.drawArc(Rect.fromLTWH(x - w / 2, y, w, w), pi, pi, true, p(color));
    void person(double x, double y, int shirt) {
      shoulders(x, y + 8, 20, shirt);
      dot(x, y, 7, skin);
    }

    void page(int accent) {
      box(8, 3, 28, 40, white, 3);
      box(12, 8, 20, 5, accent);
      for (var y = 18.0; y <= 34; y += 6) {
        line(13, y, 31, y, grey);
      }
    }

    void coin(double x, double y) {
      dot(x, y, 9, gold);
      line(x, y - 4, x, y + 4, brown, 2.5);
    }

    switch (name) {
      case 'رأس المال':
        box(32, 6, 5, 12, red);
        box(9, 20, 30, 24, 0xFFF6E7C1);
        c.drawPath(Path()..moveTo(3, 24)..lineTo(24, 5)..lineTo(45, 24)..lineTo(40, 25)..lineTo(24, 11)..lineTo(8, 25)..close(), p(orange));
        dot(24, 33, 8, green);
        box(20, 22, 8, 5, green);
        line(24, 29, 24, 37, white, 2.5);
      case 'مصروف':
        box(12, 4, 18, 30, red, 4);
        dot(21, 19, 7, gold);
        line(38, 4, 38, 18, gold, 5);
        c.drawPath(Path()..moveTo(31, 17)..lineTo(45, 17)..lineTo(38, 26)..close(), p(gold));
        box(10, 32, 30, 8, skin, 4);
        box(14, 40, 14, 7, blue);
      case 'فاتورة مبيعات':
        page(blue);
        coin(35, 35);
      case 'فاتورة مشتريات':
        page(navy);
        for (var y = 18.0; y <= 30; y += 6) {
          dot(14, y, 2.5, green);
        }
        box(27, 29, 17, 15, brown);
        line(35.5, 29, 35.5, 36, gold, 3);
      case 'المخزن':
        box(7, 19, 34, 25, white);
        box(19, 29, 10, 15, navy);
        box(5, 7, 38, 12, orange);
        for (var x = 9.0; x < 42; x += 10) {
          box(x, 7, 5, 12, red, 0);
          dot(x + 2.5, 19, 3, red);
        }
      case 'العملاء':
        person(12, 17, grey);
        person(36, 17, grey);
        person(24, 21, navy);
      case 'الموردين':
        person(17, 14, blue);
        box(10, 4, 14, 7, red, 4);
        box(26, 28, 18, 16, brown);
        line(35, 28, 35, 35, gold, 3);
      case 'حركة الشركة':
        for (var i = 0; i < 3; i++) {
          box(8 + i * 12, 32 - i * 7.0, 8, 12 + i * 7.0, orange);
        }
        line(8, 24, 38, 7, white, 3);
        coin(13, 11);
      case 'الصندوق':
        box(9, 40, 6, 5, dark);
        box(33, 40, 6, 5, dark);
        box(4, 5, 40, 36, grey, 4);
        box(9, 10, 30, 26, 0xFFAEB8C2);
        dot(22, 23, 7, dark);
        dot(22, 23, 3, white);
        box(32, 18, 3, 10, dark);
      case 'المصروفات':
        page(green);
        box(24, 22, 20, 22, dark, 3);
        box(27, 25, 14, 5, 0xFFBFE3C0);
        for (var x = 29.0; x <= 39; x += 5) {
          dot(x, 35, 1.8, white);
          dot(x, 40, 1.8, orange);
        }
      case 'الموظفين':
        person(24, 16, white);
        box(22, 27, 4, 14, red);
        shoulders(24, 4, 16, navy);
      case 'التقارير':
        for (var i = 0; i < 4; i++) {
          box(6 + i * 10, 34 - i * 6.0, 7, 10 + i * 6.0, blue);
        }
        line(6, 27, 40, 6, green, 3);
        line(40, 6, 32, 7, green, 3);
        line(40, 6, 38, 14, green, 3);
      case 'الإعدادات':
        for (var i = 0; i < 3; i++) {
          final y = 12 + i * 12.0;
          line(6, y, 42, y, white, 3);
          dot(i == 1 ? 32 : 16, y, 5, dark);
          dot(i == 1 ? 32 : 16, y, 2.5, white);
        }
      case 'تخزين البيانات':
        dot(15, 25, 9, blue);
        dot(26, 19, 13, blue);
        dot(36, 26, 8, blue);
        box(14, 24, 23, 10, blue);
        line(17, 38, 31, 38, white, 3);
        line(31, 38, 27, 34, white, 3);
        line(31, 44, 17, 44, white, 3);
        line(17, 44, 21, 48, white, 3);
    }
  }

  @override
  bool shouldRepaint(_TilePainter old) => old.name != name;
}
