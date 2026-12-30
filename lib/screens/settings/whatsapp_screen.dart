import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

const _waGreen = Color(0xFF25D366);

/// واتساب والرسائل (مثل لوحة الويب ← الإشعارات):
/// مزوّد واتساب (UltraMsg / Evolution / Meta) وربط الرقم بـ QR، رسالة تجريبية،
/// تنبيهات الطلب الجديد لك (بريد/واتساب) ورسائل واتساب للعميل بنصوصها.
/// GET/PUT admin/notifications — التوكنات لا تُرجع من الخادم: الحقل الفارغ = بدون تغيير.
class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({super.key});

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> with Loader {
  Map<String, dynamic> n = {};
  final t = <String, TextEditingController>{};
  TextEditingController? focused; // آخر نص رسالة ضُغط عليه (لإدراج المتغيرات)

  static const texts = [
    'ultramsg_instance', 'ultramsg_token', //
    'evo_url', 'evo_key', 'evo_instance',
    'meta_phone_id', 'meta_token', 'meta_lang', 'meta_tpl_merchant', 'meta_tpl_placed', 'meta_tpl_status', 'meta_tpl_otp',
    'tpl_merchant', 'tpl_placed', 'tpl_status',
  ];
  static const secrets = {'ultramsg_token', 'meta_token', 'evo_key'};

  final emails = TextEditingController();
  final numbers = TextEditingController();
  final testTo = TextEditingController();

  // Evolution: حالة الربط ورمز QR
  String? evoState;
  String? evoMsg;
  Uint8List? qr;
  String? pairing;
  Timer? poll;

  TextEditingController c(String k) => t.putIfAbsent(k, () => TextEditingController());

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/notifications');
    _fill(r);
    return r;
  }

  void _fill(Map<String, dynamic> r) {
    n = Map<String, dynamic>.from((r['notifications'] ?? {}) as Map);
    for (final k in texts) {
      c(k).text = secrets.contains(k) ? '' : (n[k] ?? '').toString();
    }
    emails.text = ((n['merchant_emails'] ?? const []) as List).join('\n');
    numbers.text = ((n['merchant_numbers'] ?? const []) as List).join('\n');
    if (n['provider'] == 'evolution') _evoStatus();
  }

  @override
  void dispose() {
    poll?.cancel();
    for (final x in [...t.values, emails, numbers, testTo]) {
      x.dispose();
    }
    super.dispose();
  }

  List<String> _lines(TextEditingController c) => c.text.split(RegExp(r'[\n,]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  Map<String, dynamic> _payload() => {
    for (final e in n.entries)
      if (!e.key.startsWith('has_') && !texts.contains(e.key)) e.key: e.value,
    for (final k in texts) k: c(k).text.trim(),
    'merchant_emails': _lines(emails),
    'merchant_numbers': _lines(numbers),
  };

  Future<void> _save() async {
    final r = await runOwner(context, (extra) => apiOf(context).put('admin/notifications', {..._payload(), ...extra}));
    if (r != null && mounted) {
      setState(() => _fill(r));
    }
  }

  Future<void> _evoStatus() async {
    try {
      final r = await apiOf(context).get('admin/notifications/evolution');
      if (!mounted) return;
      setState(() {
        evoState = r['state']?.toString();
        evoMsg = r['message']?.toString();
        if (evoState == 'open') {
          qr = null;
          pairing = null;
          poll?.cancel();
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => evoMsg = e.message);
    }
  }

  Future<void> _evoConnect() async {
    final r = await runOwner(context, (extra) => apiOf(context).post('admin/notifications/evolution/connect', extra), toastOk: false);
    if (r == null || !mounted) return;
    setState(() {
      evoState = r['state']?.toString();
      pairing = r['pairing']?.toString();
      final b = r['qr']?.toString() ?? '';
      qr = b.isEmpty ? null : base64Decode(b.contains(',') ? b.substring(b.indexOf(',') + 1) : b);
    });
    if (evoState == 'open') {
      toast(context.l.isAr ? 'الرقم مربوط بالفعل ✓' : 'Already connected ✓');
      return;
    }
    // يتحقق كل 4 ثوانٍ حتى يُمسح الرمز
    poll?.cancel();
    var tries = 0;
    poll = Timer.periodic(const Duration(seconds: 4), (tm) async {
      if (!mounted || ++tries > 45) return tm.cancel();
      await _evoStatus();
      if (evoState == 'open' && mounted) toast(context.l.isAr ? 'تم ربط رقم واتساب ✓' : 'WhatsApp connected ✓');
    });
  }

  Future<void> _evoLogout() async {
    final ar = context.l.isAr;
    if (!await confirm(context, ar ? 'فصل رقم واتساب عن المتجر؟ لن تُرسل الرسائل حتى تربطه من جديد.' : 'Disconnect WhatsApp number?', danger: true)) return;
    if (!mounted) return;
    final r = await runOwner(context, (extra) => apiOf(context).post('admin/notifications/evolution/logout', extra));
    if (r != null && mounted) setState(() => evoState = r['state']?.toString() ?? 'close');
  }

  void _insert(String v) {
    final f = focused;
    if (f == null) {
      toast(context.l.isAr ? 'اضغط داخل نص الرسالة أولاً' : 'Tap inside a message first');
      return;
    }
    final sel = f.selection;
    final at = sel.isValid ? sel.start : f.text.length;
    final end = sel.isValid ? sel.end : f.text.length;
    f.value = TextEditingValue(
      text: f.text.replaceRange(at, end, v),
      selection: TextSelection.collapsed(offset: at + v.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final can = s.can('notifications_manage');
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('whatsapp_settings'))),
      bottomNavigationBar: !can || data == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: BusyButton(key: const Key('save_wa'), label: ar ? 'حفظ إعدادات الإشعارات' : 'Save', icon: Icons.check_rounded, onPressed: _save),
              ),
            ),
      body: body((d) {
        final provider = (n['provider'] ?? 'ultramsg').toString();
        final meta = provider == 'meta';
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [_status(d, ar), _providerCard(provider, can, ar), if (can) _testCard(ar), _merchantCard(meta, can, ar), _customerCard(meta, can, ar), if (!meta) _varsCard(ar)],
        );
      }),
    );
  }

  Widget _sw(String k, String title, bool can, {String? sub, Key? key}) => SwitchListTile.adaptive(
    key: key ?? Key('wa_$k'),
    contentPadding: EdgeInsets.zero,
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: sub == null ? null : Text(sub),
    value: n[k] == true,
    onChanged: can ? (v) => setState(() => n[k] = v) : null,
  );

  Widget _field(String k, String label, bool can, {String? hint, String? helper, bool ltr = true, bool secret = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: Key('wa_f_$k'),
      controller: c(k),
      enabled: can,
      obscureText: secret,
      autocorrect: false,
      textDirection: ltr ? TextDirection.ltr : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: secret && n['has_$k'] == true ? (context.l.isAr ? 'محفوظ (مشفّر) — اتركه فارغاً بدون تغيير' : 'Saved (encrypted) — leave empty to keep') : helper,
        helperMaxLines: 2,
      ),
    ),
  );

  Widget _template(String k, String label, bool can) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    child: Focus(
      onFocusChange: (f) {
        if (f) focused = c(k);
      },
      child: TextField(
        key: Key('wa_f_$k'),
        controller: c(k),
        enabled: can,
        minLines: 4,
        maxLines: 10,
        maxLength: 1500,
        decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
      ),
    ),
  );

  Widget _status(Map<String, dynamic> d, bool ar) {
    final ready = d['whatsapp_ready'] == true;
    final on = n['whatsapp_enabled'] == true;
    final ok = ready && on;
    return FadeSlideIn(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: ok ? const [Color(0xFF25D366), Color(0xFF128C7E)] : const [Color(0xFFFFB547), Color(0xFFD9730D)]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: (ok ? _waGreen : Brand.sun).withValues(alpha: .3), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .22), shape: BoxShape.circle),
              child: Icon(ok ? Icons.mark_chat_read_rounded : Icons.chat_bubble_outline_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ok ? (ar ? 'واتساب يعمل ✓' : 'WhatsApp is on ✓') : (ar ? 'واتساب غير مفعّل' : 'WhatsApp is off'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  Text(
                    ok
                        ? (ar ? 'الرسائل تُرسل للعملاء ولك حسب الإعدادات بالأسفل' : 'Messages are sent as configured below')
                        : !ready
                        ? (ar ? 'اختر المزوّد وأكمل بياناته ثم فعّله' : 'Choose a provider and complete its details')
                        : (ar ? 'البيانات مكتملة — شغّل «تفعيل رسائل واتساب»' : 'Turn on “Enable WhatsApp”'),
                    style: TextStyle(color: Colors.white.withValues(alpha: .92), fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _providerCard(String provider, bool can, bool ar) {
    final opts = {
      'ultramsg': (ar ? 'UltraMsg' : 'UltraMsg', ar ? 'الأسهل: تربط الرقم بمسح QR من موقعهم، والرسائل نصية تكتبها أنت.' : 'Easiest: scan QR on their site.'),
      'evolution': (ar ? 'Evolution API' : 'Evolution API', ar ? 'مجاني على سيرفرك: تربط رقم المتجر بمسح QR من هنا مباشرة.' : 'Free on your server: scan QR right here.'),
      'meta': (ar ? 'Meta الرسمي' : 'Meta (official)', ar ? 'رسمي وموثوق، لكن رسائل العملاء تحتاج قوالب معتمدة من Meta.' : 'Official; customer messages need approved templates.'),
    };
    return SectionCard(
      title: ar ? 'ربط واتساب' : 'WhatsApp connection',
      icon: Icons.link_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sw('whatsapp_enabled', ar ? 'تفعيل رسائل واتساب' : 'Enable WhatsApp messages', can),
          const SizedBox(height: 6),
          for (final e in opts.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                onTap: can
                    ? () => setState(() {
                        n['provider'] = e.key;
                        if (e.key == 'evolution') _evoStatus();
                      })
                    : null,
                child: AnimatedContainer(
                  key: Key('provider_${e.key}'),
                  duration: const Duration(milliseconds: 220),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: provider == e.key ? _waGreen.withValues(alpha: .09) : null,
                    border: Border.all(color: provider == e.key ? _waGreen : Theme.of(context).colorScheme.outlineVariant, width: provider == e.key ? 1.6 : 1),
                  ),
                  child: Row(
                    children: [
                      Icon(provider == e.key ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: provider == e.key ? _waGreen : Theme.of(context).colorScheme.outline),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.value.$1, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(e.value.$2, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 6),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: switch (provider) {
              'evolution' => Column(
                key: const ValueKey('evo'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field('evo_url', ar ? 'رابط Evolution API' : 'Evolution API URL', can, hint: 'http://127.0.0.1:8080', helper: ar ? 'إذا كان على نفس سيرفر المتجر اكتب http://127.0.0.1:8080' : null),
                  _field('evo_key', ar ? 'المفتاح (API Key)' : 'API Key', can, secret: true),
                  _field('evo_instance', ar ? 'اسم الربط (اختياري)' : 'Instance name (optional)', can, hint: 'topad'),
                  _evoBox(can, ar),
                ],
              ),
              'meta' => Column(
                key: const ValueKey('meta'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field('meta_phone_id', 'Phone Number ID', can),
                  _field('meta_token', 'Access Token', can, secret: true),
                  _field('meta_lang', ar ? 'لغة القوالب' : 'Template language', can, hint: 'ar'),
                  Text(
                    ar ? 'أنشئ القوالب في Meta (فئة Utility) بالمتغيرات بهذا الترتيب، واكتب أسماءها:' : 'Create these templates in Meta and enter their names:',
                    style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
                  ),
                  const SizedBox(height: 10),
                  _field(
                    'meta_tpl_merchant',
                    ar ? 'قالب «طلب جديد» (لك)' : '“New order” (you)',
                    can,
                    hint: 'new_order_alert',
                    helper: '{{1}} رقم الطلب · {{2}} العميل · {{3}} الجوال · {{4}} الإجمالي · {{5}} الرابط',
                  ),
                  _field(
                    'meta_tpl_placed',
                    ar ? 'قالب «تأكيد الطلب» (للعميل)' : '“Order confirmation”',
                    can,
                    hint: 'order_confirmation',
                    helper: '{{1}} الاسم · {{2}} رقم الطلب · {{3}} الإجمالي · {{4}} الرابط',
                  ),
                  _field(
                    'meta_tpl_status',
                    ar ? 'قالب «تحديث الحالة» (للعميل)' : '“Status update”',
                    can,
                    hint: 'order_status_update',
                    helper: '{{1}} الاسم · {{2}} رقم الطلب · {{3}} الحالة · {{4}} الرابط',
                  ),
                  _field(
                    'meta_tpl_otp',
                    ar ? 'قالب «رمز استعادة كلمة المرور» (اختياري)' : '“Password code” (optional)',
                    can,
                    hint: 'password_reset_code',
                    helper: ar ? 'فئة Authentication · {{1}} الرمز' : null,
                  ),
                ],
              ),
              _ => Column(
                key: const ValueKey('ultra'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field('ultramsg_instance', 'Instance ID', can, hint: 'instance12345'),
                  _field('ultramsg_token', 'Token', can, secret: true),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }

  Widget _evoBox(bool can, bool ar) {
    final cs = Theme.of(context).colorScheme;
    final (label, color) = switch (evoState) {
      'open' => (ar ? 'مربوط ✓' : 'Connected ✓', _waGreen),
      'connecting' => (ar ? 'بانتظار المسح…' : 'Waiting for scan…', Brand.sun),
      'unset' => (ar ? 'احفظ الرابط والمفتاح أولاً' : 'Save URL and key first', cs.outline),
      'error' => (evoMsg ?? (ar ? 'خطأ في الاتصال' : 'Connection error'), Brand.red),
      null => ('—', cs.outline),
      _ => (ar ? 'غير مربوط' : 'Not connected', Brand.red),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  key: const Key('evo_state'),
                  TextSpan(
                    children: [
                      TextSpan(
                        text: ar ? 'رقم واتساب المتجر: ' : 'Store number: ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: label,
                        style: TextStyle(color: color, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(tooltip: ar ? 'تحديث' : 'Refresh', onPressed: _evoStatus, icon: const Icon(Icons.refresh_rounded)),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            child: qr == null
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: Image.memory(qr!, width: 220, height: 220, gaplessPlayback: true),
                      ),
                      if ((pairing ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SelectableText('${ar ? 'أو رمز الربط: ' : 'Or code: '}$pairing', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        ar
                            ? 'امسح الرمز من جوال آخر أو اطبعه: واتساب على جوال المتجر ← الإعدادات ← الأجهزة المرتبطة ← ربط جهاز. (الرمز يتجدد — اضغط «ربط» مرة أخرى إن انتهى)'
                            : 'WhatsApp on the store phone → Settings → Linked devices → Link a device.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: cs.outline),
                      ),
                    ],
                  ),
          ),
          if (can) ...[
            const SizedBox(height: 10),
            BusyButton(
              key: const Key('evo_connect'),
              tonal: evoState == 'open',
              label: evoState == 'open' ? (ar ? 'إعادة الربط' : 'Reconnect') : (ar ? 'ربط رقم واتساب (QR)' : 'Connect number (QR)'),
              icon: Icons.qr_code_2_rounded,
              onPressed: _evoConnect,
            ),
            if (evoState == 'open')
              TextButton.icon(
                key: const Key('evo_logout'),
                style: TextButton.styleFrom(foregroundColor: Brand.red),
                onPressed: _evoLogout,
                icon: const Icon(Icons.link_off_rounded),
                label: Text(ar ? 'فصل الرقم عن المتجر' : 'Disconnect number'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _testCard(bool ar) => SectionCard(
    title: ar ? 'إرسال رسالة تجريبية' : 'Send a test message',
    icon: Icons.send_rounded,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ar ? 'احفظ الإعدادات أولاً، ثم جرّب إرسال رسالة «طلب جديد» تجريبية لأي رقم.' : 'Save first, then send a sample “new order” message.',
          style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('wa_test_to'),
          controller: testTo,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: ar ? 'رقم واتساب مع رمز الدولة' : 'WhatsApp number with country code', hintText: '+96551234567', prefixIcon: const Icon(Icons.phone_rounded)),
        ),
        const SizedBox(height: 10),
        BusyButton(
          key: const Key('wa_test'),
          tonal: true,
          label: ar ? 'إرسال' : 'Send',
          icon: Icons.send_rounded,
          onPressed: () async {
            await run(apiOf(context).post('admin/notifications/test-whatsapp', {'to': testTo.text.trim()}));
          },
        ),
      ],
    ),
  );

  Widget _merchantCard(bool meta, bool can, bool ar) => SectionCard(
    title: ar ? 'لك عند كل طلب جديد' : 'For you: new orders',
    icon: Icons.storefront_rounded,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sw('merchant_email', ar ? '📧 بريد إلكتروني' : '📧 Email', can, sub: ar ? 'كل تفاصيل الطلب: العميل، العنوان، المنتجات والمخزون، الدفع' : 'Full order details'),
        if (n['merchant_email'] == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              key: const Key('wa_emails'),
              controller: emails,
              enabled: can,
              maxLines: 3,
              textDirection: TextDirection.ltr,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: ar ? 'العناوين (عنوان في كل سطر، حتى 5)' : 'Addresses (one per line, max 5)'),
            ),
          ),
        _sw('merchant_whatsapp', ar ? '🛒 واتساب' : '🛒 WhatsApp', can, sub: ar ? 'ملخص الطلب مع رابط فتحه في لوحة التحكم' : 'Order summary with dashboard link'),
        if (n['merchant_whatsapp'] == true) ...[
          TextField(
            key: const Key('wa_numbers'),
            controller: numbers,
            enabled: can,
            maxLines: 3,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: ar ? 'الأرقام مع رمز الدولة (رقم في كل سطر، حتى 5)' : 'Numbers with country code (max 5)', hintText: '+96551234567'),
          ),
          const SizedBox(height: 8),
          if (!meta) _template('tpl_merchant', ar ? 'نص الرسالة' : 'Message text', can),
        ],
        _sw('merchant_push', ar ? '🔔 إشعار المتصفح (لوحة الويب)' : '🔔 Browser push (web dashboard)', can),
      ],
    ),
  );

  Widget _customerCard(bool meta, bool can, bool ar) => SectionCard(
    title: ar ? 'واتساب للعميل' : 'WhatsApp to customers',
    icon: Icons.person_rounded,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sw('customer_placed', ar ? 'تأكيد الطلب' : 'Order confirmation', can, sub: ar ? 'يصل للعميل بعد الطلب مباشرة مع رابط الطلب والفاتورة' : 'Right after ordering'),
        if (n['customer_placed'] == true) ...[
          _sw(
            'customer_invoice',
            ar ? 'إرسال الفاتورة PDF بعد رسالة التأكيد' : 'Send invoice PDF after confirmation',
            can,
            sub: meta ? (ar ? 'لا يعمل مع Meta — فقط Evolution و UltraMsg' : 'Not with Meta') : (ar ? 'يصل للعميل ملف الفاتورة على واتساب' : 'Invoice file on WhatsApp'),
          ),
          if (!meta) _template('tpl_placed', ar ? 'نص رسالة تأكيد الطلب' : 'Confirmation text', can),
        ],
        const Divider(height: 20),
        _sw('customer_status', ar ? 'تحديث حالة الطلب' : 'Status updates', can, sub: ar ? 'يصل عند تغيير الحالة إذا اخترت «إشعار العميل»' : 'When you change status with “notify”'),
        if (n['customer_status'] == true && !meta) _template('tpl_status', ar ? 'نص رسالة تحديث الحالة' : 'Status update text', can),
      ],
    ),
  );

  Widget _varsCard(bool ar) {
    final vars = {
      '{name}': ar ? 'الاسم الأول' : 'First name',
      '{full_name}': ar ? 'الاسم الكامل' : 'Full name',
      '{number}': ar ? 'رقم الطلب' : 'Order no.',
      '{total}': ar ? 'الإجمالي' : 'Total',
      '{payment}': ar ? 'الدفع' : 'Payment',
      '{status}': ar ? 'الحالة' : 'Status',
      '{note}': ar ? 'رسالتك' : 'Your note',
      '{eta}': ar ? 'التوصيل المتوقع' : 'ETA',
      '{tracking}': ar ? 'الشحن والتتبع' : 'Tracking',
      '{link}': ar ? 'رابط الطلب' : 'Order link',
      '{items}': ar ? 'المنتجات' : 'Items',
      '{phone}': ar ? 'الجوال' : 'Phone',
      '{country}': ar ? 'الدولة' : 'Country',
      '{store}': ar ? 'اسم المتجر' : 'Store',
      '{admin_link}': ar ? 'رابط اللوحة' : 'Admin link',
    };
    return SectionCard(
      title: ar ? 'المتغيرات' : 'Variables',
      icon: Icons.data_object_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ar ? 'اضغط داخل نص أي رسالة ثم اضغط متغيراً لإضافته في مكان المؤشر:' : 'Tap inside a message, then tap a variable to insert it:',
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in vars.entries)
                ActionChip(
                  key: Key('var_${e.key}'),
                  label: Text('${e.value}  ${e.key}', textDirection: TextDirection.rtl, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _insert(e.key),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
