import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/api_client.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';

/// أقصى عدد مرفقات لكل فاتورة شراء (مثل الخادم)
const maxPurchaseFiles = 10;

/// شكل القائمة المرسلة إلى purchases/{id}/files
List<Map<String, dynamic>> attachmentsBody(List<Map<String, dynamic>> l) => [
  for (final a in l) {'file': a['file'], 'name': a['name']},
];

/// 📎 مرفقات فاتورة الشراء (صورة أو PDF فاتورة المورد):
/// الرفع `POST purchases/files` ثم حفظ القائمة كاملة `POST purchases/{id}/files` (يتولاه [onChanged]).
class PurchaseAttachments extends StatefulWidget {
  const PurchaseAttachments({super.key, required this.files, required this.onChanged, this.picker});

  final List<Map<String, dynamic>> files;

  /// القائمة الجديدة بعد الإضافة أو الحذف — يرجع false إذا فشل الحفظ (فتبقى القائمة كما كانت)
  final Future<bool> Function(List<Map<String, dynamic>> files) onChanged;

  /// للاختبارات: بديل اختيار الملف (مصدر ← بايتات واسم)
  final Future<(Uint8List, String)?> Function(String source)? picker;

  /// للاختبارات: بديل عام عندما يُبنى المكوّن داخل شاشة
  static Future<(Uint8List, String)?> Function(String source)? debugPicker;

  @override
  State<PurchaseAttachments> createState() => _PurchaseAttachmentsState();
}

class _PurchaseAttachmentsState extends State<PurchaseAttachments> {
  bool busy = false;

  Future<(Uint8List, String)?> _pick(String source) async {
    final test = widget.picker ?? PurchaseAttachments.debugPicker;
    if (test != null) return test(source);
    if (source == 'pdf') {
      final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'heic', 'webp']);
      final f = r.firstOrNull;
      if (f == null) return null;
      return (await f.readAsBytes(), f.name);
    }
    final x = await ImagePicker().pickImage(source: source == 'camera' ? ImageSource.camera : ImageSource.gallery, imageQuality: 85, maxWidth: 2400);
    if (x == null) return null;
    final name = x.name.toLowerCase().endsWith('.heic') ? x.name : (x.name.contains('.') ? x.name : '${x.name}.jpg');
    return (await x.readAsBytes(), name);
  }

  Future<void> _add() async {
    if (widget.files.length >= maxPurchaseFiles) {
      toast('الحد $maxPurchaseFiles ملفات لكل فاتورة.', error: true);
      return;
    }
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(key: const Key('att_camera'), leading: const Icon(Icons.photo_camera_rounded), title: const Text('تصوير الفاتورة'), onTap: () => Navigator.pop(c, 'camera')),
            ListTile(key: const Key('att_gallery'), leading: const Icon(Icons.photo_library_rounded), title: const Text('من الصور'), onTap: () => Navigator.pop(c, 'gallery')),
            ListTile(key: const Key('att_file'), leading: const Icon(Icons.picture_as_pdf_rounded), title: const Text('ملف PDF'), onTap: () => Navigator.pop(c, 'pdf')),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final (Uint8List, String)? f;
    try {
      f = await _pick(source);
    } catch (e) {
      toast('تعذّر فتح ${source == 'camera' ? 'الكاميرا' : 'الملفات'}. اسمح للتطبيق من الإعدادات.', error: true);
      return;
    }
    if (f == null || !mounted) return;
    if (f.$1.length > 10 * 1024 * 1024) {
      toast('حجم الملف أكبر من 10 ميغا.', error: true);
      return;
    }
    setState(() => busy = true);
    try {
      final r = await Pos.upload(context, 'purchases/files', f.$1, f.$2);
      final file = mapOf(r['file']);
      if (file['file'] != null) await widget.onChanged([...widget.files, file]);
    } on ApiException catch (e) {
      toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> a) async {
    if (!await confirm(context, 'حذف المرفق «${a['name']}»؟', ok: 'حذف', danger: true) || !mounted) return;
    setState(() => busy = true);
    await widget.onChanged([...widget.files.where((x) => x['file'] != a['file'])]);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    key: const Key('purchase_files'),
    title: '📎 فاتورة المورد (${widget.files.length})',
    icon: Icons.attach_file_rounded,
    trailing: busy
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : TextButton.icon(key: const Key('att_add'), onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('إرفاق')),
    child: widget.files.isEmpty
        ? const Text('أرفق صورة أو PDF فاتورة المورد للرجوع لها لاحقاً.', style: TextStyle(fontSize: 13))
        : Column(
            children: [
              for (final a in widget.files)
                ListTile(
                  key: Key('att_${a['file']}'),
                  contentPadding: EdgeInsets.zero,
                  leading: IconBox(a['type'] == 'pdf' ? Icons.picture_as_pdf_rounded : Icons.image_rounded, color: a['type'] == 'pdf' ? Brand.red : Brand.teal),
                  title: Text(a['name']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(a['type'] == 'pdf' ? 'PDF' : 'صورة', style: const TextStyle(fontSize: 12)),
                  onTap: () => push(context, PurchaseFileView(file: a)),
                  trailing: IconButton(
                    key: Key('att_del_${a['file']}'),
                    tooltip: 'حذف',
                    onPressed: busy ? null : () => _remove(a),
                    icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
                  ),
                ),
            ],
          ),
  );
}

/// عرض مرفق (الملف خاص: يُحمَّل بتوكن المدير من GET purchases/files/{file})
class PurchaseFileView extends StatefulWidget {
  const PurchaseFileView({super.key, required this.file});

  final Map<String, dynamic> file;

  @override
  State<PurchaseFileView> createState() => _PurchaseFileViewState();
}

class _PurchaseFileViewState extends State<PurchaseFileView> {
  Uint8List? bytes;
  String? error;

  bool get pdf => widget.file['type'] == 'pdf';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await apiOf(context).getBytes(Pos.path('purchases/files/${widget.file['file']}'));
      if (mounted) setState(() => bytes = b);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.file['name']?.toString() ?? 'المرفق'),
      actions: [
        if (bytes != null)
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => Printing.sharePdf(bytes: bytes!, filename: widget.file['name']?.toString() ?? widget.file['file'].toString()),
          ),
      ],
    ),
    body: error != null
        ? ErrorView(message: error!, onRetry: _load)
        : bytes == null
        ? const Center(child: CircularProgressIndicator.adaptive())
        : pdf
        ? PdfPreview(build: (_) async => bytes!, canChangeOrientation: false, canChangePageFormat: false, canDebug: false)
        : InteractiveViewer(
            maxScale: 6,
            child: Center(
              child: Image.memory(
                bytes!,
                errorBuilder: (_, _, _) => const EmptyView(icon: Icons.broken_image_rounded, text: 'تعذّر عرض الصورة'),
              ),
            ),
          ),
  );
}
