import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/sync.dart';
import '../widgets/common.dart';
import 'reviews_screen.dart';
import 'settings/activity_screen.dart';
import 'settings/backups_screen.dart';
import 'settings/customer_push_screen.dart';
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
    Widget tile(IconData icon, String key, Widget page, {bool show = true, int badge = 0, Color? color}) => !show
        ? const SizedBox.shrink()
        : ListTile(
            leading: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: (color ?? Theme.of(context).colorScheme.primary).withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color ?? Theme.of(context).colorScheme.primary, size: 20),
            ),
            title: Text(l.t(key)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badge > 0) Badge(label: Text('$badge')),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
            onTap: () => push(context, page),
          );
    Widget group(String title, List<Widget> children) => Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Text(
                title,
                style: TextStyle(color: Theme.of(context).colorScheme.outline, fontWeight: FontWeight.w600, fontSize: 12.5),
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
    final role = s.role;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('more'))),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 30),
        children: [
          Card(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: CircleAvatar(radius: 26, child: Text((s.admin?['name'] ?? '?').toString().characters.first, style: const TextStyle(fontSize: 22))),
              title: Text((s.admin?['name'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${l.t('role_$role')} · ${s.storeUrl.replaceFirst('https://', '')}'),
            ),
          ),
          group(l.t('management'), [
            tile(Icons.star_rounded, 'reviews', const ReviewsScreen(), badge: sync.pendingReviews, color: const Color(0xFFF59E0B)),
            tile(Icons.campaign_rounded, 'customer_push', const CustomerPushScreen(), show: s.can('app_push_send'), color: const Color(0xFF7C3AED)),
            tile(Icons.insights_rounded, 'activity', const ActivityScreen(), show: s.can('activity_view'), color: const Color(0xFF0891B2)),
          ]),
          group(l.t('settings'), [
            tile(Icons.power_settings_new_rounded, 'store_status', const StoreStatusScreen(), color: const Color(0xFFDC2626)),
            tile(Icons.storefront_rounded, 'store_settings', const StoreSettingsScreen()),
            tile(Icons.local_shipping_rounded, 'shipping', const ShippingScreen()),
            tile(Icons.credit_card_rounded, 'payments', const PaymentsScreen()),
            tile(Icons.alternate_email_rounded, 'mail', const MailScreen()),
            tile(Icons.notifications_active_rounded, 'notifications', const NotificationsScreen()),
            tile(Icons.shield_rounded, 'security', const SecurityScreen()),
          ]),
          group(l.t('system'), [
            tile(Icons.backup_rounded, 'backups', const BackupsScreen(), show: s.can('backups')),
            tile(Icons.system_update_alt_rounded, 'system', const SystemScreen(), show: s.can('system_migrate')),
            ListTile(
              leading: const Icon(Icons.language_rounded),
              title: Text(l.t('language')),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'ar', label: Text('عربي')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {s.locale.languageCode},
                onSelectionChanged: (v) => s.setLocale(v.first),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: Colors.red),
              title: Text(l.t('sign_out'), style: const TextStyle(color: Colors.red)),
              onTap: () async {
                if (await confirm(context, l.t('sign_out_q'), danger: true)) s.logout();
              },
            ),
          ]),
          Center(
            child: Text('ControlAppAdmin v${Session.appVersion}', style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
