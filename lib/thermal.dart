import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'prefs.dart';

/// Bluetooth receipt printer (ESC/POS), handled by ci/MainActivity.kt.
class Thermal {
  static const _channel = MethodChannel('mohasib/printer');

  static String get address => Prefs.s('btAddress');

  static bool get usb => Prefs.s('printerType', 'bt') == 'usb';
  static bool get sunmi => Prefs.b('thermalSunmi');

  /// True when receipts should go straight to the printer.
  static String get type => sunmi ? 'sunmi' : Prefs.s('printerType', 'bt');
  static String get ip => Prefs.s('printerIp');
  static bool get a4 => Prefs.i('paper', 58) == 210;

  static bool get ready => !a4 && type != 'ext' && (sunmi || (type == 'wifi' && ip.isNotEmpty) || ((usb || address.isNotEmpty) && Prefs.b('thermalInApp', true) && !Prefs.b('thermalExternal')));

  static bool get wide => Prefs.i('paper', 58) == 80;

  /// Printable width of the paper in millimetres.
  static double get widthMm => wide ? 72 : 48;

  static Future<List<(String, String)>> devices() async {
    final r = await _channel.invokeListMethod<Map>('devices') ?? const [];
    return [for (final d in r) ('${d['name']}', '${d['address']}')];
  }

  static Future<void> _net(List<int> bytes) async {
    try {
      final s = await Socket.connect(ip, 9100, timeout: const Duration(seconds: 5));
      s.add(bytes);
      await s.flush();
      await s.close();
    } on SocketException {
      throw PlatformException(code: 'wifi', message: 'طابعة الشبكة غير متصلة، تحقق من عنوان IP');
    }
  }

  static Future<void> connect() => type == 'wifi' ? _net(const []) : usb ? _channel.invokeMethod('usbPrint', {'bytes': Uint8List(0)}) : _channel.invokeMethod('connect', {'address': address});

  /// Sunmi devices expose their built-in printer as a paired Bluetooth device.
  static Future<String> _sunmiAddress() async {
    for (final d in await devices()) {
      if (d.$1 == 'InnerPrinter') return d.$2;
    }
    throw PlatformException(code: 'sunmi', message: 'لم يتم العثور على طابعة Sunmi المدمجة');
  }
  /// A short ASCII slip, enough to prove the link works.
  static Future<void> test() async {
    final b = Uint8List.fromList([0x1B, 0x40, ...'MOHASIB TEST\n\n\n\n'.codeUnits]);
    if (type == 'wifi') return _net(b);
    await _channel.invokeMethod(usb ? 'usbPrint' : 'print', {'address': address, 'bytes': b});
  }

  static Future<void> disconnect() => _channel.invokeMethod('disconnect');

  /// Prints a receipt PDF as a picture, so Arabic comes out as designed.
  static Future<void> printPdf(Uint8List pdf) async {
    final out = <int>[0x1B, 0x40];
    await for (final page in Printing.raster(pdf, dpi: 203)) {
      out.addAll(escPosImage(page.width, page.height, page.pixels));
    }
    out.addAll([0x1B, 0x64, 4]); // feed past the cutter
    final bytes = Uint8List.fromList(out);
    if (type == 'wifi') {
      await _net(bytes);
    } else if (!sunmi && usb) {
      await _channel.invokeMethod('usbPrint', {'bytes': bytes});
    } else {
      await _channel.invokeMethod('print', {'address': sunmi ? await _sunmiAddress() : address, 'bytes': bytes});
    }
  }
}

/// RGBA pixels as "GS v 0" raster commands: one bit per dot, in bands of 255 rows.
Uint8List escPosImage(int width, int height, Uint8List rgba) {
  final rowBytes = (width + 7) ~/ 8;
  final out = BytesBuilder();
  for (var top = 0; top < height; top += 255) {
    final rows = height - top < 255 ? height - top : 255;
    out.add([0x1D, 0x76, 0x30, 0, rowBytes & 0xFF, rowBytes >> 8, rows, 0]);
    final band = Uint8List(rowBytes * rows);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < width; x++) {
        final i = ((top + y) * width + x) * 4;
        // transparent is paper
        final dark = rgba[i + 3] > 127 && rgba[i] * 3 + rgba[i + 1] * 6 + rgba[i + 2] < 1600;
        if (dark) band[y * rowBytes + x ~/ 8] |= 0x80 >> (x % 8);
      }
    }
    out.add(band);
  }
  return out.toBytes();
}
