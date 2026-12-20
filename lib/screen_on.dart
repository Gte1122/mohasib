import 'package:flutter/services.dart';
import 'sound_service.dart';

/// "إبقاء الشاشة قيد التشغيل": handled by ci/MainActivity.kt.
Future<void> keepScreenOn(bool on) async {
  try {
    await const MethodChannel('mohasib/screen').invokeMethod('keepOn', on);
  } on MissingPluginException {
    // tests and other platforms
  }
}

/// Short "beep" played whenever an item is added to an invoice.
Future<void> beep() => SoundService.scan();
