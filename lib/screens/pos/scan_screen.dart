import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/nav.dart';
import '../../widgets/common.dart';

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

/// بديل الكاميرا في حوار IMEI (للاختبارات)
@visibleForTesting
Future<String?> Function(BuildContext context)? imeiScanner;

/// حوار IMEI / السيريال: سطر لكل رقم + مسح بالكاميرا (يُضاف سطر، بدون تكرار). العدد لا يزيد عن الكمية [qty].
/// يرجع القائمة الجديدة، أو null عند الإلغاء. مستخدم في فاتورة الشراء وطلب المتجر.
Future<List<String>?> editImeiList(BuildContext context, {required String title, required int qty, List<String> initial = const [], Future<String?> Function(BuildContext)? scanner}) async {
  final c = TextEditingController(text: initial.join('\n'));
  List<String> parse() => c.text.split(RegExp(r'[\n,،]+')).map((e) => NumInput.norm(e.trim())).where((e) => e.isNotEmpty).toSet().toList();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final list = parse();
        final over = list.length > qty;
        return AlertDialog(
          title: Text('IMEI / السيريال — $title', style: const TextStyle(fontSize: 16)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('imei_field'),
                controller: c,
                minLines: 3,
                maxLines: 8,
                autofocus: true,
                textDirection: TextDirection.ltr,
                onChanged: (_) => set(() {}),
                decoration: InputDecoration(hintText: 'رقم في كل سطر', helperText: '${list.length} من $qty قطعة', errorText: over ? 'عدد الأرقام أكبر من الكمية ($qty)' : null),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('imei_scan'),
                onPressed: () async {
                  final code = (await (scanner ?? imeiScanner ?? (cx) => scanCode(cx, title: 'امسح IMEI / السيريال'))(ctx))?.trim();
                  if (code == null || code.isEmpty) return;
                  final cur = parse();
                  if (cur.contains(code)) {
                    toast('الرقم موجود مسبقاً.', error: true);
                    return;
                  }
                  set(() => c.text = [...cur, code].join('\n'));
                },
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('مسح بالكاميرا'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(key: const Key('imei_save'), onPressed: over ? null : () => Navigator.pop(ctx, true), child: const Text('حفظ')),
          ],
        );
      },
    ),
  );
  return ok == true ? parse() : null;
}
