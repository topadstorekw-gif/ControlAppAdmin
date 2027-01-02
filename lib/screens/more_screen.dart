import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/sync.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'catalog/brands_screen.dart';
import 'catalog/categories_screen.dart';
import 'catalog/fit_devices_screen.dart';
import 'catalog/pages_screen.dart';
import 'catalog/product_images.dart';
import 'catalog/slider_screen.dart';
import 'settings/delivery_hours_screen.dart';
import 'settings/whatsapp_screen.dart';
import 'marketing/bio_screen.dart';
import 'marketing/coupons_screen.dart';
import 'marketing/seo_screen.dart';
import 'pos/pos_customers_screen.dart';
import 'pos/pos_hub_screen.dart';
import 'pos/sales_screen.dart';
import 'pos/sell_screen.dart';
import 'questions_screen.dart';
import 'returns_screen.dart';
import 'reviews_screen.dart';
import 'settings/activity_screen.dart';
import 'settings/appearance_screen.dart';
import 'settings/backups_screen.dart';
import 'settings/customer_push_screen.dart';
import 'settings/ip_blocks_screen.dart';
import 'settings/mail_screen.dart';
import 'settings/notifications_screen.dart';
import 'settings/payments_screen.dart';
import 'settings/security_screen.dart';
import 'settings/shipping_screen.dart';
import 'settings/store_settings_screen.dart';
import 'settings/store_status_screen.dart';
import 'settings/system_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final sync = context.watch<SyncState>();
    final l = context.l;
    final cs = Theme.of(context).colorScheme;
    var order = 0;
    Widget tile(IconData icon, String key, Widget page, {bool show = true, int badge = 0, Color? color}) => !show
        ? const SizedBox.shrink()
        : ListTile(
            leading: IconBox(icon, color: color ?? (Theme.of(context).brightness == Brightness.dark ? Brand.gold : Brand.navy2), size: 36),
            title: Text(l.t(key)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge > 0) Badge(label: Text('$badge')),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: cs.outline),
              ],
            ),
            onTap: () => push(context, page),
          );
    Widget group(String title, List<Widget> children) => FadeSlideIn(
      index: order++,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 6, 28, 8),
            child: Text(
              title,
              style: TextStyle(color: cs.outline, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: .2),
            ),
          ),
          Card(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: children),
            ),
          ),
        ],
      ),
    );
    final role = s.role;
    final name = (s.admin?['name'] ?? '').toString();
    return Scaffold(
      appBar: AppBar(title: Text(l.t('more'))),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 30),
        children: [
          FadeSlideIn(
            index: order++,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: Brand.header, borderRadius: BorderRadius.circular(22)),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(gradient: Brand.accent, borderRadius: BorderRadius.circular(18)),
                    child: Text(
                      name.isEmpty ? '?' : name.characters.first,
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Brand.navy),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(color: Brand.navy, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text('${l.t('role_$role')} · ${s.storeUrl.replaceFirst('https://', '')}', style: const TextStyle(color: Color(0xFF0F5E66), fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          group(l.t('pos_shop'), [
            tile(Icons.storefront_rounded, 'pos', const PosHubScreen(), color: Brand.teal),
            tile(Icons.point_of_sale_rounded, 'pos_sell', const SellScreen(), color: Brand.green),
            tile(Icons.receipt_long_rounded, 'pos_sales', const SalesScreen(), color: Brand.blue),
            tile(Icons.people_alt_rounded, 'pos_customers', const PosCustomersScreen(), color: Brand.orange),
          ]),
          group(l.t('management'), [
            tile(Icons.star_rounded, 'reviews', const ReviewsScreen(), badge: sync.pendingReviews, color: Brand.orange),
            tile(Icons.forum_rounded, 'questions', const QuestionsScreen(), color: Brand.teal),
            tile(Icons.assignment_return_rounded, 'returns', const ReturnsScreen(), color: Brand.orange),
            tile(Icons.insights_rounded, 'activity', const ActivityScreen(), show: s.can('activity_view'), color: const Color(0xFF0891B2)),
            tile(Icons.history_rounded, 'activity_log', const ActivityLogScreen(), show: s.can('activity_view'), color: Brand.blue),
            tile(Icons.block_rounded, 'ip_blocks', const IpBlocksScreen(), show: s.can('activity_view'), color: Brand.red),
          ]),
          group(l.t('marketing'), [
            tile(Icons.local_offer_rounded, 'coupons', const CouponsScreen(), color: const Color(0xFFE11D48)),
            tile(Icons.campaign_rounded, 'customer_push', const CustomerPushScreen(), show: s.can('app_push_send'), color: const Color(0xFF7C3AED)),
            tile(Icons.link_rounded, 'bio_page', const BioScreen(), color: const Color(0xFFDB2777)),
            tile(Icons.travel_explore_rounded, 'seo', const SeoScreen(), color: Brand.blue),
          ]),
          group(l.t('catalog'), [
            tile(Icons.category_rounded, 'categories', const CategoriesScreen(), color: Brand.green),
            tile(Icons.workspace_premium_rounded, 'brands', const BrandsScreen(), color: Brand.amber),
            tile(Icons.phone_iphone_rounded, 'fit_devices', const FitDevicesScreen(), color: Brand.blue),
            tile(Icons.photo_library_rounded, 'media_library', const MediaLibraryScreen(), color: Brand.sun),
            tile(Icons.view_carousel_rounded, 'home_slider', const SliderScreen(), color: Brand.teal),
            tile(Icons.web_rounded, 'pages_footer', const PagesScreen(), color: Brand.slate),
          ]),
          group(l.t('settings'), [
            tile(Icons.power_settings_new_rounded, 'store_status', const StoreStatusScreen(), color: Brand.red),
            tile(Icons.storefront_rounded, 'store_settings', const StoreSettingsScreen()),
            tile(Icons.local_shipping_rounded, 'shipping', const ShippingScreen()),
            tile(Icons.nightlight_round, 'delivery_hours', const DeliveryHoursScreen(), color: const Color(0xFF6D28D9)),
            tile(Icons.credit_card_rounded, 'payments', const PaymentsScreen()),
            tile(Icons.alternate_email_rounded, 'mail', const MailScreen()),
            tile(Icons.chat_rounded, 'whatsapp_settings', const WhatsAppScreen(), show: s.can('notifications_manage') || s.can('settings_edit'), color: const Color(0xFF25D366)),
            tile(Icons.notifications_active_rounded, 'notifications', const NotificationsScreen()),
            tile(Icons.shield_rounded, 'security', const SecurityScreen()),
          ]),
          group(l.t('system'), [
            tile(Icons.palette_rounded, 'appearance', const AppearanceScreen(), color: Brand.orange),
            tile(Icons.backup_rounded, 'backups', const BackupsScreen(), show: s.can('backups')),
            tile(Icons.system_update_alt_rounded, 'system', const SystemScreen(), show: s.can('system_migrate')),
            ListTile(
              leading: const IconBox(Icons.language_rounded, color: Brand.link, size: 36),
              title: Text(l.t('language')),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'ar', label: Text('عربي')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {s.locale.languageCode},
                onSelectionChanged: (v) => s.setLocale(v.first),
              ),
            ),
            ListTile(
              leading: const IconBox(Icons.logout_rounded, color: Brand.red, size: 36),
              title: Text(l.t('sign_out'), style: const TextStyle(color: Brand.red)),
              onTap: () async {
                if (await confirm(context, l.t('sign_out_q'), danger: true)) s.logout();
              },
            ),
          ]),
          Center(
            child: Text('Topad Admin v${Session.appVersion}', style: TextStyle(color: cs.outline, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
