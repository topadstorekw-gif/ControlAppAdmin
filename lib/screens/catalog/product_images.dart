import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// صور المنتج في الإضافة/التعديل: تصوير أو من الصور (رفع إلى مكتبة الوسائط في مجلد تختاره أو تنشئه) أو اختيار من المكتبة.
/// الشكل المحفوظ مثل الخادم: [{url, media_id, alt, thumb?}] — الأولى هي الرئيسية (حد 20).
class ProductImagesEditor extends StatefulWidget {
  const ProductImagesEditor({super.key, required this.images, required this.onChanged, this.altOf});

  final List<Map<String, dynamic>> images;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  /// النص البديل الافتراضي (اسم المنتج)
  final String Function()? altOf;

  /// آخر مجلد رُفعت إليه الصور (يبقى مختاراً للمرة القادمة)
  static int? lastFolder;
  static String? lastFolderName;

  /// للاختبارات: بديل اختيار الصور من الجهاز
  @visibleForTesting
  static Future<List<(Uint8List, String)>> Function(String source)? debugPicker;

  @override
  State<ProductImagesEditor> createState() => _ProductImagesEditorState();
}

class _ProductImagesEditorState extends State<ProductImagesEditor> {
  int uploading = 0, done = 0;

  List<Map<String, dynamic>> get images => widget.images;

  Future<List<(Uint8List, String)>> _pick(String source) async {
    if (ProductImagesEditor.debugPicker != null) return ProductImagesEditor.debugPicker!(source);
    final picker = ImagePicker();
    final files = source == 'camera'
        ? [?await picker.pickImage(source: ImageSource.camera, imageQuality: 85, maxWidth: 2000)]
        : await picker.pickMultiImage(imageQuality: 85, maxWidth: 2000, limit: 20);
    return [for (final x in files) (await x.readAsBytes(), x.name.toLowerCase().endsWith('.png') ? x.name : '${x.name.split('.').first}.jpg')];
  }

  Future<void> _add() async {
    final alt = widget.altOf?.call() ?? '';
    if (images.length >= 20) {
      toast('الحد الأقصى 20 صورة للمنتج.', error: true);
      return;
    }
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(key: const Key('img_camera'), leading: const Icon(Icons.photo_camera_rounded), title: const Text('تصوير المنتج'), onTap: () => Navigator.pop(c, 'camera')),
            ListTile(key: const Key('img_gallery'), leading: const Icon(Icons.photo_library_rounded), title: const Text('من الصور (عدة صور)'), onTap: () => Navigator.pop(c, 'gallery')),
            ListTile(
              key: const Key('img_library'),
              leading: const Icon(Icons.perm_media_rounded),
              title: const Text('من مكتبة الوسائط'),
              subtitle: const Text('صور مرفوعة سابقاً في المتجر'),
              onTap: () => Navigator.pop(c, 'library'),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (source == 'library') {
      final picked = await Navigator.of(context).push<List<Map<String, dynamic>>>(MaterialPageRoute(builder: (_) => const MediaLibraryScreen(select: true)));
      if (picked == null || picked.isEmpty) return;
      final have = images.map((i) => i['media_id']).toSet();
      widget.onChanged(
        [
          ...images,
          for (final m in picked)
            if (!have.contains(m['id'])) {'url': m['url'], 'thumb': m['thumb'], 'media_id': m['id'], 'alt': m['alt'] ?? alt},
        ].take(20).toList(),
      );
      return;
    }
    // المجلد قبل الرفع: يظهر آخر مجلد مختار، ويمكن اختيار غيره أو إنشاء مجلد جديد
    final folder = await pickMediaFolder(context);
    if (folder == null || !mounted) return;
    List<(Uint8List, String)> files;
    try {
      files = await _pick(source);
    } catch (_) {
      toast('تعذّر فتح ${source == 'camera' ? 'الكاميرا' : 'الصور'}. اسمح للتطبيق من الإعدادات.', error: true);
      return;
    }
    if (files.isEmpty || !mounted) return;
    files = files.take(20 - images.length).toList();
    final api = apiOf(context);
    setState(() {
      uploading = files.length;
      done = 0;
    });
    var list = [...images];
    for (final f in files) {
      try {
        final r = await api.upload('admin/media', 'file', f.$1, f.$2, fields: {'folder_id': ?folder.id?.toString(), if (alt.isNotEmpty) 'alt': alt});
        final m = Map<String, dynamic>.from(r['file'] as Map);
        list = [
          ...list,
          {'url': m['url'], 'thumb': m['thumb'], 'media_id': m['id'], 'alt': m['alt'] ?? alt},
        ];
        widget.onChanged(list);
      } on ApiException catch (e) {
        toast(e.message, error: true);
      }
      if (mounted) setState(() => done++);
    }
    if (mounted) setState(() => uploading = 0);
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
              key: const Key('img_remove'),
              leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
              title: const Text('إزالة من المنتج'),
              subtitle: const Text('تبقى في مكتبة الوسائط'),
              onTap: () => Navigator.pop(c, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (a == null) return;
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

/// مجلد مكتبة الوسائط: {id: null} = المجلد الرئيسي
typedef MediaFolder = ({int? id, String name});

/// اختيار مجلد للرفع من المجلدات الموجودة (all_folders) أو إنشاء مجلد جديد ← POST admin/media/folders
Future<MediaFolder?> pickMediaFolder(BuildContext context) async {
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
    builder: (c) => _FolderSheet(all: all),
  );
}

class _FolderSheet extends StatefulWidget {
  const _FolderSheet({required this.all});

  final List<Map<String, dynamic>> all;

  @override
  State<_FolderSheet> createState() => _FolderSheetState();
}

/// تصفّح المجلدات مثل الملفات: ضغطة على مجلد = الدخول إليه، «مجلد جديد» يُنشأ داخل المجلد الحالي، «ارفع هنا» يختار المجلد الحالي
class _FolderSheetState extends State<_FolderSheet> {
  late final all = [...widget.all];
  late int? cur = all.any((f) => f['id'] == ProductImagesEditor.lastFolder) ? ProductImagesEditor.lastFolder : null;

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
    ProductImagesEditor.lastFolder = cur;
    ProductImagesEditor.lastFolderName = curName;
    Navigator.pop(context, (id: cur, name: curName));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kids = children;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      maxChildSize: .92,
      builder: (c, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text('اختر مجلد الصور', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                FilledButton.tonalIcon(key: const Key('folder_new'), onPressed: _create, icon: const Icon(Icons.create_new_folder_rounded), label: const Text('مجلد جديد هنا')),
              ],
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
            child: ListView(
              controller: scroll,
              children: [
                if (cur != null)
                  ListTile(
                    key: const Key('folder_up'),
                    leading: const Icon(Icons.arrow_upward_rounded),
                    title: const Text('رجوع للمجلد السابق'),
                    onTap: () => setState(() => cur = (byId(cur)?['parent_id'] as num?)?.toInt()),
                  ),
                for (final f in kids)
                  ListTile(
                    key: Key('folder_${f['id']}'),
                    leading: const Icon(Icons.folder_rounded, color: Brand.sun, size: 30),
                    title: Text(f['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Builder(
                      builder: (_) {
                        final n = all.where((x) => x['parent_id'] == f['id']).length;
                        return Text(n == 0 ? 'فارغ من المجلدات' : '$n مجلد داخله', style: TextStyle(fontSize: 12, color: cs.outline));
                      },
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => setState(() => cur = (f['id'] as num).toInt()),
                  ),
                if (kids.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'لا توجد مجلدات هنا — ارفع هنا أو أنشئ مجلداً جديداً',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.outline),
                    ),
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
                  icon: const Icon(Icons.cloud_upload_rounded),
                  label: Text('ارفع هنا: $curName', overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// مكتبة الوسائط (GET admin/media?folder=): تصفّح المجلدات والصور. مع select = اختيار صور وإرجاعها.
class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key, this.select = false});

  final bool select;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen> {
  int? folder = ProductImagesEditor.lastFolder;
  Map<String, dynamic>? data;
  String? error;
  final picked = <int, Map<String, dynamic>>{};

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
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> _newFolder() async {
    final name = await promptText(context, 'مجلد جديد هنا', hint: 'مثال: سماعات');
    if (name == null || name.trim().isEmpty || !mounted) return;
    try {
      await apiOf(context).post('admin/media/folders', {'name': name.trim(), 'parent_id': ?folder});
      _load();
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  void _open(int? id) {
    folder = id;
    data = null;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final crumbs = ((d?['breadcrumbs'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final folders = ((d?['folders'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final files = ((d?['files'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.select ? 'اختر صوراً' : 'مكتبة الوسائط'),
        actions: [IconButton(key: const Key('media_new_folder'), tooltip: 'مجلد جديد هنا', onPressed: _newFolder, icon: const Icon(Icons.create_new_folder_rounded))],
      ),
      bottomNavigationBar: widget.select
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  key: const Key('media_done'),
                  onPressed: picked.isEmpty ? null : () => Navigator.pop(context, picked.values.toList()),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(picked.isEmpty ? 'اختر الصور' : 'إضافة ${picked.length} للمنتج'),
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
                          const Icon(Icons.chevron_left_rounded, size: 18),
                          TextButton(onPressed: () => _open((b['id'] as num?)?.toInt()), child: Text(b['name'].toString())),
                        ],
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  sliver: SliverList.list(
                    children: [
                      for (final f in folders)
                        ListTile(
                          key: Key('mf_${f['id']}'),
                          leading: const Icon(Icons.folder_rounded, color: Brand.sun),
                          title: Text(f['name'].toString()),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: () => _open((f['id'] as num).toInt()),
                        ),
                    ],
                  ),
                ),
                if (files.isEmpty && folders.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyView(icon: Icons.photo_outlined, text: 'لا توجد صور في هذا المجلد'),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverGrid.count(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (final m in files)
                        InkWell(
                          key: Key('mi_${m['id']}'),
                          onTap: widget.select
                              ? () => setState(() {
                                  final id = (m['id'] as num).toInt();
                                  picked.containsKey(id) ? picked.remove(id) : picked[id] = m;
                                })
                              : null,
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
