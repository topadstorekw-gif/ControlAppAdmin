import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// مصدر الطلب: المنصة (موقع/أندرويد/آيفون) والقناة (جوجل، إنستغرام، واتساب…)
IconData platformIcon(String? p) => switch (p) {
  'android' => Icons.android_rounded,
  'ios' => Icons.phone_iphone_rounded,
  'pos' => Icons.storefront_rounded,
  _ => Icons.language_rounded,
};

/// شارة صغيرة في قائمة الطلبات
class ChannelBadge extends StatelessWidget {
  const ChannelBadge({super.key, required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final src = order['source']?.toString();
    final label = order['channel_label']?.toString();
    final ar = context.l.isAr;
    final text =
        label ??
        switch (src) {
          'pos' => ar ? 'نقطة البيع' : 'POS',
          'android' => ar ? 'أندرويد' : 'Android',
          'ios' => ar ? 'آيفون' : 'iPhone',
          _ => null,
        };
    if (text == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(platformIcon(src), size: 12, color: Brand.teal),
          const SizedBox(width: 3),
          Text(
            text,
            style: const TextStyle(fontSize: 11, color: Brand.teal, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// بطاقة «مصدر الطلب وجهاز العميل» في صفحة الطلب (order.origin)
class OriginCard extends StatelessWidget {
  const OriginCard({super.key, required this.origin});

  final Map<String, dynamic> origin;

  @override
  Widget build(BuildContext context) {
    final o = origin;
    final ar = context.l.isAr;
    String? s(dynamic v) => v == null || v.toString().isEmpty ? null : v.toString();
    final utm = o['utm'] is Map ? Map<String, dynamic>.from(o['utm'] as Map) : <String, dynamic>{};
    final app = o['app'] is Map ? Map<String, dynamic>.from(o['app'] as Map) : <String, dynamic>{};
    final visits = o['visits'] is Map ? Map<String, dynamic>.from(o['visits'] as Map) : <String, dynamic>{};
    final rows = <(String, String?, Color?)>[
      (ar ? 'المنصة' : 'Platform', s(o['platform_label']), null),
      (ar ? 'القناة' : 'Channel', s(o['channel_label']), Brand.teal),
      if (s(o['first_channel_label']) != null && o['first_channel_label'] != o['channel_label']) (ar ? 'أول زيارة من' : 'First visit via', s(o['first_channel_label']), null),
      (ar ? 'الجهاز' : 'Device', s(o['device']), null),
      if (o['in_app'] != null && o['in_app'] != false) (ar ? 'داخل تطبيق' : 'In-app browser', s(o['in_app']) == 'true' ? (ar ? 'نعم' : 'Yes') : s(o['in_app']), null),
      if (app.isNotEmpty) (ar ? 'نسخة التطبيق' : 'App', [app['version'], app['model'], app['os_version']].where((e) => e != null).join(' · '), null),
      (ar ? 'الحملة' : 'Campaign', utm.isEmpty ? null : utm.entries.where((e) => e.value != null).map((e) => '${e.key}: ${e.value}').join(' · '), null),
      (ar ? 'جاء من' : 'Referrer', s(o['referrer']), null),
      (ar ? 'صفحة الدخول' : 'Landing', s(o['landing']), null),
      (ar ? 'اللغة' : 'Language', s(o['lang']), null),
      (
        'IP',
        o['ip'] == null ? null : '${Fmt.countryFlag(o['ip_country']?.toString())} ${o['ip']}${o['ip_blocked'] == true ? (ar ? ' (محظور)' : ' (blocked)') : ''}',
        o['ip_blocked'] == true ? Brand.red : null,
      ),
      if (o['other_orders_same_ip'] != null && (o['other_orders_same_ip'] as num? ?? 0) > 0) (ar ? 'طلبات أخرى من نفس IP' : 'Other orders, same IP', '${o['other_orders_same_ip']}', Brand.amber),
      if (visits.isNotEmpty)
        (
          ar ? 'الزيارات' : 'Visits',
          [
            if (visits['count'] != null) ar ? '${visits['count']} زيارة' : '${visits['count']} visits',
            if (visits['pages'] != null) ar ? '${visits['pages']} صفحة' : '${visits['pages']} pages',
            if (visits['minutes'] != null) ar ? '${visits['minutes']} دقيقة' : '${visits['minutes']} min',
            if (visits['first_at'] != null) '${ar ? 'أول زيارة' : 'first'} ${Fmt.date(visits['first_at'], ar: ar)}',
          ].join(' · '),
          null,
        ),
      if (o['bot'] == true) (ar ? 'تنبيه' : 'Warning', ar ? 'متصفح آلي' : 'Automated browser', Brand.red),
    ];
    return SectionCard(
      title: ar ? 'مصدر الطلب وجهاز العميل' : 'Order source & device',
      icon: platformIcon(o['platform']?.toString()),
      child: Column(
        children: [
          for (final r in rows)
            if (r.$2 != null && r.$2!.isNotEmpty) KV(r.$1, r.$2!, valueColor: r.$3),
        ],
      ),
    );
  }
}
