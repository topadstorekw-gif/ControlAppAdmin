import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';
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
    for (final k in ['express_price', 'standard_price', 'free_over']) {
      kw[k] = numOf(ctl['kw.$k']!) ?? (k == 'free_over' ? null : 0);
    }
    kw['express_eta'] = ctl['kw.express_eta']!.text;
    kw['standard_eta'] = ctl['kw.standard_eta']!.text;
    final countries = <String, dynamic>{};
    for (final code in names.keys.where((k) => k != 'KW')) {
      final cur = Map<String, dynamic>.from((sh['countries']?[code] ?? {'enabled': false}) as Map);
      countries[code] = {
        'enabled': cur['enabled'] == true,
        'first_kg': numOf(ctl['$code.first_kg']!) ?? 0,
        'per_kg': numOf(ctl['$code.per_kg']!) ?? 0,
        'eta': ctl['$code.eta']!.text,
        'free_over': numOf(ctl['$code.free_over']!),
      };
    }
    return {'default_weight_kg': numOf(ctl['default_weight_kg']!) ?? 0.5, 'kw': kw, 'countries': countries};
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
