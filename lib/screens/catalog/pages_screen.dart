import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

/// أماكن الفوتر: الخادم يرجعها قائمة [«لا تظهر»، «العمود الأول»…] (مفاتيح PHP ‏0..3 تصير List في JSON) أو {"0": …} ← {'0': …}
Map<String, String> footerColumns(dynamic v) => switch (v) {
  List() => {for (final (i, e) in v.indexed) '$i': '$e'},
  Map() => {for (final e in v.entries) '${e.key}': '${e.value}'},
  _ => {},
};

/// الصفحات والفوتر والبنر الرئيسي: إظهار الصفحات ومكانها في الفوتر، إعدادات الفوتر (ومنها «تتبع طلبك»)، ونصوص البنر.
/// محتوى الصفحات وصورة البنر تُعدّل من لوحة الويب.
class PagesScreen extends StatefulWidget {
  const PagesScreen({super.key});

  @override
  State<PagesScreen> createState() => _PagesScreenState();
}

class _PagesScreenState extends State<PagesScreen> with Loader {
  Map<String, dynamic> footer = {};
  Map<String, dynamic> hero = {};
  Map<String, dynamic> errors = {};
  final f = <String, TextEditingController>{};
  final h = <String, TextEditingController>{};

  static const footerTexts = ['col1_title', 'col2_title', 'quick_title', 'about', 'copyright'];
  static const socials = ['instagram', 'snapchat', 'tiktok', 'x', 'youtube', 'facebook', 'whatsapp'];
  static const heroTexts = ['title', 'text', 'button_text', 'button_link'];

  @override
  Future<Map<String, dynamic>> fetch() async {
    final api = apiOf(context);
    final r = await api.get('admin/pages');
    try {
      r['hero'] = (await api.get('admin/hero'))['hero'];
    } on ApiException {
      r['hero'] = {};
    }
    footer = Map<String, dynamic>.from((r['footer'] ?? {}) as Map);
    hero = Map<String, dynamic>.from((r['hero'] ?? {}) as Map);
    for (final k in [...footerTexts, ...socials]) {
      (f[k] ??= TextEditingController()).text = (footer[k] ?? '').toString();
    }
    for (final k in heroTexts) {
      (h[k] ??= TextEditingController()).text = (hero[k] ?? '').toString();
    }
    return r;
  }

  String? err(String k) => errors[k] is List ? (errors[k] as List).first.toString() : null;

  Future<void> _save(String path, Map<String, dynamic> body) async {
    setState(() => errors = {});
    try {
      final r = await apiOf(context).put(path, body);
      toast(r['message']?.toString() ?? '');
    } on ApiException catch (e) {
      setState(() => errors = e.fields ?? {});
      toast(e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('settings_edit');
    final cs = Theme.of(context).colorScheme;
    Widget tf(Map<String, TextEditingController> m, String k, String label, {int lines = 1, bool ltr = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: m[k],
        enabled: can,
        maxLines: lines,
        textDirection: ltr ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label, errorText: err(k)),
      ),
    );
    Widget sw(Map<String, dynamic> m, String k, String label, {String? sub}) => SwitchListTile.adaptive(
      key: Key('sw_$k'),
      contentPadding: EdgeInsets.zero,
      value: m[k] == true,
      onChanged: can ? (v) => setState(() => m[k] = v) : null,
      title: Text(label),
      subtitle: sub == null ? null : Text(sub),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('pages_footer'))),
      body: body((d) {
        final pages = ((d['pages'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final cols = footerColumns(d['columns']);
        final base = apiOf(context).baseUrl;
        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 40),
          children: [
            SectionCard(
              title: context.tr('hero_banner'),
              icon: Icons.view_carousel_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  sw(hero, 'enabled', ar ? 'إظهار البنر في الرئيسية' : 'Show on home page'),
                  tf(h, 'title', ar ? 'العنوان' : 'Title', lines: 2),
                  tf(h, 'text', ar ? 'النص' : 'Text', lines: 2),
                  Row(
                    children: [
                      Expanded(child: tf(h, 'button_text', ar ? 'نص الزر' : 'Button text')),
                      const SizedBox(width: 10),
                      Expanded(child: tf(h, 'button_link', ar ? 'رابط الزر' : 'Button link', ltr: true)),
                    ],
                  ),
                  if (can) BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: () => _save('admin/hero', {...hero, for (final k in heroTexts) k: h[k]!.text.trim()})),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'الفوتر' : 'Footer',
              icon: Icons.view_agenda_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  sw(footer, 'show_track', ar ? 'رابط «تتبع طلبك»' : '"Track your order" link', sub: ar ? 'أول رابط في عمود «دعنا نساعدك»' : 'First link in the help column'),
                  sw(footer, 'show_quick', ar ? 'روابط سريعة (العروض، حسابي، السلة…)' : 'Quick links'),
                  sw(footer, 'show_payments', ar ? 'شعارات طرق الدفع' : 'Payment logos'),
                  const SizedBox(height: 6),
                  tf(f, 'col1_title', ar ? 'عنوان العمود الأول' : 'Column 1 title'),
                  tf(f, 'col2_title', ar ? 'عنوان العمود الثاني' : 'Column 2 title'),
                  tf(f, 'quick_title', ar ? 'عنوان الروابط السريعة' : 'Quick links title'),
                  tf(f, 'about', ar ? 'نبذة قصيرة تحت الشعار' : 'About', lines: 3),
                  tf(f, 'copyright', ar ? 'نص الحقوق (فارغ = تلقائي)' : 'Copyright (empty = auto)'),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(ar ? 'حسابات التواصل' : 'Social accounts', style: const TextStyle(fontWeight: FontWeight.w700)),
                    children: [for (final k in socials) tf(f, k, k == 'x' ? 'X (Twitter)' : '${k[0].toUpperCase()}${k.substring(1)}', ltr: true)],
                  ),
                  if (can)
                    BusyButton(
                      key: const Key('save_footer'),
                      label: context.tr('save'),
                      icon: Icons.check_rounded,
                      // المعروض هنا فقط: إرسال style بدون devices يغيّر شكل الفوتر على كل الأجهزة، والخادم يُبقي ما لم يُرسل
                      onPressed: () => _save('admin/footer', {
                        for (final k in ['show_track', 'show_quick', 'show_payments']) k: footer[k] == true,
                        for (final k in [...footerTexts, ...socials]) k: f[k]!.text.trim(),
                      }),
                    ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'الصفحات' : 'Pages',
              icon: Icons.article_rounded,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: Column(
                children: [
                  for (final p in pages)
                    ListTile(
                      title: Text(p['title'].toString(), style: TextStyle(color: p['is_active'] == true ? null : cs.outline)),
                      subtitle: Text(cols['${p['footer_column']}']?.toString() ?? ''),
                      onTap: () => launchUrl(Uri.parse('$base${p['url']}'), mode: LaunchMode.externalApplication),
                      trailing: !can
                          ? null
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PopupMenuButton<int>(
                                  tooltip: ar ? 'مكانها في الفوتر' : 'Footer column',
                                  icon: const Icon(Icons.view_column_rounded),
                                  onSelected: (v) async {
                                    final r = await run(apiOf(context).patch('admin/pages/${p['id']}', {'footer_column': v}));
                                    if (r != null) reload();
                                  },
                                  itemBuilder: (_) => [
                                    for (final c in cols.entries) CheckedPopupMenuItem(value: int.parse(c.key), checked: '${p['footer_column']}' == c.key, child: Text(c.value.toString())),
                                  ],
                                ),
                                Switch.adaptive(
                                  value: p['is_active'] == true,
                                  onChanged: (v) async {
                                    final r = await run(apiOf(context).patch('admin/pages/${p['id']}', {'is_active': v}));
                                    if (r != null) reload();
                                  },
                                ),
                              ],
                            ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text(ar ? 'تعديل محتوى الصفحات من لوحة الويب.' : 'Edit page content in the web dashboard.', style: TextStyle(fontSize: 12, color: cs.outline)),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
