import 'package:flutter/services.dart';

/// "إبقاء الشاشة قيد التشغيل": handled by ci/MainActivity.kt.
Future<void> keepScreenOn(bool on) async {
  try {
    await const MethodChannel('mohasib/screen').invokeMethod('keepOn', on);
  } on MissingPluginException {
    // tests and other platforms
  }
}

/// Short "beep" played whenever an item is added to an invoice.
Future<void> beep() async {
  try {
    await const MethodChannel('mohasib/screen').invokeMethod('beep');
  } on MissingPluginException {
    await SystemSound.play(SystemSoundType.click);
  }
}
