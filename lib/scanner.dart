import 'sound_service.dart';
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
              SoundService.scan();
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

/// The camera as a strip inside the screen; keeps scanning until it is removed.
class InlineScanner extends StatefulWidget {
  final void Function(String code) onCode;
  const InlineScanner({super.key, required this.onCode});
  @override
  State<InlineScanner> createState() => _InlineScannerState();
}

class _InlineScannerState extends State<InlineScanner> {
  final ctl = MobileScannerController();
  String last = '';
  DateTime at = DateTime(0);
  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 150,
        width: double.infinity,
        child: Stack(children: [
          MobileScanner(
            controller: ctl,
            onDetect: (cap) {
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              final now = DateTime.now();
              if (v == null || v.isEmpty || (v == last && now.difference(at).inSeconds < 2)) return;
              last = v;
              at = now;
              SoundService.scan();
              widget.onCode(v);
            },
          ),
          IconButton(icon: const Icon(Icons.bolt, color: Colors.white), onPressed: ctl.toggleTorch),
        ]),
      );
}
