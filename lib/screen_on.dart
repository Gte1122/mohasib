import 'package:flutter/services.dart';

/// "إبقاء الشاشة قيد التشغيل": handled by ci/MainActivity.kt.
Future<void> keepScreenOn(bool on) async {
  try {
    await const MethodChannel('mohasib/screen').invokeMethod('keepOn', on);
  } on MissingPluginException {
    // tests and other platforms
  }
}
