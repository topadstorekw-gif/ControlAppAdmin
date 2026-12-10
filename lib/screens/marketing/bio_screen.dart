import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// صفحة Bio (روابط إنستغرام /links): النصوص، أزرار التواصل (ترتيب/إيقاف/إضافة)، زر التسوق، روابط التطبيق.
/// الصور (الشعار وصور المنتجات) تبقى كما هي وتُعدّل من لوحة الويب.
class BioScreen extends StatefulWidget {
  const BioScreen({super.key});

  @override
  State<BioScreen> createState() => _BioScreenState();
}

class _BioScreenState extends State<BioScreen> with Loader {
  Map<String, dynamic> bio = {};
  Map<String, dynamic> errors = {};
  final ctl = <String, TextEditingController>{};

  static const texts = [
    'name', 'name_en', 'tagline', 'tagline_en', 'shop_label', 'shop_label_en', 'shop_hint', 'shop_hint_en', 'shop_url', //
    'contact_title', 'contact_title_en', 'apps_title', 'apps_title_en', 'apps_text', 'apps_text_en', 'ios_url', 'android_url',
    'footer_text', 'footer_text_en',
  ];

  static const icons = <String, IconData>{
    'whatsapp': Icons.chat_rounded,
    'phone': Icons.call_rounded,
    'location': Icons.location_on_rounded,
    'instagram': Icons.camera_alt_rounded,
    'snapchat': Icons.photo_camera_front_rounded,
    'tiktok': Icons.music_note_rounded,
    'x': Icons.alternate_email_rounded,
    'youtube': Icons.play_circle_fill_rounded,
    'facebook': Icons.facebook_rounded,
    'email': Icons.mail_rounded,
    'link': Icons.link_rounded,
  };

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/bio');
    _apply(r);
    return r;
  }

  void _apply(Map<String, dynamic> r) {
    bio = Map<String, dynamic>.from((r['bio'] ?? {}) as Map);
    bio['links'] = ((bio['links'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    for (final k in texts) {
      (ctl[k] ??= TextEditingController()).text = (bio[k] ?? '').toString();
    }
  }

  List<Map<String, dynamic>> get links => (bio['links'] as List).cast<Map<String, dynamic>>();

  Future<void> _save() async {
    final body = {...bio, for (final k in texts) k: ctl[k]!.text.trim()};
    setState(() => errors = {});
    try {
      final r = await apiOf(context).put('admin/bio', body);
      toast(r['message']?.toString() ?? '');
      setState(() {
        data = r;
        _apply(r);
      });
    } on ApiException catch (e) {
      setState(() => errors = e.fields ?? {});
      toast(e.message, error: true);
    }
  }

  String? err(String k) => errors[k] is List ? (errors[k] as List).first.toString() : null;

  Future<void> _editLink(int? i) async {
    final ar = context.l.isAr;
    Map<String, dynamic> obj(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final types = obj(data!['types']);
    final fallbacks = obj(data!['fallbacks']);
    final l = i == null ? {'type': 'whatsapp', 'enabled': true, 'value': '', 'label': '', 'label_en': '', 'sub': '', 'sub_en': ''} : Map<String, dynamic>.from(links[i]);
    final c = {
      for (final k in ['value', 'label', 'label_en', 'sub', 'sub_en']) k: TextEditingController(text: (l[k] ?? '').toString()),
    };
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(i == null ? (ar ? 'زر جديد' : 'New button') : (ar ? 'تعديل الزر' : 'Edit button'), style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: l['type'].toString(),
                  decoration: InputDecoration(labelText: ar ? 'النوع' : 'Type'),
                  items: [
                    for (final t in types.entries)
                      DropdownMenuItem(
                        value: t.key,
                        child: Row(children: [Icon(icons[t.key] ?? Icons.link, size: 20), const SizedBox(width: 8), Text((t.value as Map)['label'].toString())]),
                      ),
                  ],
                  onChanged: (v) => set(() => l['type'] = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c['value'],
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: ar ? 'الرقم / الحساب / الرابط' : 'Number / handle / URL',
                    helperText: fallbacks[l['type']] != null ? '${ar ? 'فارغ = ' : 'Empty = '}${fallbacks[l['type']]}' : null,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c['label'],
                  decoration: InputDecoration(labelText: ar ? 'العنوان' : 'Label (Arabic)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c['label_en'],
                  decoration: const InputDecoration(labelText: 'Label (English)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c['sub'],
                  decoration: InputDecoration(labelText: ar ? 'نص صغير تحت العنوان' : 'Subtitle (Arabic)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c['sub_en'],
                  decoration: const InputDecoration(labelText: 'Subtitle (English)'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: () => Navigator.pop(ctx, true), icon: const Icon(Icons.check_rounded), label: Text(context.tr('save'))),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved != true) return;
    for (final e in c.entries) {
      l[e.key] = e.value.text.trim();
    }
    if ((l['label'] as String).isEmpty) l['label'] = ((types[l['type']] ?? {}) as Map)['label']?.toString() ?? '';
    setState(() => i == null ? links.add(l) : links[i] = l);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('settings_edit');
    Widget sw(String k, String label, {String? sub}) => SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: bio[k] == true,
      onChanged: can ? (v) => setState(() => bio[k] = v) : null,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: sub == null ? null : Text(sub),
    );
    Widget pair(String k, String label, {int lines = 1, String? hint}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          TextField(
            controller: ctl[k],
            enabled: can,
            maxLines: lines,
            decoration: InputDecoration(labelText: label, hintText: hint, errorText: err(k)),
          ),
          if (ctl.containsKey('${k}_en')) ...[
            const SizedBox(height: 8),
            TextField(
              controller: ctl['${k}_en'],
              enabled: can,
              maxLines: lines,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: '$label (English)', errorText: err('${k}_en')),
            ),
          ],
        ],
      ),
    );
    Widget one(String k, String label, {bool ltr = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctl[k],
        enabled: can,
        textDirection: ltr ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label, errorText: err(k)),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('bio_page')),
        actions: [
          if (data?['url'] != null)
            IconButton(
              tooltip: ar ? 'فتح الصفحة' : 'Open page',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => launchUrl(Uri.parse(data!['url'].toString()), mode: LaunchMode.externalApplication),
            ),
        ],
      ),
      body: body((d) {
        final store = Map<String, dynamic>.from((d['store'] ?? {}) as Map);
        final max = ((d['limits'] ?? {}) as Map)['links'] as num? ?? 12;
        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 40),
          children: [
            if (!can) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(context.tr('read_only'))),
            SectionCard(
              child: Column(
                children: [
                  sw('enabled', ar ? 'تشغيل صفحة Bio' : 'Bio page enabled', sub: d['url']?.toString()),
                  sw('lang_switch', ar ? 'زر العربي / English' : 'Language switch'),
                  sw('verified', ar ? 'علامة التوثيق بجانب الاسم' : 'Verified badge'),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'الاسم والوصف' : 'Name & tagline',
              icon: Icons.badge_rounded,
              child: Column(
                children: [
                  pair('name', ar ? 'الاسم' : 'Name', hint: store['name']?.toString()),
                  pair('tagline', ar ? 'الوصف' : 'Tagline', lines: 2),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'أزرار التواصل' : 'Contact buttons',
              icon: Icons.touch_app_rounded,
              trailing: Text('${links.length}/$max', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  sw('contact_enabled', ar ? 'إظهار قسم التواصل' : 'Show contact section'),
                  pair('contact_title', ar ? 'عنوان القسم' : 'Section title'),
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorderItem: (a, b) {
                      if (!can) return;
                      HapticFeedback.mediumImpact();
                      setState(() => links.insert(b, links.removeAt(a)));
                    },
                    children: [
                      for (var i = 0; i < links.length; i++)
                        Container(
                          key: ValueKey('l$i-${links[i]['type']}-${links[i]['label']}'),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerLow, borderRadius: BorderRadius.circular(14)),
                          child: ListTile(
                            contentPadding: const EdgeInsetsDirectional.only(start: 4, end: 4),
                            leading: can
                                ? ReorderableDragStartListener(
                                    index: i,
                                    child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_indicator_rounded)),
                                  )
                                : null,
                            title: Row(
                              children: [
                                Icon(icons[links[i]['type']] ?? Icons.link, size: 18, color: Brand.orange),
                                const SizedBox(width: 6),
                                Expanded(child: Text(links[i]['label'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ],
                            ),
                            subtitle: Text(
                              (links[i]['value'] ?? '').toString().isEmpty ? (ar ? 'من إعدادات المتجر' : 'From store settings') : links[i]['value'].toString(),
                              maxLines: 1,
                              textDirection: TextDirection.ltr,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: can ? () => _editLink(i) : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch.adaptive(value: links[i]['enabled'] == true, onChanged: can ? (v) => setState(() => links[i]['enabled'] = v) : null),
                                if (can)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
                                    onPressed: () => setState(() => links.removeAt(i)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (can && links.length < max) OutlinedButton.icon(onPressed: () => _editLink(null), icon: const Icon(Icons.add_rounded), label: Text(ar ? 'إضافة زر' : 'Add button')),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'زر «تسوّق الآن»' : 'Shop button',
              icon: Icons.shopping_cart_rounded,
              child: Column(
                children: [
                  sw('shop_enabled', ar ? 'إظهار الزر وصور المنتجات' : 'Show button & product images'),
                  pair('shop_label', ar ? 'نص الزر' : 'Label'),
                  pair('shop_hint', ar ? 'النص الصغير' : 'Hint'),
                  one('shop_url', ar ? 'الرابط (مثل / أو /deals)' : 'Link', ltr: true),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'تطبيق المتجر' : 'Store app',
              icon: Icons.phone_iphone_rounded,
              child: Column(
                children: [
                  sw('apps_enabled', ar ? 'إظهار قسم التطبيق' : 'Show app section'),
                  pair('apps_title', ar ? 'العنوان' : 'Title'),
                  pair('apps_text', ar ? 'الوصف' : 'Text', lines: 2),
                  one('ios_url', 'App Store (https://…)', ltr: true),
                  one('android_url', 'Google Play (https://…)', ltr: true),
                ],
              ),
            ),
            SectionCard(title: ar ? 'التذييل' : 'Footer', icon: Icons.short_text_rounded, child: pair('footer_text', ar ? 'نص التذييل' : 'Footer text')),
            if (can)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: _save),
              ),
          ],
        );
      }),
    );
  }
}
