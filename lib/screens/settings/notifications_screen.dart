import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/push.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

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
    try {
      out['notifications'] = await api.get('admin/notifications');
    } on ApiException {
      //
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final push = context.watch<PushService>();
    final s = context.watch<Session>();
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
            if (d['notifications'] is Map) _MerchantCard(data: Map<String, dynamic>.from(d['notifications'] as Map), canEdit: s.can('notifications_manage'), onSaved: reload),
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

class _MerchantCard extends StatefulWidget {
  const _MerchantCard({required this.data, required this.canEdit, required this.onSaved});

  final Map<String, dynamic> data;
  final bool canEdit;
  final VoidCallback onSaved;

  @override
  State<_MerchantCard> createState() => _MerchantCardState();
}

class _MerchantCardState extends State<_MerchantCard> {
  late final Map<String, dynamic> n = Map<String, dynamic>.from(widget.data['notifications'] as Map);
  late final emails = TextEditingController(text: ((n['merchant_emails'] ?? []) as List).join('\n'));
  late final numbers = TextEditingController(text: ((n['merchant_numbers'] ?? []) as List).join('\n'));

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = widget.canEdit;
    Widget sw(String k, String title, [String? sub]) => SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: sub == null ? null : Text(sub),
      value: n[k] == true,
      onChanged: can ? (v) => setState(() => n[k] = v) : null,
    );
    return SectionCard(
      title: context.tr('merchant_alerts'),
      icon: Icons.campaign_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.data['whatsapp_ready'] == true
                ? (ar ? 'واتساب: متصل ✓' : 'WhatsApp: connected ✓')
                : (ar ? 'واتساب: غير مضبوط (يُضبط من لوحة الويب)' : 'WhatsApp: not configured (set up in web dashboard)'),
            style: TextStyle(color: widget.data['whatsapp_ready'] == true ? Colors.green : Colors.orange),
          ),
          sw('whatsapp_enabled', ar ? 'تفعيل واتساب' : 'Enable WhatsApp'),
          const Divider(),
          Text(ar ? 'للتاجر عند طلب جديد' : 'Merchant: new order', style: const TextStyle(fontWeight: FontWeight.w700)),
          sw('merchant_email', ar ? 'بريد إلكتروني' : 'Email'),
          if (n['merchant_email'] == true)
            TextField(
              controller: emails,
              enabled: can,
              maxLines: 3,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: ar ? 'العناوين (سطر لكل بريد، حتى 5)' : 'Addresses (one per line, max 5)'),
            ),
          sw('merchant_whatsapp', ar ? 'واتساب' : 'WhatsApp'),
          if (n['merchant_whatsapp'] == true)
            TextField(
              controller: numbers,
              enabled: can,
              maxLines: 3,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: ar ? 'الأرقام مع رمز الدولة (سطر لكل رقم)' : 'Numbers with country code (one per line)'),
            ),
          sw('merchant_push', ar ? 'إشعار المتصفح (لوحة الويب)' : 'Browser push (web dashboard)'),
          const Divider(),
          Text(ar ? 'للعميل (واتساب)' : 'Customer (WhatsApp)', style: const TextStyle(fontWeight: FontWeight.w700)),
          sw('customer_placed', ar ? 'تأكيد الطلب' : 'Order confirmation'),
          if (n['customer_placed'] == true) sw('customer_invoice', ar ? 'إرسال الفاتورة PDF بعد تأكيد الطلب (Evolution / UltraMsg)' : 'Send invoice PDF after confirmation (Evolution / UltraMsg)'),
          sw('customer_status', ar ? 'تغيير حالة الطلب' : 'Order status updates'),
          if (can)
            BusyButton(
              label: context.tr('save'),
              icon: Icons.check_rounded,
              onPressed: () async {
                List<String> lines(TextEditingController c) => c.text.split(RegExp(r'[\n,]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                final body = Map<String, dynamic>.from(n)
                  ..removeWhere((k, v) => k.startsWith('has_'))
                  ..['merchant_emails'] = lines(emails)
                  ..['merchant_numbers'] = lines(numbers);
                final r = await run(apiOf(context).put('admin/notifications', body));
                if (r != null) widget.onSaved();
              },
            ),
        ],
      ),
    );
  }
}
