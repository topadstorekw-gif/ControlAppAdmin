import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// SEO ومحركات البحث + تسوق جوجل (Merchant Center) — نفس صفحة لوحة الويب (admin/seo)
class SeoScreen extends StatefulWidget {
  const SeoScreen({super.key});

  @override
  State<SeoScreen> createState() => _SeoScreenState();
}

class _SeoScreenState extends State<SeoScreen> with Loader {
  final ctl = <String, TextEditingController>{};
  Map<String, dynamic> merchant = {};
  Map<String, dynamic> errors = {};

  static const fields = ['home_title', 'home_description', 'keywords', 'google_verification', 'bing_verification', 'ga4_id', 'gtm_id'];

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/seo');
    final seo = Map<String, dynamic>.from((r['seo'] ?? {}) as Map);
    for (final k in fields) {
      (ctl[k] ??= TextEditingController()).text = (seo[k] ?? '').toString();
    }
    merchant = Map<String, dynamic>.from(((r['merchant'] ?? {}) as Map)['settings'] as Map? ?? {});
    return r;
  }

  Future<void> _saveSeo() async {
    final seo = Map<String, dynamic>.from((data!['seo'] ?? {}) as Map);
    final body = {...seo, for (final k in fields) k: ctl[k]!.text.trim()};
    setState(() => errors = {});
    try {
      final r = await apiOf(context).put('admin/seo', body);
      toast(r['message']?.toString() ?? '');
      setState(() {
        data!['seo'] = r['seo'];
        data!['checks'] = r['checks'];
      });
    } on ApiException catch (e) {
      setState(() => errors = e.fields ?? {});
      toast(e.message, error: true);
    }
  }

  Future<void> _saveMerchant() async {
    final r = await run(apiOf(context).put('admin/seo/merchant', merchant));
    if (r != null && mounted) {
      setState(() {
        data!['merchant'] = r['merchant'];
        data!['checks'] = r['checks'];
        merchant = Map<String, dynamic>.from((r['merchant']['settings'] ?? {}) as Map);
      });
    }
  }

  String? err(String k) => errors[k] is List ? (errors[k] as List).first.toString() : null;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('settings_edit');
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('seo'))),
      body: body((d) {
        final checks = ((d['checks'] ?? []) as List).cast<Map>();
        final ok = checks.where((c) => c['ok'] == true).length;
        final m = Map<String, dynamic>.from((d['merchant'] ?? {}) as Map);
        final stats = Map<String, dynamic>.from((m['stats'] ?? {}) as Map);
        Widget tf(String k, String label, {int lines = 1, int? max, bool ltr = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: ctl[k],
            enabled: can,
            maxLines: lines,
            maxLength: max,
            textDirection: ltr ? TextDirection.ltr : null,
            decoration: InputDecoration(labelText: label, errorText: err(k)),
          ),
        );
        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 40),
          children: [
            // ملخص الفحص
            SectionCard(
              title: ar ? 'جاهزية المتجر لجوجل' : 'Google readiness',
              icon: Icons.health_and_safety_rounded,
              trailing: Text(
                '$ok/${checks.length}',
                style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.orange),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: checks.isEmpty ? 0 : ok / checks.length),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 9, color: v > .75 ? Brand.green : Brand.orange),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final c in checks)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(c['ok'] == true ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: c['ok'] == true ? Brand.green : Brand.amber),
                      title: Text(c['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(c['text'].toString()),
                    ),
                ],
              ),
            ),
            // تسوق جوجل
            SectionCard(
              title: ar ? 'تسوق جوجل (Merchant Center)' : 'Google Shopping',
              icon: Icons.shopping_bag_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _stat(ar ? 'في الملف' : 'In feed', stats['included'], Brand.green),
                      _stat(ar ? 'مستبعد' : 'Skipped', stats['skipped'], Brand.amber),
                      _stat(ar ? 'نفد' : 'Out of stock', stats['out_of_stock'], Brand.red),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                    decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(m['feed_url']?.toString() ?? '', textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: m['feed_url']?.toString() ?? ''));
                            toast(ar ? 'تم نسخ رابط ملف المنتجات' : 'Feed URL copied');
                          },
                        ),
                      ],
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: merchant['feed_enabled'] == true,
                    onChanged: can ? (v) => setState(() => merchant['feed_enabled'] = v) : null,
                    title: Text(ar ? 'تشغيل ملف المنتجات لجوجل' : 'Enable product feed'),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: merchant['returns_enabled'] == true,
                    onChanged: can ? (v) => setState(() => merchant['returns_enabled'] = v) : null,
                    title: Text(ar ? 'سياسة استرجاع' : 'Return policy'),
                  ),
                  if (merchant['returns_enabled'] == true) ...[
                    _stepper(ar ? 'مدة الاسترجاع (أيام)' : 'Return window (days)', 'return_days', 1, 365, can),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: 'customer', label: Text(ar ? 'الرسوم على العميل' : 'Customer pays')),
                        ButtonSegment(value: 'free', label: Text(ar ? 'استرجاع مجاني' : 'Free returns')),
                      ],
                      selected: {merchant['return_fees']?.toString() ?? 'customer'},
                      onSelectionChanged: can ? (v) => setState(() => merchant['return_fees'] = v.first) : null,
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: 'mail', label: Text(ar ? 'مندوب يستلم' : 'Pickup')),
                        ButtonSegment(value: 'store', label: Text(ar ? 'في المحل' : 'In store')),
                      ],
                      selected: {merchant['return_method']?.toString() ?? 'mail'},
                      onSelectionChanged: can ? (v) => setState(() => merchant['return_method'] = v.first) : null,
                    ),
                  ],
                  const SizedBox(height: 10),
                  _stepper(ar ? 'أقل مدة تجهيز (أيام)' : 'Min handling (days)', 'handling_min', 0, 30, can),
                  _stepper(ar ? 'أقصى مدة تجهيز (أيام)' : 'Max handling (days)', 'handling_max', 0, 30, can),
                  if (can) ...[const SizedBox(height: 10), BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: _saveMerchant)],
                ],
              ),
            ),
            // إعدادات SEO
            SectionCard(
              title: ar ? 'ظهور المتجر في جوجل' : 'Search appearance',
              icon: Icons.travel_explore_rounded,
              child: Column(
                children: [
                  tf('home_title', ar ? 'عنوان المتجر في جوجل' : 'Home title', max: 70),
                  tf('home_description', ar ? 'وصف المتجر في جوجل' : 'Home description', lines: 3, max: 170),
                  tf('keywords', ar ? 'كلمات مفتاحية (مفصولة بفاصلة)' : 'Keywords'),
                  tf('google_verification', ar ? 'كود تحقق Google Search Console' : 'Google verification', ltr: true),
                  tf('bing_verification', ar ? 'كود تحقق Bing' : 'Bing verification', ltr: true),
                  tf('ga4_id', 'Google Analytics (G-XXXX)', ltr: true),
                  tf('gtm_id', 'Google Tag Manager (GTM-XXXX)', ltr: true),
                  if (can) BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: _saveSeo),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _stat(String label, dynamic n, Color c) => Expanded(
    child: Column(
      children: [
        CountUp(
          value: ((n as num?) ?? 0).toDouble(),
          format: (v) => '${v.round()}',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c),
        ),
        Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
      ],
    ),
  );

  Widget _stepper(String label, String k, int min, int max, bool can) {
    final v = (merchant[k] as num?)?.toInt() ?? min;
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton.filledTonal(onPressed: can && v > min ? () => setState(() => merchant[k] = v - 1) : null, icon: const Icon(Icons.remove_rounded)),
        SizedBox(
          width: 44,
          child: Text(
            '$v',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton.filledTonal(onPressed: can && v < max ? () => setState(() => merchant[k] = v + 1) : null, icon: const Icon(Icons.add_rounded)),
      ],
    );
  }
}
