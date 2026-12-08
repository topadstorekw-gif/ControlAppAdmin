import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

/// الأمان: بيانات الحساب وكلمة المرور، رابط الدخول السري (المالك)، الأجهزة الموثوقة، أجهزة التطبيق
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() async {
    final api = apiOf(context);
    final owner = context.read<Session>().can('security_manage');
    final res = await Future.wait([api.get('sessions'), api.get('admin/devices'), if (owner) api.get('admin/security')]);
    return {'sessions': res[0]['sessions'], 'devices': res[1], if (owner) 'gate': res[2]};
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('security'))),
      body: body((d) {
        final sessions = ((d['sessions'] ?? []) as List).cast<Map>();
        final devices = ((d['devices']?['devices'] ?? []) as List).cast<Map>();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: context.tr('account'),
              icon: Icons.person_outline,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: ListTile(
                title: Text((s.admin?['name'] ?? '').toString()),
                subtitle: Text('${s.admin?['username'] ?? ''} · ${s.admin?['email'] ?? ''}'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => push(context, const _AccountScreen()),
              ),
            ),
            if (d['gate'] is Map) _GateCard(gate: Map<String, dynamic>.from(d['gate'] as Map), onSaved: reload),
            SectionCard(
              title: ar ? 'أجهزة التطبيق المسجّلة' : 'App sessions',
              icon: Icons.phone_iphone_rounded,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: Column(
                children: [
                  for (final x in sessions)
                    ListTile(
                      leading: Icon(x['push'] == true ? Icons.notifications_active_outlined : Icons.phone_iphone_rounded),
                      title: Text('${x['name']}${x['current'] == true ? (ar ? ' (هذا الجهاز)' : ' (this device)') : ''}'),
                      subtitle: Text('${x['ip'] ?? ''} · ${Fmt.ago(x['last_used_at'], ar: ar)}'),
                      trailing: x['current'] == true
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.logout_rounded, color: Colors.red),
                              onPressed: () async {
                                if (await confirm(context, ar ? 'تسجيل خروج هذا الجهاز؟' : 'Sign out this device?', danger: true) && context.mounted) {
                                  if (await run(apiOf(context).delete('sessions/${x['id']}')) != null) reload();
                                }
                              },
                            ),
                    ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'الأجهزة الموثوقة (بدون رمز تحقق)' : 'Trusted devices (no code needed)',
              icon: Icons.devices_rounded,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: Column(
                children: [
                  if (d['devices']?['enabled'] == false)
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(ar ? 'رمز التحقق عند الدخول متوقف من إعدادات السيرفر.' : 'Login verification is disabled on the server.')),
                  if (devices.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('empty'))),
                  for (final x in devices)
                    ListTile(
                      title: Text(x['name'].toString()),
                      subtitle: Text('${x['ip'] ?? ''} · ${Fmt.ago(x['last_used_at'], ar: ar)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          if (await run(apiOf(context).delete('admin/devices/${x['id']}')) != null) reload();
                        },
                      ),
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

class _GateCard extends StatefulWidget {
  const _GateCard({required this.gate, required this.onSaved});

  final Map<String, dynamic> gate;
  final VoidCallback onSaved;

  @override
  State<_GateCard> createState() => _GateCardState();
}

class _GateCardState extends State<_GateCard> {
  late bool secret = widget.gate['secret'] == true;
  late final path = TextEditingController(text: widget.gate['secret'] == true ? widget.gate['path'].toString() : widget.gate['suggest'].toString());
  final pass = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return SectionCard(
      title: ar ? 'رابط دخول لوحة التحكم' : 'Dashboard login link',
      icon: Icons.vpn_key_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  widget.gate['url'].toString(),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: widget.gate['url'].toString()));
                  toast(ar ? 'تم النسخ' : 'Copied');
                },
              ),
            ],
          ),
          if (widget.gate['from_env'] == true)
            Text(ar ? 'الرابط محدد من ملف .env على السيرفر.' : 'Set from the server .env file.')
          else ...[
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(ar ? 'رابط سري بدلاً من /admin' : 'Secret link instead of /admin'),
              value: secret,
              onChanged: (v) => setState(() => secret = v),
            ),
            if (secret)
              TextField(
                controller: path,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(prefixText: '/'),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: pass,
              obscureText: true,
              decoration: InputDecoration(labelText: ar ? 'كلمة المرور الحالية للتأكيد' : 'Current password'),
            ),
            const SizedBox(height: 10),
            BusyButton(
              label: context.tr('save'),
              icon: Icons.check_rounded,
              onPressed: () async {
                final r = await run(apiOf(context).put('admin/security', {'current_password': pass.text, 'mode': secret ? 'secret' : 'default', 'path': path.text.trim()}));
                if (r != null && context.mounted) {
                  final s = context.read<Session>();
                  s.gate = secret ? (r['path'] ?? '').toString() : '';
                  await s.storage.write('gate', s.gate);
                  widget.onSaved();
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountScreen extends StatefulWidget {
  const _AccountScreen();

  @override
  State<_AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<_AccountScreen> {
  late final Session s = context.read<Session>();
  late final name = TextEditingController(text: (s.admin?['name'] ?? '').toString());
  late final username = TextEditingController(text: (s.admin?['username'] ?? '').toString());
  late final email = TextEditingController(text: (s.admin?['email'] ?? '').toString());
  final current = TextEditingController();
  final pw = TextEditingController();
  final pw2 = TextEditingController();
  String? error;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    Widget field(TextEditingController c, String label, {bool obscure = false, TextDirection? dir}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: obscure,
        textDirection: dir,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('account'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          field(name, ar ? 'الاسم' : 'Name'),
          field(username, ar ? 'اسم المستخدم' : 'Username', dir: TextDirection.ltr),
          field(email, context.tr('email'), dir: TextDirection.ltr),
          const Divider(height: 30),
          field(pw, ar ? 'كلمة مرور جديدة (اختياري)' : 'New password (optional)', obscure: true),
          field(pw2, ar ? 'تأكيد كلمة المرور الجديدة' : 'Confirm new password', obscure: true),
          const Divider(height: 30),
          field(current, ar ? 'كلمة المرور الحالية *' : 'Current password *', obscure: true),
          Text(
            ar ? 'عند تغيير كلمة المرور يتم تسجيل خروج أجهزة التطبيق الأخرى.' : 'Changing the password signs out other app devices.',
            style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          BusyButton(
            label: context.tr('save'),
            icon: Icons.check_rounded,
            onPressed: () async {
              try {
                final r = await apiOf(context).put('admin/account', {
                  'current_password': current.text,
                  'name': name.text.trim(),
                  'username': username.text.trim(),
                  'email': email.text.trim(),
                  if (pw.text.isNotEmpty) 'password': pw.text,
                  if (pw.text.isNotEmpty) 'password_confirmation': pw2.text,
                });
                toast(r['message']?.toString() ?? '');
                await s.refreshMe();
                if (context.mounted) Navigator.pop(context);
              } on ApiException catch (e) {
                setState(() => error = e.message);
              }
            },
          ),
        ],
      ),
    );
  }
}
