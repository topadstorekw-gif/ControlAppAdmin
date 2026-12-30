import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

/// الخادم يطلب بيانات المتجر وحسابات العملاء مع كل حفظ للإعدادات
Future<Map<String, dynamic>?> saveSettings(BuildContext context, Map<String, dynamic> current, Map<String, dynamic> changes) => runOwner(
  context,
  (extra) => apiOf(context).put('admin/settings', {
    'store': {
      for (final k in ['name_ar', 'name_en', 'email', 'phone']) k: current['store']?[k],
    },
    'customer_accounts': current['customer_accounts'],
    ...changes,
    ...extra,
  }),
);

class StoreSettingsScreen extends StatefulWidget {
  const StoreSettingsScreen({super.key});

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> with Loader {
  final f = <String, TextEditingController>{};
  Map<String, dynamic> acc = {};
  Map<String, dynamic> features = {};

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/settings');
    for (final k in ['name_ar', 'name_en', 'email', 'phone']) {
      f.putIfAbsent(k, () => TextEditingController()).text = (r['store']?[k] ?? '').toString();
    }
    acc = Map<String, dynamic>.from((r['customer_accounts'] ?? {}) as Map);
    features = Map<String, dynamic>.from((r['features'] ?? {}) as Map);
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    Widget field(String k, String label, {TextInputType? kb, TextDirection? dir}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: f[k],
        enabled: can,
        keyboardType: kb,
        inputFormatters: numFmt(kb),
        textDirection: dir,
        decoration: InputDecoration(labelText: label),
      ),
    );
    Widget sw(Map<String, dynamic> m, String k, String title, [String? sub]) => SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: sub == null ? null : Text(sub),
      value: m[k] != false,
      onChanged: can ? (v) => setState(() => m[k] = v) : null,
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('store_settings'))),
      body: body(
        (d) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            if (!can) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(context.tr('read_only'))),
            SectionCard(
              title: ar ? 'بيانات المتجر' : 'Store info',
              icon: Icons.storefront_outlined,
              child: Column(
                children: [
                  field('name_ar', ar ? 'اسم المتجر بالعربي' : 'Store name (Arabic)'),
                  field('name_en', ar ? 'اسم المتجر بالإنجليزي' : 'Store name (English)', dir: TextDirection.ltr),
                  field('email', ar ? 'بريد التواصل' : 'Contact email', kb: TextInputType.emailAddress, dir: TextDirection.ltr),
                  field('phone', ar ? 'رقم التواصل' : 'Contact phone', kb: TextInputType.phone, dir: TextDirection.ltr),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'حسابات العملاء' : 'Customer accounts',
              icon: Icons.people_outline,
              child: Column(
                children: [
                  sw(acc, 'login_enabled', ar ? 'السماح بتسجيل الدخول' : 'Allow sign in'),
                  sw(acc, 'register_enabled', ar ? 'السماح بفتح حسابات جديدة' : 'Allow registration'),
                  sw(acc, 'email_verification', ar ? 'تفعيل الحساب من البريد' : 'Require email verification'),
                  sw(acc, 'reset_whatsapp', ar ? 'استعادة كلمة المرور عبر واتساب' : 'Password reset via WhatsApp'),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'خصائص المتجر' : 'Features',
              icon: Icons.tune_rounded,
              child: Column(
                children: [
                  sw(features, 'reviews', context.tr('reviews'), ar ? 'تقييمات المشترين بعد موافقتك' : 'Buyer reviews after approval'),
                  sw(
                    features,
                    'back_in_stock',
                    ar ? '«أعلمني عند التوفر»' : 'Back-in-stock alerts',
                    ar ? 'بانتظار التوفر: ${features['waiting_alerts'] ?? 0}' : 'Waiting: ${features['waiting_alerts'] ?? 0}',
                  ),
                  sw(features, 'low_stock', ar ? 'عبارة «آخر قطع» تحت المنتج' : '"Only a few left" label'),
                ],
              ),
            ),
            if (can)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BusyButton(
                  label: context.tr('save'),
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    final cur = Map<String, dynamic>.from(d);
                    cur['store'] = {for (final e in f.entries) e.key: e.value.text.trim()};
                    cur['customer_accounts'] = acc;
                    final r = await saveSettings(context, cur, {
                      'features': {
                        for (final k in ['back_in_stock', 'reviews', 'low_stock']) k: features[k] != false,
                      },
                    });
                    if (r != null) setState(() => data = r);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// مساعد: رقم من حقل نصي
double? numOf(TextEditingController c) => c.text.trim().isEmpty ? null : double.tryParse(c.text.trim());
