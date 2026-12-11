import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n.dart';
import '../../core/push.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';
import 'whatsapp_screen.dart';

/// الإشعارات: إشعارات الآيفون لهذا الجهاز، مفتاح APNs (المالك)، وتنبيهات التاجر والعملاء (واتساب والبريد)
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() async {
    final api = apiOf(context);
    final s = context.read<Session>();
    await context.read<PushService>().loadFromMe(await api.get('auth/me'));
    final out = <String, dynamic>{};
    if (s.can('apns_manage')) out['apns'] = await api.get('apns');
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final push = context.watch<PushService>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('notifications'))),
      body: body(
        (d) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: context.tr('push_title'),
              icon: Icons.phone_iphone_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(push.registered ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: push.registered ? Colors.green : Colors.orange),
                      const SizedBox(width: 8),
                      Expanded(child: Text(push.registered ? context.tr('push_registered') : context.tr('push_not_registered'))),
                    ],
                  ),
                  if (push.permission == 'denied') ...[
                    const SizedBox(height: 8),
                    Text(context.tr('push_denied'), style: const TextStyle(color: Colors.orange)),
                    TextButton(onPressed: () => launchUrl(Uri.parse('app-settings:')), child: Text(ar ? 'فتح الإعدادات' : 'Open Settings')),
                  ] else if (push.permission != 'granted')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: FilledButton.tonalIcon(onPressed: push.requestPermission, icon: const Icon(Icons.notifications_active_outlined), label: Text(context.tr('push_enable'))),
                    ),
                  if (!push.serverReady)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        ar ? 'مفتاح APNs غير مضبوط على السيرفر بعد، فلن تصل الإشعارات حتى يضبطه المالك (بالأسفل).' : 'The server APNs key is not configured yet; the owner can set it below.',
                        style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12.5),
                      ),
                    ),
                  const Divider(height: 24),
                  Text(context.tr('push_events'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  for (final e in PushService.events)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('ev_$e')),
                      value: push.prefs[e] ?? true,
                      onChanged: (v) => run(push.savePrefs({...push.prefs, e: v}).then((m) => {'message': m})),
                    ),
                  const SizedBox(height: 8),
                  BusyButton(tonal: true, label: context.tr('push_test'), icon: Icons.send_rounded, onPressed: () => run(push.test().then((m) => {'message': m}))),
                ],
              ),
            ),
            if (d['apns'] is Map) _ApnsCard(cfg: Map<String, dynamic>.from(d['apns'] as Map), onSaved: reload),
            // رسائل واتساب والبريد (لك وللعملاء) في شاشتها الخاصة
            Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: ListTile(
                key: const Key('open_whatsapp'),
                leading: const IconBox(Icons.chat_rounded, color: Color(0xFF25D366), size: 40),
                title: Text(context.tr('whatsapp_settings')),
                subtitle: Text(ar ? 'ربط واتساب، رسائل العملاء، تنبيهات الطلب الجديد بالبريد وواتساب' : 'WhatsApp setup, customer messages, new-order alerts'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WhatsAppScreen())),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApnsCard extends StatefulWidget {
  const _ApnsCard({required this.cfg, required this.onSaved});

  final Map<String, dynamic> cfg;
  final VoidCallback onSaved;

  @override
  State<_ApnsCard> createState() => _ApnsCardState();
}

class _ApnsCardState extends State<_ApnsCard> {
  late bool enabled = widget.cfg['enabled'] == true;
  late final keyId = TextEditingController(text: (widget.cfg['key_id'] ?? '').toString());
  late final teamId = TextEditingController(text: (widget.cfg['team_id'] ?? '').toString());
  late final bundle = TextEditingController(text: (widget.cfg['bundle_id'] ?? 'com.topadstore.admin').toString());
  final key = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final c = widget.cfg;
    return SectionCard(
      title: context.tr('apns_server'),
      icon: Icons.key_rounded,
      trailing: Icon(c['ready'] == true ? Icons.check_circle_rounded : Icons.pending_outlined, color: c['ready'] == true ? Colors.green : Colors.orange),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ar
                ? 'من Apple Developer ← Certificates, Identifiers & Profiles ← Keys: أنشئ مفتاحاً مع Apple Push Notifications service (APNs) ونزّل ملف .p8، ثم الصق محتواه هنا. الأجهزة المسجّلة: ${c['devices'] ?? 0}'
                : 'Apple Developer → Keys: create a key with APNs, download the .p8 file and paste its content here. Registered devices: ${c['devices'] ?? 0}',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
          ),
          if (c['from_env'] == true) Padding(padding: const EdgeInsets.only(top: 8), child: Text(ar ? 'الإعداد مأخوذ من ملف .env على السيرفر.' : 'Configured from the server .env file.')),
          SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, title: Text(ar ? 'تفعيل إشعارات الآيفون' : 'Enable iPhone push'), value: enabled, onChanged: (v) => setState(() => enabled = v)),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: keyId,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'Key ID'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: teamId,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'Team ID'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: bundle,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'Bundle ID'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: key,
            maxLines: 4,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFamily: 'Menlo', fontSize: 11),
            decoration: InputDecoration(
              labelText: 'AuthKey .p8',
              hintText: '-----BEGIN PRIVATE KEY-----',
              helperText: c['has_key'] == true ? (ar ? 'المفتاح محفوظ (مشفّر). اتركه فارغاً بدون تغيير.' : 'Key saved (encrypted). Leave empty to keep.') : null,
            ),
          ),
          const SizedBox(height: 12),
          BusyButton(
            label: context.tr('save'),
            icon: Icons.check_rounded,
            onPressed: () async {
              final r = await run(
                apiOf(context).put('apns', {
                  'enabled': enabled,
                  'key_id': keyId.text.trim().toUpperCase(),
                  'team_id': teamId.text.trim().toUpperCase(),
                  'bundle_id': bundle.text.trim(),
                  if (key.text.trim().isNotEmpty) 'key': key.text.trim(),
                }),
              );
              if (r != null) {
                key.clear();
                widget.onSaved();
                if (context.mounted) context.read<PushService>().syncToken();
              }
            },
          ),
        ],
      ),
    );
  }
}
