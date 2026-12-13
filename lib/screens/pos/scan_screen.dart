import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// مسح باركود/SKU بالكاميرا (Apple Vision على الآيفون، بدون خدمات خارجية). يرجع النص الممسوح.
Future<String?> scanCode(BuildContext context, {String title = 'امسح الباركود'}) =>
    Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ScanScreen(title: title)));

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, this.title = 'امسح الباركود'});

  final String title;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ctl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool done = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture c) {
    if (done) return;
    final v = c.barcodes.map((b) => b.rawValue ?? b.displayValue ?? '').firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
    if (v.isEmpty) return;
    done = true;
    Navigator.pop(context, v.trim());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(widget.title),
      actions: [IconButton(tooltip: 'الفلاش', onPressed: ctl.toggleTorch, icon: const Icon(Icons.flashlight_on_rounded))],
    ),
    body: Stack(
      alignment: Alignment.center,
      children: [
        MobileScanner(
          controller: ctl,
          onDetect: _detect,
          errorBuilder: (_, e) => const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'تعذّر فتح الكاميرا. اسمح للتطبيق باستخدام الكاميرا من إعدادات الآيفون.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white),
            ),
          ),
        ),
        IgnorePointer(
          child: Container(
            width: 280,
            height: 160,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const Positioned(
          bottom: 48,
          child: Text('وجّه الكاميرا على الباركود', style: TextStyle(color: Colors.white, fontSize: 15)),
        ),
      ],
    ),
  );
}
