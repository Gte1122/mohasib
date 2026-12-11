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

class _ScanPageState extends State<_ScanPage> {
  final ctl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool done = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
        title: 'قراءة الباركود',
        actions: [IconButton(icon: const Icon(Icons.flash_on), onPressed: ctl.toggleTorch), IconButton(icon: const Icon(Icons.cameraswitch), onPressed: ctl.switchCamera)],
        body: Stack(children: [
          MobileScanner(
            controller: ctl,
            onDetect: (cap) {
              if (done) return;
              final v = cap.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
              if (v == null || v.isEmpty) return;
              done = true;
              Navigator.pop(context, v);
            },
            errorBuilder: (c, e, _) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر فتح الكاميرا. تأكد من منح إذن الكاميرا للتطبيق من إعدادات الجهاز.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)))),
          ),
          Center(child: Container(width: 260, height: 160, decoration: BoxDecoration(border: Border.all(color: C.blue2, width: 3), borderRadius: BorderRadius.circular(12)))),
        ]),
      );
}
