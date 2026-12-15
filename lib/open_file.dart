import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

const _channel = MethodChannel('mohasib/open');

/// "فتح": lists the apps that can open the file (PDF readers, Excel…), not the print screen.
/// Without such an app, or off Android, the system share sheet is used.
Future<void> openWithApp(Uint8List bytes, String name, String mime) async {
  try {
    if (await _channel.invokeMethod<bool>('view', {'name': name, 'mime': mime, 'bytes': bytes}) == true) return;
  } on MissingPluginException {
    // tests and other platforms
  }
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime)], fileNameOverrides: [name]));
}

const pdfMime = 'application/pdf';
const xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
