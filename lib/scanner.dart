import 'dart:math';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'ui.dart';

/// Opens the camera and returns the first barcode read (null if cancelled).
Future<String?> scanBarcode(BuildContext context) =>
    Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const _ScanPage()));

/// Barcode icon button that opens the camera scanner and hands the code back.
class ScanButton extends StatelessWidget {
  final void Function(String code) onCode;
  final Color color;
  final double size;
  const ScanButton({super.key, required this.onCode, this.color = Colors.white, this.size = 26});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'قراءة الباركود بالكاميرا',
        icon: Icon(Icons.qr_code_scanner, color: color, size: size),
        onPressed: () async {
          final code = await scanBarcode(context);
          if (code != null && code.isNotEmpty) onCode(code);
        },
      );
}

/// A short 1.8 kHz beep built in memory, so no sound file is needed.
final Uint8List _beep = () {
  const rate = 22050, n = rate * 12 ~/ 100;
  final d = ByteData(44 + n * 2);
  void tag(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      d.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  d.setUint32(4, 36 + n * 2, Endian.little);
  tag(8, 'WAVEfmt ');
  d.setUint32(16, 16, Endian.little);
  d.setUint16(20, 1, Endian.little); // PCM
  d.setUint16(22, 1, Endian.little); // mono
  d.setUint32(24, rate, Endian.little);
  d.setUint32(28, rate * 2, Endian.little);
  d.setUint16(32, 2, Endian.little);
  d.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  d.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    d.setInt16(44 + i * 2, (sin(2 * pi * 1800 * i / rate) * 28000).round(), Endian.little);
  }
  return d.buffer.asUint8List();
}();

final _player = AudioPlayer();

class _ScanPage extends StatefulWidget {
  const _ScanPage();
  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> with SingleTickerProviderStateMixin {
  final ctl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool done = false;
  late final line = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    line.dispose();
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'قراءة الباركود',
        actions: [ValueListenableBuilder(
            valueListenable: ctl,
            builder: (_, s, __) => IconButton(
              icon: Icon(s.torchState == TorchState.on ? Icons.flash_off : Icons.flash_on),
              onPressed: s.torchState == TorchState.unavailable ? null : ctl.toggleTorch,
            ),
          ), IconButton(icon: const Icon(Icons.cameraswitch), onPressed: ctl.switchCamera)],
        body: Stack(children: [
          MobileScanner(
            controller: ctl,
            onDetect: (cap) {
              if (done) return;
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (v == null || v.isEmpty) return;
              done = true;
              _player.play(BytesSource(_beep, mimeType: 'audio/wav'));
              Navigator.pop(context, v);
            },
            errorBuilder: (c, e) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر فتح الكاميرا. تأكد من منح إذن الكاميرا للتطبيق من إعدادات الجهاز.\n\n${e.errorCode.name}: ${e.errorDetails?.message ?? ''}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)))),
          ),
          Center(
            child: Container(
              width: 260,
              height: 160,
              decoration: BoxDecoration(border: Border.all(color: C.blue2, width: 3), borderRadius: BorderRadius.circular(12)),
              child: AnimatedBuilder(
                animation: line,
                builder: (_, __) => Align(alignment: Alignment(0, line.value * 1.8 - 0.9), child: Container(height: 2, color: Colors.red)),
              ),
            ),
          ),
        ]),
      );
}
