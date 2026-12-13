import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';
import '../../core/nav.dart';
import 'delivery_hours_screen.dart';
import 'store_settings_screen.dart';

/// الشحن والتوصيل: داخل الكويت (عادي وسريع) وباقي الدول بالوزن
class ShippingScreen extends StatefulWidget {
  const ShippingScreen({super.key});

  @override
  State<ShippingScreen> createState() => _ShippingScreenState();
}

class _ShippingScreenState extends State<ShippingScreen> with Loader {
  Map<String, dynamic> sh = {};
  Map<String, String> names = {};
  final ctl = <String, TextEditingController>{};

  TextEditingController c(String k, dynamic v) => ctl.putIfAbsent(k, () => TextEditingController(text: v == null ? '' : '$v'));

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/settings');
    sh = _deep(r['shipping'] as Map);
    names = Map<String, String>.from((r['country_names'] as Map).map((k, v) => MapEntry('$k', '$v')));
    ctl.clear();
    return r;
  }

  static Map<String, dynamic> _deep(Map m) => m.map((k, v) => MapEntry('$k', v is Map ? _deep(v) : v));

  Map<String, dynamic> _payload() {
    final kw = Map<String, dynamic>.from(sh['kw'] as Map);
    for (final k in ['express_price', 'standard_price', 'free_over', 'min_order', 'courier_cost']) {
      kw[k] = numOf(c('kw.$k', kw[k])) ?? (const ['free_over', 'min_order', 'courier_cost'].contains(k) ? null : 0);
    }
    kw['express_eta'] = c('kw.express_eta', kw['express_eta']).text;
    kw['standard_eta'] = c('kw.standard_eta', kw['standard_eta']).text;
    final countries = <String, dynamic>{};
    for (final code in names.keys.where((k) => k != 'KW')) {
      final cur = Map<String, dynamic>.from((sh['countries']?[code] ?? {'enabled': false}) as Map);
      countries[code] = {
        'enabled': cur['enabled'] == true,
        // c(): يُنشئ الحقل من القيمة المحفوظة إن لم تظهر بطاقة الدولة على الشاشة بعد
        'first_kg': numOf(c('$code.first_kg', cur['first_kg'])) ?? 0,
        'per_kg': numOf(c('$code.per_kg', cur['per_kg'])) ?? 0,
        'eta': c('$code.eta', cur['eta']).text,
        'free_over': numOf(c('$code.free_over', cur['free_over'])),
        'min_order': numOf(c('$code.min_order', cur['min_order'])),
        // أجرة شركة الشحن عليك لكل طلب (لا تظهر للعميل، تنخصم من الأرباح؛ فارغة = غير محسوبة)
        'carrier_cost': numOf(c('$code.carrier_cost', cur['carrier_cost'])),
      };
    }
    return {'default_weight_kg': numOf(c('default_weight_kg', sh['default_weight_kg'])) ?? 0.5, 'kw': kw, 'countries': countries};
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    Widget num(String key, dynamic v, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: TextField(
          controller: c(key, v),
          enabled: can,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: numInput,
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      ),
    );
    Widget txt(String key, dynamic v, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: TextField(
          controller: c(key, v),
          enabled: can,
          decoration: InputDecoration(labelText: label, isDense: true),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('shipping'))),
      bottomNavigationBar: !can || data == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: BusyButton(
                  label: context.tr('save'),
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    final r = await saveSettings(context, data!, {'shipping': _payload()});
                    if (r != null) reload();
                  },
                ),
              ),
            ),
      body: body((d) {
        final kw = Map<String, dynamic>.from(sh['kw'] as Map);
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: ListTile(
                key: const Key('open_delivery_hours'),
                leading: const IconBox(Icons.nightlight_round, color: Color(0xFF6D28D9), size: 40),
                title: Text(context.tr('delivery_hours')),
                subtitle: Text(ar ? 'تنبيه للعميل في السلة والدفع خارج أوقات التوصيل' : 'Notice on cart & checkout outside delivery hours'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => push(context, const DeliveryHoursScreen()),
              ),
            ),
            SectionCard(
              title: '${Fmt.countryFlag('KW')} ${names['KW'] ?? 'الكويت'}',
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'الشحن داخل الكويت' : 'Ship within Kuwait'),
                    value: kw['enabled'] == true,
                    onChanged: can ? (v) => setState(() => sh['kw']['enabled'] = v) : null,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'توصيل عادي' : 'Standard delivery'),
                    value: kw['standard_enabled'] == true,
                    onChanged: can ? (v) => setState(() => sh['kw']['standard_enabled'] = v) : null,
                  ),
                  Row(children: [num('kw.standard_price', kw['standard_price'], context.tr('price')), txt('kw.standard_eta', kw['standard_eta'], ar ? 'المدة' : 'ETA')]),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'توصيل سريع' : 'Express delivery'),
                    value: kw['express_enabled'] == true,
                    onChanged: can ? (v) => setState(() => sh['kw']['express_enabled'] = v) : null,
                  ),
                  Row(children: [num('kw.express_price', kw['express_price'], context.tr('price')), txt('kw.express_eta', kw['express_eta'], ar ? 'المدة' : 'ETA')]),
                  Row(
                    children: [
                      num('kw.free_over', kw['free_over'], ar ? 'مجاني فوق (د.ك)' : 'Free over (KWD)'),
                      num('default_weight_kg', sh['default_weight_kg'], ar ? 'الوزن الافتراضي (كجم)' : 'Default weight (kg)'),
                    ],
                  ),
                  Row(
                    children: [
                      num('kw.courier_cost', kw['courier_cost'], ar ? '🛵 أجرة المندوب عليك لكل طلب' : 'Courier cost per order'),
                      num('kw.min_order', kw['min_order'], ar ? 'الحد الأدنى للطلب' : 'Minimum order'),
                    ],
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(ar ? 'الأجرة لا تظهر للعميل، وتنخصم من الأرباح.' : 'Not shown to customers; deducted from profit.', style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
            for (final code in names.keys.where((k) => k != 'KW'))
              Builder(
                builder: (context) {
                  final cdata = Map<String, dynamic>.from((sh['countries']?[code] ?? {}) as Map);
                  return SectionCard(
                    title: '${Fmt.countryFlag(code)} ${names[code]}',
                    trailing: Switch.adaptive(
                      value: cdata['enabled'] == true,
                      onChanged: can
                          ? (v) => setState(() {
                              sh['countries'] ??= <String, dynamic>{};
                              (sh['countries'] as Map)[code] = {...cdata, 'enabled': v};
                            })
                          : null,
                    ),
                    child: Column(
                      children: [
                        Row(children: [num('$code.first_kg', cdata['first_kg'], ar ? 'أول كجم' : 'First kg'), num('$code.per_kg', cdata['per_kg'], ar ? 'كل كجم إضافي' : 'Per extra kg')]),
                        Row(children: [txt('$code.eta', cdata['eta'], ar ? 'المدة' : 'ETA'), num('$code.free_over', cdata['free_over'], ar ? 'مجاني فوق' : 'Free over')]),
                        Row(
                          children: [
                            num('$code.carrier_cost', cdata['carrier_cost'], ar ? '🚚 أجرة شركة الشحن عليك' : 'Carrier cost'),
                            num('$code.min_order', cdata['min_order'], ar ? 'الحد الأدنى للطلب' : 'Minimum order'),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      }),
    );
  }
}
