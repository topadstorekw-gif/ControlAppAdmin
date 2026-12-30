import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

// ===================== اختيار الصور المشترك (صور المنتج، الجهاز المستعمل، شعار العلامة، صورة القسم) =====================
// المصادر: تصوير / من الصور ← اختيار مجلد (شبكة مجلدات مثل ويندوز، أو مجلد جديد) ← رفع POST admin/media
// أو: من مكتبة الوسائط ← تصفّح المجلدات واختيار صور مرفوعة سابقاً (ومنها «رفع هنا» داخل المجلد المفتوح).
// النتيجة: [{id, url, thumb, alt}] كما يرجعها الخادم.

/// آخر مجلد رُفعت إليه/اختيرت منه الصور (يبقى مختاراً للمرة القادمة)
class MediaPrefs {
  static int? lastFolder;
  static String? lastFolderName;
}

/// للاختبارات: بديل اختيار الصور من الجهاز (camera | gallery)
@visibleForTesting
Future<List<(Uint8List, String)>> Function(String source)? mediaDevicePicker;

Future<List<(Uint8List, String)>> _pickFromDevice(String source, {bool multi = true}) async {
  if (mediaDevicePicker != null) return mediaDevicePicker!(source);
  final picker = ImagePicker();
  final files = source == 'camera' || !multi
      ? [?await picker.pickImage(source: source == 'camera' ? ImageSource.camera : ImageSource.gallery, imageQuality: 85, maxWidth: 2000)]
      : await picker.pickMultiImage(imageQuality: 85, maxWidth: 2000, limit: 20);
  return [for (final x in files) (await x.readAsBytes(), x.name.toLowerCase().endsWith('.png') ? x.name : '${x.name.split('.').first}.jpg')];
}

/// نافذة المصدر: تصوير / من الصور / من مكتبة الوسائط (+ حذف عند الحاجة) ← camera | gallery | library | remove
Future<String?> chooseImageSource(BuildContext context, {String cameraLabel = 'تصوير', bool multi = true, bool canRemove = false, String removeLabel = 'حذف الصورة'}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('img_camera'),
            leading: const Icon(Icons.photo_camera_rounded),
            title: Text(cameraLabel),
            subtitle: const Text('ثم تختار المجلد اللي تنرفع فيه'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            key: const Key('img_gallery'),
            leading: const Icon(Icons.photo_library_rounded),
            title: Text(multi ? 'من صور الجوال (عدة صور)' : 'من صور الجوال'),
            subtitle: const Text('ثم تختار المجلد اللي تنرفع فيه'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          ListTile(
            key: const Key('img_library'),
            leading: const Icon(Icons.folder_copy_rounded, color: Brand.sun),
            title: const Text('من مكتبة الصور (المجلدات)'),
            subtitle: const Text('صور مرفوعة سابقاً في المتجر، أو ارفع داخل مجلد معيّن'),
            onTap: () => Navigator.pop(c, 'library'),
          ),
          if (canRemove)
            ListTile(
              key: const Key('img_delete'),
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
              title: Text(removeLabel),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
        ],
      ),
    ),
  );
}

/// رفع ملفات إلى مجلد ← [{id, url, thumb, alt}]
Future<List<Map<String, dynamic>>> uploadMedia(BuildContext context, List<(Uint8List, String)> files, int? folderId, {String alt = '', void Function(int done)? onProgress}) async {
  final api = apiOf(context);
  final out = <Map<String, dynamic>>[];
  var done = 0;
  for (final f in files) {
    try {
      final r = await api.upload('admin/media', 'file', f.$1, f.$2, fields: {'folder_id': ?folderId?.toString(), if (alt.isNotEmpty) 'alt': alt});
      out.add(Map<String, dynamic>.from(r['file'] as Map));
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
    onProgress?.call(++done);
  }
  return out;
}

/// من المصدر المختار إلى صور جاهزة: الجهاز ← المجلد ← رفع، أو المكتبة ← اختيار
Future<List<Map<String, dynamic>>> obtainMedia(
  BuildContext context,
  String source, {
  bool multi = true,
  int max = 20,
  String alt = '',
  void Function(int total)? onStart,
  void Function(int done)? onProgress,
}) async {
  if (source == 'library') {
    final picked = await Navigator.of(context).push<List<Map<String, dynamic>>>(
      MaterialPageRoute(
        builder: (_) => MediaLibraryScreen(select: true, single: !multi, max: max),
      ),
    );
    return (picked ?? []).take(max).toList();
  }
  // المجلد قبل الرفع: يظهر آخر مجلد مختار، ويمكن اختيار غيره أو إنشاء مجلد جديد
  final folder = await pickMediaFolder(context);
  if (folder == null || !context.mounted) return [];
  List<(Uint8List, String)> files;
  try {
    files = await _pickFromDevice(source, multi: multi);
  } catch (_) {
    toast('تعذّر فتح ${source == 'camera' ? 'الكاميرا' : 'الصور'}. اسمح للتطبيق من الإعدادات.', error: true);
    return [];
  }
  if (files.isEmpty || !context.mounted) return [];
  files = files.take(multi ? max : 1).toList();
  onStart?.call(files.length);
  return uploadMedia(context, files, folder.id, alt: alt, onProgress: onProgress);
}

// ===================== صورة واحدة (شعار العلامة، صورة القسم) =====================

/// صورة واحدة في نموذج: معاينة + إضافة/تغيير/حذف. onChanged يعطي ما يُرسل للخادم: {media_id} أو {remove_image: true} أو {} (بدون تغيير).
class SingleImageField extends StatefulWidget {
  const SingleImageField({super.key, required this.title, required this.onChanged, required this.onBusy, this.initialUrl, this.altOf, this.hint});

  final String title;
  final String? hint;
  final String? initialUrl;
  final String Function()? altOf;
  final ValueChanged<Map<String, dynamic>> onChanged;

  /// أثناء الرفع: يعطّل النموذج زر الحفظ حتى لا يُحفظ بدون الصورة
  final ValueChanged<bool> onBusy;

  @override
  State<SingleImageField> createState() => _SingleImageFieldState();
}

class _SingleImageFieldState extends State<SingleImageField> {
  late String? url = widget.initialUrl;
  bool uploading = false;

  bool get has => (url ?? '').isNotEmpty;

  void _busy(bool v) {
    setState(() => uploading = v);
    widget.onBusy(v);
  }

  Future<void> _pick() async {
    final source = await chooseImageSource(context, multi: false, canRemove: has);
    if (source == null || !mounted) return;
    if (source == 'remove') {
      setState(() => url = null);
      widget.onChanged((widget.initialUrl ?? '').isEmpty ? {} : {'remove_image': true});
      return;
    }
    final got = await obtainMedia(context, source, multi: false, max: 1, alt: widget.altOf?.call() ?? '', onStart: (_) => _busy(true));
    if (!mounted) return;
    if (uploading) _busy(false);
    if (got.isEmpty) return;
    setState(() => url = (got.first['thumb'] ?? got.first['url'])?.toString());
    widget.onChanged({'media_id': got.first['id']});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ar = context.l.isAr;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        key: const Key('single_image'),
        borderRadius: BorderRadius.circular(16),
        onTap: uploading ? null : _pick,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: 72,
                child: uploading
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : has
                    ? NetImage(url, size: 72)
                    : Container(
                        decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                        child: Icon(Icons.add_a_photo_rounded, color: cs.outline),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      uploading ? (ar ? 'جاري الرفع…' : 'Uploading…') : (has ? (ar ? 'اضغط للتغيير أو الحذف' : 'Tap to change or remove') : (ar ? 'اضغط لإضافة صورة' : 'Tap to add an image')),
                      style: TextStyle(fontSize: 12.5, color: cs.primary),
                    ),
                    if (widget.hint != null) Text(widget.hint!, style: TextStyle(fontSize: 11.5, color: cs.outline)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== صور المنتج =====================

/// أكثر عدد صور للمنتج: الخادم الذي يدعم «خيارات المنتج» يقبل 40
int productImagesMax({required bool options}) => options ? 40 : 20;

/// اسم الخيار (اللون) فوق صورته
class OptionTag extends StatelessWidget {
  const OptionTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 80),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: Brand.navy.withValues(alpha: .85), borderRadius: BorderRadius.circular(6)),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
    ),
  );
}

/// صور المنتج في الإضافة/التعديل. الشكل المحفوظ مثل الخادم: [{url, media_id, alt, thumb?, v?}] — الأولى هي الرئيسية (حد 20، أو 40 مع الخيارات).
/// v = رقم الخيار (اللون) صاحب الصورة.
class ProductImagesEditor extends StatefulWidget {
  const ProductImagesEditor({super.key, required this.images, required this.onChanged, this.altOf, this.max = 20, this.tagOf});

  final int max;

  /// اسم الخيار صاحب الصورة، أو ''
  final String Function(dynamic v)? tagOf;

  final List<Map<String, dynamic>> images;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  /// النص البديل الافتراضي (اسم المنتج)
  final String Function()? altOf;

  @override
  State<ProductImagesEditor> createState() => _ProductImagesEditorState();
}

class _ProductImagesEditorState extends State<ProductImagesEditor> {
  int uploading = 0, done = 0;

  List<Map<String, dynamic>> get images => widget.images;

  Future<void> _add() async {
    final alt = widget.altOf?.call() ?? '';
    if (images.length >= widget.max) {
      toast('الحد الأقصى ${widget.max} صورة للمنتج.', error: true);
      return;
    }
    final source = await chooseImageSource(context, cameraLabel: 'تصوير المنتج');
    if (source == null || !mounted) return;
    final got = await obtainMedia(
      context,
      source,
      max: widget.max - images.length,
      alt: alt,
      onStart: (n) => setState(() {
        uploading = n;
        done = 0;
      }),
      onProgress: (d) {
        if (mounted) setState(() => done = d);
      },
    );
    if (mounted) setState(() => uploading = 0);
    if (got.isEmpty) return;
    final have = images.map((i) => i['media_id']).toSet();
    widget.onChanged(
      [
        ...images,
        for (final m in got)
          if (!have.contains(m['id'])) {'url': m['url'], 'thumb': m['thumb'], 'media_id': m['id'], 'alt': m['alt'] ?? alt},
      ].take(widget.max).toList(),
    );
  }

  void _menu(int i) async {
    final a = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (i > 0)
              ListTile(
                key: const Key('img_main'),
                leading: const Icon(Icons.star_rounded, color: Brand.sun),
                title: const Text('اجعلها الصورة الرئيسية'),
                onTap: () => Navigator.pop(c, 'main'),
              ),
            ListTile(
              key: const Key('img_replace'),
              leading: const Icon(Icons.swap_horiz_rounded, color: Brand.teal),
              title: const Text('تغيير الصورة'),
              subtitle: const Text('تصوير أو من الصور أو من مكتبة الصور'),
              onTap: () => Navigator.pop(c, 'replace'),
            ),
            ListTile(
              key: const Key('img_remove'),
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
              title: const Text('إزالة من المنتج'),
              subtitle: const Text('تبقى في مكتبة الصور'),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (a == null || !mounted) return;
    if (a == 'replace') {
      final source = await chooseImageSource(context, cameraLabel: 'تصوير المنتج', multi: false);
      if (source == null || !mounted) return;
      final alt = widget.altOf?.call() ?? '';
      final got = await obtainMedia(context, source, multi: false, max: 1, alt: alt);
      if (got.isEmpty) return;
      final m = got.first;
      final l = [...images];
      l[i] = {'url': m['url'], 'thumb': m['thumb'], 'media_id': m['id'], 'alt': m['alt'] ?? alt, 'v': images[i]['v']};
      widget.onChanged(l);
      return;
    }
    final l = [...images];
    final x = l.removeAt(i);
    if (a == 'main') l.insert(0, x);
    widget.onChanged(l);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SectionCard(
      key: const Key('product_images'),
      title: 'صور المنتج (${images.length})',
      icon: Icons.photo_library_rounded,
      trailing: uploading > 0
          ? Text('رفع $done/$uploading…', style: const TextStyle(fontSize: 12, color: Brand.teal))
          : TextButton.icon(key: const Key('img_add'), onPressed: _add, icon: const Icon(Icons.add_a_photo_rounded), label: const Text('إضافة')),
      child: images.isEmpty && uploading == 0
          ? InkWell(
              onTap: _add,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Text('أضف صور المنتج — الأولى هي الرئيسية', style: TextStyle(color: cs.outline)),
              ),
            )
          : SizedBox(
              height: 96,
              child: ReorderableListView(
                scrollDirection: Axis.horizontal,
                buildDefaultDragHandles: false,
                onReorderItem: (a, b) {
                  final l = [...images];
                  l.insert(b, l.removeAt(a));
                  widget.onChanged(l);
                },
                footer: uploading > 0 ? const SizedBox(width: 96, child: Center(child: CircularProgressIndicator.adaptive())) : null,
                children: [
                  for (var i = 0; i < images.length; i++)
                    ReorderableDelayedDragStartListener(
                      key: ValueKey('img_${images[i]['media_id'] ?? images[i]['url']}_$i'),
                      index: i,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: InkWell(
                          key: Key('img_$i'),
                          onTap: () => _menu(i),
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            children: [
                              NetImage((images[i]['thumb'] ?? images[i]['url'])?.toString(), size: 96, radius: 12),
                              if ((widget.tagOf?.call(images[i]['v']) ?? '').isNotEmpty) PositionedDirectional(bottom: 4, start: 4, child: OptionTag(widget.tagOf!(images[i]['v']))),
                              if (i == 0)
                                PositionedDirectional(
                                  top: 4,
                                  start: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(color: Brand.sun, borderRadius: BorderRadius.circular(6)),
                                    child: const Text(
                                      'الرئيسية',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Brand.navy),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

// ===================== المجلدات: شبكة مثل ويندوز =====================

/// مجلد مكتبة الوسائط: {id: null} = المجلد الرئيسي
typedef MediaFolder = ({int? id, String name});

/// أيقونة مجلد كبيرة مع الاسم (مثل مجلدات ويندوز)
class FolderTile extends StatelessWidget {
  const FolderTile({super.key, required this.name, this.info, required this.onTap, this.onLongPress, this.selected = false, this.icon = Icons.folder_rounded, this.color = Brand.sun});

  final String name;
  final String? info;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
        decoration: BoxDecoration(
          color: selected ? Brand.teal.withValues(alpha: .1) : null,
          borderRadius: BorderRadius.circular(14),
          border: selected ? Border.all(color: Brand.teal, width: 1.5) : null,
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 50),
            Text(
              name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2),
            ),
            if (info != null) Text(info!, maxLines: 1, style: TextStyle(fontSize: 10.5, color: cs.outline)),
          ],
        ),
      ),
    );
  }
}

/// اختيار مجلد للرفع من المجلدات الموجودة (all_folders) أو إنشاء مجلد جديد ← POST admin/media/folders
/// move = نقل صور موجودة (بدل الرفع)
Future<MediaFolder?> pickMediaFolder(BuildContext context, {bool move = false}) async {
  final api = apiOf(context);
  List<Map<String, dynamic>> all;
  try {
    final r = await api.get('admin/media');
    all = ((r['all_folders'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } on ApiException catch (e) {
    toast(e.message, error: true);
    return null;
  }
  if (!context.mounted) return null;
  return showModalBottomSheet<MediaFolder>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => _FolderSheet(all: all, move: move),
  );
}

class _FolderSheet extends StatefulWidget {
  const _FolderSheet({required this.all, this.move = false});

  final bool move;

  final List<Map<String, dynamic>> all;

  @override
  State<_FolderSheet> createState() => _FolderSheetState();
}

/// تصفّح المجلدات كشبكة: ضغطة على مجلد = الدخول إليه، «مجلد جديد» يُنشأ داخل المجلد الحالي، «ارفع هنا» يختار المجلد الحالي
class _FolderSheetState extends State<_FolderSheet> {
  late final all = [...widget.all];
  late int? cur = all.any((f) => f['id'] == MediaPrefs.lastFolder) ? MediaPrefs.lastFolder : null;

  Map<String, dynamic>? byId(int? id) => id == null ? null : all.where((f) => f['id'] == id).firstOrNull;

  List<Map<String, dynamic>> get trail {
    final out = <Map<String, dynamic>>[];
    for (var f = byId(cur); f != null && out.length < 20; f = byId((f['parent_id'] as num?)?.toInt())) {
      out.insert(0, f);
    }
    return out;
  }

  List<Map<String, dynamic>> get children => all.where((f) => f['parent_id'] == cur).toList()..sort((a, b) => a['name'].toString().compareTo(b['name'].toString()));

  String get curName => byId(cur)?['name']?.toString() ?? 'المجلد الرئيسي';

  Future<void> _create() async {
    final name = await promptText(context, cur == null ? 'مجلد جديد' : 'مجلد جديد داخل «$curName»', hint: 'مثال: سماعات');
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      final r = await apiOf(context).post('admin/media/folders', {'name': name.trim(), 'parent_id': ?cur});
      final f = Map<String, dynamic>.from(r['folder'] as Map);
      if (!mounted) return;
      setState(() {
        all.add({'id': (f['id'] as num).toInt(), 'parent_id': cur, 'name': f['name']});
        cur = (f['id'] as num).toInt(); // الدخول للمجلد الجديد مباشرة
      });
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  void _choose() {
    if (!widget.move) {
      MediaPrefs.lastFolder = cur;
      MediaPrefs.lastFolderName = curName;
    }
    Navigator.pop(context, (id: cur, name: curName));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kids = children;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      maxChildSize: .92,
      builder: (c, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(widget.move ? 'اختر المجلد اللي تنتقل له' : 'اختر المجلد اللي تنرفع فيه الصور', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
          // المسار: الرئيسي › سماعات › سوني (ضغطة للرجوع)
          SizedBox(
            height: 40,
            child: ListView(
              key: const Key('folder_path'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                TextButton.icon(key: const Key('folder_home'), onPressed: () => setState(() => cur = null), icon: const Icon(Icons.home_rounded, size: 18), label: const Text('الرئيسي')),
                for (final f in trail) ...[
                  Icon(Icons.chevron_left_rounded, size: 18, color: cs.outline),
                  TextButton(onPressed: () => setState(() => cur = (f['id'] as num).toInt()), child: Text(f['name'].toString())),
                ],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: GridView.count(
              key: const Key('folder_grid'),
              controller: scroll,
              crossAxisCount: 3,
              childAspectRatio: .95,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              padding: const EdgeInsets.all(12),
              children: [
                if (cur != null)
                  FolderTile(
                    key: const Key('folder_up'),
                    name: 'رجوع',
                    icon: Icons.drive_folder_upload_rounded,
                    color: cs.outline,
                    onTap: () => setState(() => cur = (byId(cur)?['parent_id'] as num?)?.toInt()),
                  ),
                FolderTile(key: const Key('folder_new'), name: 'مجلد جديد', icon: Icons.create_new_folder_rounded, color: Brand.teal, onTap: _create),
                for (final f in kids)
                  FolderTile(
                    key: Key('folder_${f['id']}'),
                    name: f['name'].toString(),
                    info: () {
                      final n = all.where((x) => x['parent_id'] == f['id']).length;
                      return n == 0 ? null : '$n مجلد';
                    }(),
                    onTap: () => setState(() => cur = (f['id'] as num).toInt()),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('folder_pick'),
                  onPressed: _choose,
                  icon: Icon(widget.move ? Icons.drive_file_move_rounded : Icons.cloud_upload_rounded),
                  label: Text('${widget.move ? 'انقل هنا' : 'ارفع هنا'}: $curName', overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ===================== مكتبة الصور =====================

/// مكتبة الصور (GET admin/media?folder=): المجلدات كشبكة ثم الصور. «مجلد جديد» و«رفع هنا» داخل المجلد المفتوح.
/// مع select = اختيار صور وإرجاعها (single = صورة واحدة تُرجع بالضغط).
class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key, this.select = false, this.single = false, this.max = 20});

  final bool select;
  final bool single;
  final int max;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen> {
  int? folder = MediaPrefs.lastFolder;
  Map<String, dynamic>? data;
  String? error;
  final picked = <int, Map<String, dynamic>>{};
  int uploading = 0, done = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await apiOf(context).get('admin/media', {'folder': folder});
      if (mounted) setState(() => data = r);
    } on ApiException catch (e) {
      // المجلد المحفوظ حُذف: نرجع للرئيسي
      if (folder != null) {
        folder = null;
        MediaPrefs.lastFolder = null;
        return _load();
      }
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _newFolder() async {
    final name = await promptText(context, 'مجلد جديد هنا', hint: 'مثال: سماعات');
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      final r = await apiOf(context).post('admin/media/folders', {'name': name.trim(), 'parent_id': ?folder});
      final f = r['folder'] is Map ? r['folder'] as Map : const {};
      // الدخول للمجلد الجديد مباشرة
      _open((f['id'] as num?)?.toInt() ?? folder);
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  /// رفع صور من الجوال داخل المجلد المفتوح (وتُحدَّد تلقائياً عند الاختيار)
  Future<void> _uploadHere() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(key: const Key('up_camera'), leading: const Icon(Icons.photo_camera_rounded), title: const Text('تصوير'), onTap: () => Navigator.pop(c, 'camera')),
            ListTile(key: const Key('up_gallery'), leading: const Icon(Icons.photo_library_rounded), title: const Text('من صور الجوال'), onTap: () => Navigator.pop(c, 'gallery')),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    List<(Uint8List, String)> files;
    try {
      files = await _pickFromDevice(source, multi: !widget.single);
    } catch (_) {
      toast('تعذّر فتح ${source == 'camera' ? 'الكاميرا' : 'الصور'}. اسمح للتطبيق من الإعدادات.', error: true);
      return;
    }
    if (files.isEmpty || !mounted) return;
    setState(() {
      uploading = files.length;
      done = 0;
    });
    final got = await uploadMedia(context, files, folder, onProgress: (d) => mounted ? setState(() => done = d) : null);
    if (!mounted) return;
    setState(() => uploading = 0);
    MediaPrefs.lastFolder = folder;
    if (widget.select && got.isNotEmpty) {
      if (widget.single) {
        Navigator.pop(context, [got.first]);
        return;
      }
      for (final m in got) {
        if (picked.length < widget.max) picked[(m['id'] as num).toInt()] = m;
      }
    }
    _load();
  }

  void _open(int? id) {
    setState(() {
      folder = id;
      data = null;
    });
    MediaPrefs.lastFolder = id;
    _load();
  }

  // ----- إدارة المكتبة (المالك والمدير): إعادة تسمية، نقل، حذف -----

  bool get canManage => context.read<Session>().can('products_edit');

  void _reload() {
    setState(picked.clear);
    _load();
  }

  Future<void> _folderMenu(Map<String, dynamic> f) async {
    final name = f['name'].toString();
    final a = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ListTile(
              key: const Key('mf_rename'),
              leading: const Icon(Icons.edit_rounded, color: Brand.teal),
              title: const Text('إعادة تسمية'),
              onTap: () => Navigator.pop(c, 'rename'),
            ),
            ListTile(
              key: const Key('mf_delete'),
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
              title: const Text('حذف المجلد'),
              subtitle: const Text('الصور اللي داخله ما تنحذف'),
              onTap: () => Navigator.pop(c, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (a == null || !mounted) return;
    final api = apiOf(context);
    if (a == 'rename') {
      final n = await promptText(context, 'إعادة تسمية المجلد', initial: name);
      if (n == null || n.trim().isEmpty || n.trim() == name) return;
      if (await run(api.post('admin/media/folders/${f['id']}', {'name': n.trim(), 'parent_id': f['parent_id']})) != null && mounted) _load();
      return;
    }
    final files = (f['files'] as num?)?.toInt() ?? 0, subs = (f['folders'] as num?)?.toInt() ?? 0;
    final inside = [if (files > 0) '$files صورة', if (subs > 0) '$subs مجلد'].join(' و');
    if (!await confirm(context, 'حذف مجلد «$name»؟\n${inside.isEmpty ? 'المجلد فاضي.' : 'اللي داخله ($inside) ما ينحذف، ينتقل للمجلد الأعلى.'}', ok: 'حذف المجلد', danger: true)) return;
    if (await run(api.delete('admin/media/folders/${f['id']}')) == null || !mounted) return;
    if (MediaPrefs.lastFolder == (f['id'] as num).toInt()) MediaPrefs.lastFolder = null;
    _load();
  }

  /// الخادم يحسب استخدام الأقسام والعلامات فقط (used)، لا المنتجات ← التحذير يذكرها دائماً
  Future<bool> _confirmDelete(List<Map<String, dynamic>> files) {
    final used = files.where((m) => ((m['used'] as num?) ?? 0) > 0).length;
    final n = files.length;
    return confirm(
      context,
      'حذف ${n == 1 ? 'الصورة' : '$n صور'} نهائياً؟\n\n'
      '${used > 0 ? '• ${n == 1 ? 'هذه الصورة مستخدمة' : '$used منها مستخدمة'} في قسم أو علامة تجارية، وبتختفي منها.\n' : ''}'
      '• ⚠️ إذا كانت مستخدمة في منتج أو سلايدر أو صفحة، بتظهر مكسورة عند العملاء. المتجر ما يعطينا عددها، فتأكد قبل.\n'
      '• ما تقدر ترجعها بعد الحذف.',
      ok: 'حذف',
      danger: true,
    );
  }

  Future<void> _bulkDelete() async {
    if (!await _confirmDelete(picked.values.toList()) || !mounted) return;
    if (await run(apiOf(context).post('admin/media/bulk', {'action': 'delete', 'ids': picked.keys.toList()})) != null && mounted) _reload();
  }

  Future<void> _bulkMove() async {
    final to = await pickMediaFolder(context, move: true);
    if (to == null || !mounted) return;
    if (await run(apiOf(context).post('admin/media/bulk', {'action': 'move', 'ids': picked.keys.toList(), 'folder_id': to.id})) != null && mounted) _reload();
  }

  Future<void> _details(Map<String, dynamic> m) async {
    final a = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MediaSheet(file: m, canEdit: canManage),
    );
    if (a == null || !mounted) return;
    if (a == 'saved') return _load();
    picked
      ..clear()
      ..[(m['id'] as num).toInt()] = m;
    a == 'move' ? await _bulkMove() : await _bulkDelete();
    if (mounted && picked.isNotEmpty) setState(picked.clear);
  }

  void _tapFile(Map<String, dynamic> m) {
    if (!widget.select && picked.isEmpty) {
      _details(m);
      return;
    }
    if (widget.single) {
      Navigator.pop(context, [m]);
      return;
    }
    final id = (m['id'] as num).toInt();
    setState(() {
      if (picked.containsKey(id)) {
        picked.remove(id);
      } else if (!widget.select || picked.length < widget.max) {
        picked[id] = m;
      } else {
        toast('الحد الأقصى ${widget.max} صورة.', error: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = data;
    final crumbs = ((d?['breadcrumbs'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final folders = ((d?['folders'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final files = ((d?['files'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final parent = crumbs.length >= 2 ? (crumbs[crumbs.length - 2]['id'] as num?)?.toInt() : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.select ? (widget.single ? 'اختر صورة' : 'اختر الصور') : (picked.isEmpty ? 'مكتبة الصور' : 'محدد: ${picked.length}')),
        actions: [IconButton(key: const Key('media_new_folder'), tooltip: 'مجلد جديد هنا', onPressed: _newFolder, icon: const Icon(Icons.create_new_folder_rounded))],
      ),
      floatingActionButton: uploading > 0
          ? FloatingActionButton.extended(
              onPressed: null,
              icon: const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              label: Text('رفع $done/$uploading…'),
            )
          : FloatingActionButton.extended(key: const Key('media_upload_here'), heroTag: 'media-up', onPressed: _uploadHere, icon: const Icon(Icons.cloud_upload_rounded), label: const Text('رفع هنا')),
      floatingActionButtonLocation: widget.select && !widget.single ? FloatingActionButtonLocation.startFloat : FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: widget.select && !widget.single
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  key: const Key('media_done'),
                  onPressed: picked.isEmpty ? null : () => Navigator.pop(context, picked.values.toList()),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(picked.isEmpty ? 'اختر الصور' : 'إضافة ${picked.length}'),
                ),
              ),
            )
          : (!widget.select && picked.isNotEmpty)
          ? SafeArea(
              child: Padding(
                key: const Key('media_bulk'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(key: const Key('media_move'), onPressed: _bulkMove, icon: const Icon(Icons.drive_file_move_rounded), label: const Text('نقل')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('media_delete'),
                        style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: Colors.white),
                        onPressed: _bulkDelete,
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('حذف'),
                      ),
                    ),
                    IconButton(tooltip: 'إلغاء التحديد', onPressed: () => setState(picked.clear), icon: const Icon(Icons.close_rounded)),
                  ],
                ),
              ),
            )
          : null,
      body: error != null
          ? ErrorView(message: error!, onRetry: _load)
          : d == null
          ? const Center(child: CircularProgressIndicator.adaptive())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        TextButton.icon(onPressed: () => _open(null), icon: const Icon(Icons.home_rounded, size: 18), label: const Text('الرئيسي')),
                        for (final b in crumbs) ...[
                          Icon(Icons.chevron_left_rounded, size: 18, color: cs.outline),
                          TextButton(onPressed: () => _open((b['id'] as num?)?.toInt()), child: Text(b['name'].toString())),
                        ],
                      ],
                    ),
                  ),
                ),
                // المجلدات كشبكة (مثل ويندوز)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  sliver: SliverGrid.count(
                    crossAxisCount: 4,
                    childAspectRatio: .82,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    children: [
                      if (folder != null) FolderTile(key: const Key('mf_up'), name: 'رجوع', icon: Icons.drive_folder_upload_rounded, color: cs.outline, onTap: () => _open(parent)),
                      for (final f in folders)
                        FolderTile(
                          key: Key('mf_${f['id']}'),
                          name: f['name'].toString(),
                          info: '${f['files'] ?? 0} صورة',
                          onTap: () => _open((f['id'] as num).toInt()),
                          onLongPress: canManage ? () => _folderMenu(f) : null,
                        ),
                      FolderTile(key: const Key('mf_new'), name: 'مجلد جديد', icon: Icons.create_new_folder_rounded, color: Brand.teal, onTap: _newFolder),
                    ],
                  ),
                ),
                if (files.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: Text('الصور (${files.length})${!widget.select && canManage ? ' — ضغطة مطوّلة لتحديد عدة صور' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (files.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'لا توجد صور في هذا المجلد — اضغط «رفع هنا»',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.outline),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                  sliver: SliverGrid.count(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final m in files)
                        InkWell(
                          key: Key('mi_${m['id']}'),
                          onTap: () => _tapFile(m),
                          onLongPress: widget.select || !canManage ? null : () => setState(() => picked[(m['id'] as num).toInt()] = m),
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              NetImage((m['thumb'] ?? m['url'])?.toString(), size: 200, radius: 12),
                              if (picked.containsKey((m['id'] as num).toInt()))
                                Container(
                                  decoration: BoxDecoration(
                                    color: Brand.teal.withValues(alpha: .35),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Brand.teal, width: 3),
                                  ),
                                  child: const Icon(Icons.check_circle_rounded, color: Colors.white, size: 30),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// تفاصيل صورة: الاسم والنص البديل ← POST admin/media/{id}، ونقل/حذف (يرجع saved | move | delete)
class _MediaSheet extends StatefulWidget {
  const _MediaSheet({required this.file, required this.canEdit});

  final Map<String, dynamic> file;
  final bool canEdit;

  @override
  State<_MediaSheet> createState() => _MediaSheetState();
}

class _MediaSheetState extends State<_MediaSheet> {
  late final title = TextEditingController(text: (widget.file['title'] ?? '').toString());
  late final alt = TextEditingController(text: (widget.file['alt'] ?? '').toString());

  @override
  void dispose() {
    title.dispose();
    alt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.file;
    final used = (m['used'] as num?)?.toInt() ?? 0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(child: NetImage((m['url'] ?? m['thumb'])?.toString(), size: 200, radius: 14)),
          const SizedBox(height: 10),
          Text(
            [m['name'], if (m['width'] != null) '${m['width']}×${m['height']}', if (used > 0) 'مستخدمة في $used قسم أو علامة'].where((e) => (e ?? '').toString().isNotEmpty).join(' · '),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('mi_title'),
            controller: title,
            enabled: widget.canEdit,
            maxLength: 160,
            decoration: const InputDecoration(labelText: 'اسم الصورة', counterText: ''),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('mi_alt'),
            controller: alt,
            enabled: widget.canEdit,
            maxLength: 160,
            decoration: const InputDecoration(labelText: 'وصفها لمحركات البحث', counterText: ''),
          ),
          if (widget.canEdit) ...[
            const SizedBox(height: 14),
            BusyButton(
              key: const Key('mi_save'),
              label: 'حفظ',
              icon: Icons.check_rounded,
              onPressed: () async {
                final r = await run(apiOf(context).post('admin/media/${m['id']}', {'title': title.text.trim(), 'alt': alt.text.trim()}));
                if (r != null && context.mounted) Navigator.pop(context, 'saved');
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(key: const Key('mi_move'), onPressed: () => Navigator.pop(context, 'move'), icon: const Icon(Icons.drive_file_move_rounded), label: const Text('نقل')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('mi_delete'),
                    style: OutlinedButton.styleFrom(foregroundColor: Brand.red),
                    onPressed: () => Navigator.pop(context, 'delete'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('حذف'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
