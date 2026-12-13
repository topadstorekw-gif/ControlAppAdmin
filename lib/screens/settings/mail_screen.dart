import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';
import 'store_settings_screen.dart';

/// البريد الصادر (SMTP) ورسالة تجريبية
class MailScreen extends StatefulWidget {
  const MailScreen({super.key});

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> with Loader {
  final f = <String, TextEditingController>{};
  String enc = 'tls';
  bool hasPassword = false;
  final testTo = TextEditingController();

  @override
  Future<Map<String, dynamic>> fetch() async {
    final me = (context.read<Session>().admin?['email'] ?? '').toString();
    final r = await apiOf(context).get('admin/settings');
    final m = Map<String, dynamic>.from((r['mail'] ?? {}) as Map);
    for (final k in ['host', 'port', 'username', 'password', 'from_address', 'from_name']) {
      f.putIfAbsent(k, () => TextEditingController()).text = k == 'password' ? '' : (m[k] ?? '').toString();
    }
    enc = (m['encryption'] ?? 'tls').toString();
    hasPassword = m['has_password'] == true;
    if (testTo.text.isEmpty) testTo.text = me;
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    Widget field(String k, String label, {TextInputType? kb, bool obscure = false, String? helper}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: f[k],
        enabled: can,
        keyboardType: kb,
        inputFormatters: numFmt(kb),
        obscureText: obscure,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label, helperText: helper),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('mail'))),
      body: body(
        (d) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: 'SMTP',
              icon: Icons.dns_outlined,
              child: Column(
                children: [
                  field('host', ar ? 'الخادم (مثل smtp.gmail.com)' : 'Host (e.g. smtp.gmail.com)'),
                  Row(
                    children: [
                      Expanded(child: field('port', ar ? 'المنفذ' : 'Port', kb: TextInputType.number)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: enc,
                            decoration: InputDecoration(labelText: ar ? 'التشفير' : 'Encryption'),
                            items: const [
                              DropdownMenuItem(value: 'tls', child: Text('TLS')),
                              DropdownMenuItem(value: 'ssl', child: Text('SSL')),
                              DropdownMenuItem(value: 'none', child: Text('—')),
                            ],
                            onChanged: can ? (v) => setState(() => enc = v ?? 'tls') : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  field('username', ar ? 'اسم المستخدم' : 'Username'),
                  field('password', ar ? 'كلمة المرور' : 'Password', obscure: true, helper: hasPassword ? (ar ? 'محفوظة — اتركها فارغة بدون تغيير' : 'Saved — leave empty to keep') : null),
                  field('from_address', ar ? 'بريد المرسل' : 'From address', kb: TextInputType.emailAddress),
                  field('from_name', ar ? 'اسم المرسل' : 'From name'),
                  if (can)
                    BusyButton(
                      label: context.tr('save'),
                      icon: Icons.check_rounded,
                      onPressed: () async {
                        final r = await saveSettings(context, d, {
                          'mail': {
                            'host': f['host']!.text.trim(),
                            'port': int.tryParse(f['port']!.text.trim()) ?? 587,
                            'encryption': enc,
                            'username': f['username']!.text.trim(),
                            'password': f['password']!.text,
                            'from_address': f['from_address']!.text.trim(),
                            'from_name': f['from_name']!.text.trim(),
                          },
                        });
                        if (r != null) reload();
                      },
                    ),
                ],
              ),
            ),
            if (can)
              SectionCard(
                title: ar ? 'رسالة تجريبية' : 'Test email',
                icon: Icons.outgoing_mail,
                child: Column(
                  children: [
                    TextField(
                      controller: testTo,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(labelText: context.tr('email')),
                    ),
                    const SizedBox(height: 12),
                    BusyButton(
                      tonal: true,
                      label: ar ? 'إرسال رسالة تجريبية' : 'Send test email',
                      icon: Icons.send_rounded,
                      onPressed: () async => run(apiOf(context).post('admin/settings/test-mail', {'to': testTo.text.trim()})),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
