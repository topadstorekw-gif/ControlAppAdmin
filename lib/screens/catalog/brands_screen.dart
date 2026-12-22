import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'product_images.dart';

/// العلامات التجارية: إظهار/إخفاء، ترتيب، إضافة وتعديل (الاسم، الوصف، اللون، حقول جوجل)، حذف. الشعار من لوحة الويب.
class BrandsScreen extends StatefulWidget {
  const BrandsScreen({super.key});

  @override
  State<BrandsScreen> createState() => _BrandsScreenState();
}

class _BrandsScreenState extends State<BrandsScreen> with Loader {
  static const colors = ['#131921', '#232f3e', '#ff9900', '#b12704', '#067d62', '#0b5cad', '#7c3aed', '#db2777', '#0891b2', '#6b7280'];

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/brands');

  static Color? hex(dynamic v) {
    final s = (v ?? '').toString();
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(s)) return null;
    return Color(int.parse('FF${s.substring(1)}', radix: 16));
  }

  Future<void> _edit([Map<String, dynamic>? b]) async {
    final ar = context.l.isAr;
    final c = {
      for (final k in ['name', 'name_ar', 'description', 'slug', 'meta_title', 'meta_description']) k: TextEditingController(text: (b?[k] ?? '').toString()),
    };
    String? color = b?['color']?.toString();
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
          Widget tf(String k, String label, {int lines = 1, bool ltr = false, int? max}) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: c[k],
              maxLines: lines,
              maxLength: max,
              textDirection: ltr ? TextDirection.ltr : null,
              decoration: InputDecoration(labelText: label, errorText: err(k)),
            ),
          );
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(b == null ? (ar ? 'علامة جديدة' : 'New brand') : (ar ? 'تعديل العلامة' : 'Edit brand'), style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  SingleImageField(
                    title: ar ? 'شعار العلامة' : 'Brand logo',
                    hint: ar ? 'الأفضل صورة مربعة بخلفية شفافة أو بيضاء' : 'Square image works best',
                    initialUrl: b?['logo']?.toString(),
                    altOf: () => c['name']!.text.trim(),
                    onChanged: (v) => imageBody = v,
                    onBusy: (v) => set(() => uploading = v),
                  ),
                  if (err('media_id') != null) Text(err('media_id')!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  tf('name', ar ? 'الاسم بالإنجليزي' : 'Name (English)', ltr: true),
                  tf('name_ar', ar ? 'الاسم بالعربي' : 'Name (Arabic)'),
                  tf('description', ar ? 'وصف قصير' : 'Short description', lines: 2, max: 200),
                  Text(ar ? 'لون العلامة' : 'Brand color', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final h in [null, ...colors])
                        GestureDetector(
                          onTap: () => set(() => color = h),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: hex(h) ?? Theme.of(ctx).colorScheme.surfaceContainerHighest,
                              shape: BoxShape.circle,
                              border: Border.all(color: color == h ? Brand.orange : Colors.transparent, width: 3),
                            ),
                            child: h == null ? const Icon(Icons.block_rounded, size: 18) : null,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(ar ? 'تحسين الظهور في جوجل' : 'Google (SEO)', style: const TextStyle(fontWeight: FontWeight.w700)),
                    children: [
                      tf('slug', ar ? 'الرابط (إنجليزي)' : 'Slug', ltr: true),
                      tf('meta_title', ar ? 'عنوان جوجل' : 'Meta title', max: 70),
                      tf('meta_description', ar ? 'وصف جوجل' : 'Meta description', lines: 2, max: 170),
                    ],
                  ),
                  const SizedBox(height: 8),
                  BusyButton(
                    label: context.tr('save'),
                    icon: Icons.check_rounded,
                    onPressed: uploading
                        ? null
                        : () async {
                            final body = {
                              for (final e in c.entries)
                                // الخادم لا يرجع حقول SEO في القائمة: فارغ هنا لا يعني مسحها، فلا نرسلها حتى لا تُمسح القيم المحفوظة
                                if (!(b != null && e.key.startsWith('meta_') && !b.containsKey(e.key) && e.value.text.trim().isEmpty)) e.key: e.value.text.trim(),
                              'color': color ?? '',
                              ...imageBody,
                            };
                            try {
                              final r = b == null ? await api.post('admin/brands', body) : await api.post('admin/brands/${b['id']}', body);
                              toast(r['message']?.toString() ?? '');
                              if (ctx.mounted) Navigator.pop(ctx, true);
                            } on ApiException catch (e) {
                              set(() => errors = e.fields ?? {});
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
    if (ok == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('products_edit');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('brands'))),
      floatingActionButton: can ? FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)) : null,
      body: body((d) {
        final list = ((d['brands'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (list.isEmpty) {
          return ListView(
            children: [EmptyView(icon: Icons.workspace_premium_outlined, text: context.tr('empty'))],
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 100),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final b = list[i];
            final active = b['is_active'] == true;
            final col = hex(b['color']) ?? Brand.navy2;
            return FadeSlideIn(
              key: ValueKey('br${b['id']}'),
              index: i < 14 ? i : 0,
              offset: 10,
              child: Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: ListTile(
                  leading: (b['logo'] ?? '').toString().isNotEmpty
                      ? NetImage(b['logo'].toString(), size: 44)
                      : Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: col.withValues(alpha: .14), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            b['name'].toString().characters.first.toUpperCase(),
                            style: TextStyle(color: col, fontWeight: FontWeight.w800, fontSize: 18),
                          ),
                        ),
                  title: Text(
                    '${b['name_ar']} · ${b['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: active ? null : cs.outline),
                  ),
                  subtitle: Text('${b['products']} ${ar ? 'منتج' : 'products'}${active ? '' : (ar ? ' · مخفية' : ' · hidden')}'),
                  onTap: can ? () => _edit(b) : null,
                  trailing: !can
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch.adaptive(
                              value: active,
                              onChanged: (v) async {
                                final r = await run(apiOf(context).patch('admin/brands/${b['id']}/active', {'is_active': v}));
                                if (r != null) reload();
                              },
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) async {
                                if (v == 'up' || v == 'down') {
                                  final r = await run(apiOf(context).post('admin/brands/${b['id']}/move', {'dir': v}), toastOk: false);
                                  if (r != null) reload();
                                } else if (v == 'delete' && await confirm(context, ar ? 'حذف «${b['name_ar']}»؟' : 'Delete "${b['name']}"?', danger: true) && context.mounted) {
                                  final r = await run(apiOf(context).delete('admin/brands/${b['id']}'));
                                  if (r != null) reload();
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
