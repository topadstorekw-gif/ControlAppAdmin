import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'product_images.dart';

/// أنواع الأجهزة («شنو جهازك؟» فوق منتجات القسم): إظهار/إخفاء، ترتيب، إضافة وتعديل (الاسم، الصورة)، حذف. ربط المنتجات من محرر المنتج.
class FitDevicesScreen extends StatefulWidget {
  const FitDevicesScreen({super.key});

  @override
  State<FitDevicesScreen> createState() => _FitDevicesScreenState();
}

class _FitDevicesScreenState extends State<FitDevicesScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() async {
    try {
      return await apiOf(context).get('admin/fit-devices');
    } on ApiException catch (e) {
      if (e.status != 404 || !mounted) rethrow;
      throw ApiException(
        context.l.isAr
            ? 'ميزة الأجهزة تحتاج تحديث المتجر أول: ارفع آخر نسخة من المتجر، واضغط «تحديث الآن» في لوحة التحكم، وارجع هنا.'
            : 'Devices need a newer store version. Update the store first, then come back.',
        status: 404,
      );
    }
  }

  Future<void> _edit([Map<String, dynamic>? d]) async {
    final ar = context.l.isAr;
    final name = TextEditingController(text: (d?['name'] ?? '').toString());
    final nameEn = TextEditingController(text: (d?['name_en'] ?? '').toString());
    var active = d == null || d['is_active'] == true;
    Map<String, dynamic> errors = {};
    final api = apiOf(context);
    Map<String, dynamic> imageBody = {};
    var uploading = false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          String? err(String k) => errors[k] is List ? (errors[k] as List).first.toString() : null;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(d == null ? (ar ? 'جهاز جديد' : 'New device') : (ar ? 'تعديل الجهاز' : 'Edit device'), style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  SingleImageField(
                    title: ar ? 'صورة الجهاز' : 'Device image',
                    hint: ar ? 'الأفضل صورة مربعة بخلفية شفافة أو بيضاء' : 'Square image works best',
                    initialUrl: d?['image']?.toString(),
                    altOf: () => name.text.trim(),
                    onChanged: (v) => imageBody = v,
                    onBusy: (v) => set(() => uploading = v),
                  ),
                  if (err('media_id') != null) Text(err('media_id')!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      key: const Key('fd_name'),
                      controller: name,
                      maxLength: 80,
                      decoration: InputDecoration(labelText: ar ? 'اسم الجهاز *' : 'Name *', hintText: ar ? 'مثال: آيفون 18 برو ماكس' : null, counterText: '', errorText: err('name')),
                    ),
                  ),
                  TextField(
                    key: const Key('fd_name_en'),
                    controller: nameEn,
                    maxLength: 80,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'الاسم بالإنجليزي (اختياري)' : 'Name in English (optional)', counterText: '', errorText: err('name_en')),
                  ),
                  SwitchListTile.adaptive(
                    key: const Key('fd_active'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('show_in_store')),
                    value: active,
                    onChanged: (v) => set(() => active = v),
                  ),
                  const SizedBox(height: 8),
                  BusyButton(
                    label: context.tr('save'),
                    icon: Icons.check_rounded,
                    onPressed: uploading
                        ? null
                        : () async {
                            if (name.text.trim().isEmpty) {
                              set(
                                () => errors = {
                                  'name': [ar ? 'اكتب اسم الجهاز' : 'Name is required'],
                                },
                              );
                              return;
                            }
                            final body = {'name': name.text.trim(), 'name_en': nameEn.text.trim(), 'is_active': active, ...imageBody};
                            try {
                              final r = await api.post(d == null ? 'admin/fit-devices' : 'admin/fit-devices/${d['id']}', body);
                              toast(r['message']?.toString() ?? '');
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } on ApiException catch (e) {
                              if (ctx.mounted) set(() => errors = e.fields ?? {});
                              toast(e.message, error: true);
                            }
                          },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (ok == true && mounted) reload();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('products_edit');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('fit_devices'))),
      floatingActionButton: can && data != null ? FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)) : null,
      body: body((d) {
        final list = ((d['devices'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        return ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 100),
          itemCount: list.isEmpty ? 2 : list.length + 1,
          itemBuilder: (_, n) {
            if (n == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Text(
                  ar
                      ? 'تظهر للعميل فوق المنتجات في صفحة القسم: «شنو جهازك؟»، وتحدد أجهزة كل منتج من صفحة تعديله.'
                      : 'Shown above the products in the category page as “What’s your device?”. Pick each product’s devices in its edit page.',
                  style: TextStyle(color: cs.outline, fontSize: 13, height: 1.5),
                ),
              );
            }
            if (list.isEmpty) return EmptyView(icon: Icons.phone_iphone_rounded, text: context.tr('empty'));
            final i = n - 1;
            final b = list[i];
            final active = b['is_active'] == true;
            final image = (b['image_thumb'] ?? b['image'] ?? '').toString();
            final en = (b['name_en'] ?? '').toString();
            final title = !ar && en.isNotEmpty ? en : b['name'].toString();
            return FadeSlideIn(
              key: ValueKey('fd${b['id']}'),
              index: i < 14 ? i : 0,
              offset: 10,
              child: Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ListTile(
                  leading: image.isNotEmpty
                      ? NetImage(image, size: 44)
                      : Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: Brand.navy2.withValues(alpha: .14), borderRadius: BorderRadius.circular(12)),
                          child: Icon(Icons.phone_iphone_rounded, color: cs.outline),
                        ),
                  title: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: active ? null : cs.outline),
                  ),
                  subtitle: Text('${b['products'] ?? 0} ${ar ? 'منتج' : 'products'}${active ? '' : (ar ? ' · مخفي' : ' · hidden')}'),
                  onTap: can ? () => _edit(b) : null,
                  trailing: !can
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch.adaptive(
                              value: active,
                              onChanged: (v) async {
                                final r = await run(apiOf(context).patch('admin/fit-devices/${b['id']}/active', {'is_active': v}));
                                if (r != null && mounted) reload();
                              },
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'up' || v == 'down') {
                                  final r = await run(apiOf(context).post('admin/fit-devices/${b['id']}/move', {'dir': v}), toastOk: false);
                                  if (r != null && mounted) reload();
                                } else if (v == 'delete' &&
                                    await confirm(
                                      context,
                                      ar ? 'حذف «$title»؟\n\nالمنتجات تبقى كما هي، بس ينشال منها هذا الجهاز.' : 'Delete "$title"?\n\nProducts stay as they are and only lose this device.',
                                      ok: context.tr('delete'),
                                      danger: true,
                                    ) &&
                                    context.mounted) {
                                  final r = await run(apiOf(context).delete('admin/fit-devices/${b['id']}'));
                                  if (r != null && mounted) reload();
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'up',
                                  child: ListTile(leading: const Icon(Icons.arrow_upward_rounded), title: Text(ar ? 'تحريك للأعلى' : 'Move up')),
                                ),
                                PopupMenuItem(
                                  value: 'down',
                                  child: ListTile(leading: const Icon(Icons.arrow_downward_rounded), title: Text(ar ? 'تحريك للأسفل' : 'Move down')),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: ListTile(
                                    leading: const Icon(Icons.delete_outline, color: Brand.red),
                                    title: Text(ar ? 'حذف' : 'Delete'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}
