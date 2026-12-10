import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController url;
  late final TextEditingController gate;
  final login = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  bool obscure = true;
  bool advanced = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final s = context.read<Session>();
    url = TextEditingController(text: s.storeUrl);
    gate = TextEditingController(text: s.gate);
    advanced = s.gate.isNotEmpty || s.storeUrl != Session.defaultStore;
    error = s.sessionExpiredMessage;
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    final s = context.read<Session>();
    try {
      final pending = await s.login(url: url.text, gate: gate.text, login: login.text, password: password.text);
      if (pending != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => VerifyScreen(pending: pending['pending'] as String, emailHint: pending['email_hint']?.toString() ?? ''),
          ),
        );
      }
    } on ApiException catch (e) {
      setState(() => error = e.code == 'gate' ? '${e.message}\n${context.tr('gate_hint')}' : e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        actions: [TextButton(onPressed: () => s.setLocale(s.locale.languageCode == 'ar' ? 'en' : 'ar'), child: Text(s.locale.languageCode == 'ar' ? 'English' : 'العربية'))],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: .6, end: 1),
                          duration: const Duration(milliseconds: 700),
                          curve: Curves.easeOutBack,
                          builder: (_, v, child) => Transform.scale(scale: v, child: child),
                          child: Container(
                            width: 92,
                            height: 92,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              gradient: Brand.header,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [BoxShadow(color: Brand.navy.withValues(alpha: .3), blurRadius: 24, offset: const Offset(0, 10))],
                            ),
                            child: ShaderMask(
                              shaderCallback: (r) => Brand.accent.createShader(r),
                              child: const Icon(Icons.storefront_rounded, size: 50, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        context.tr('app_name'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: login,
                        key: const Key('login'),
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        decoration: InputDecoration(labelText: context.tr('login'), prefixIcon: const Icon(Icons.person_outline_rounded)),
                        validator: (v) => (v ?? '').trim().isEmpty ? context.tr('login') : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: password,
                        key: const Key('password'),
                        obscureText: obscure,
                        autofillHints: const [AutofillHints.password],
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: context.tr('password'),
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(icon: Icon(obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded), onPressed: () => setState(() => obscure = !obscure)),
                        ),
                        validator: (v) => (v ?? '').isEmpty ? context.tr('password') : null,
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => setState(() => advanced = !advanced),
                          icon: Icon(advanced ? Icons.expand_less_rounded : Icons.tune_rounded, size: 18),
                          label: Text('${context.tr('store_url')} · ${context.tr('gate').split('(').first.trim()}'),
                        ),
                      ),
                      if (advanced) ...[
                        TextFormField(
                          controller: url,
                          key: const Key('url'),
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: context.tr('store_url'), prefixIcon: const Icon(Icons.link_rounded)),
                          validator: (v) => ApiClient.isSecure(ApiClient.normalizeBase(v ?? '')) ? null : 'https://',
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: gate,
                          autocorrect: false,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(labelText: context.tr('gate'), helperText: context.tr('gate_hint'), prefixIcon: const Icon(Icons.vpn_key_outlined)),
                        ),
                      ],
                      if (error != null) ...[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            error!,
                            key: const Key('login_error'),
                            style: TextStyle(color: cs.onErrorContainer),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        key: const Key('sign_in'),
                        onPressed: busy ? null : _submit,
                        child: busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(context.tr('sign_in')),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.verified_user_outlined, size: 16, color: cs.outline),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              context.tr('secure_note'),
                              style: TextStyle(color: cs.outline, fontSize: 12),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key, required this.pending, required this.emailHint});

  final String pending;
  final String emailHint;

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final code = TextEditingController();
  bool busy = false;
  String? error;
  String? info;

  Future<void> _verify() async {
    if (code.text.replaceAll(RegExp(r'\D'), '').length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await context.read<Session>().verify(widget.pending, code.text.replaceAll(RegExp(r'\D'), ''));
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      setState(() => error = e.message);
      if (e.code == 'expired' && mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('verify_title'))),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(Icons.mark_email_read_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 16),
          Text('${context.tr('verify_body')}\n${widget.emailHint}', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 24),
          TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            maxLength: 6,
            style: const TextStyle(fontSize: 30, letterSpacing: 12, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(counterText: '', hintText: '••••••'),
            onChanged: (v) {
              if (v.length == 6) _verify();
            },
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (info != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(info!, textAlign: TextAlign.center),
            ),
          const SizedBox(height: 20),
          FilledButton(onPressed: busy ? null : _verify, child: busy ? const CircularProgressIndicator.adaptive() : Text(context.tr('verify'))),
          TextButton(
            onPressed: () async {
              try {
                await context.read<Session>().resend(widget.pending);
                setState(() => info = context.tr('code_sent'));
              } on ApiException catch (e) {
                setState(() => error = e.message);
              }
            },
            child: Text(context.tr('resend')),
          ),
        ],
      ),
    ),
  );
}
