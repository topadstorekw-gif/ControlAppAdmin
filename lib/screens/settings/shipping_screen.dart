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
  Map<String, dynamic>? dh; // تنبيه خارج أوقات عمل التوصيل (null = خادم قديم)
  final dhMsg = TextEditingController();
  Map<String, String> names = {};
  final ctl = <String, TextEditingController>{};

  TextEditingController c(String k, dynamic v) => ctl.putIfAbsent(k, () => TextEditingController(text: v == null ? '' : '$v'));

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/settings');
    sh = _deep(r['shipping'] as Map);
    dh = r['delivery_hours'] is Map ? _deep(r['delivery_hours'] as Map) : null;
    dhMsg.text = (dh?['message'] ?? '').toString();
    names = Map<String, String>.from((r['country_names'] as Map).map((k, v) => MapEntry('$k', '$v')));
    ctl.clear();
    return r;
  }

  static Map<String, dynamic> _deep(Map m) => m.map((k, v) => MapEntry('$k', v is Map ? _deep(v) : v));

  Map<String, dynamic> _payload() {
    final kw = Map<String, dynamic>.from(sh['kw'] as Map);
    for (final k in ['express_price', 'standard_price', 'free_over']) {
      kw[k] = numOf(c('kw.$k', kw[k])) ?? (k == 'free_over' ? null : 0);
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
      };
    }
    return {'default_weight_kg': numOf(c('default_weight_kg', sh['default_weight_kg'])) ?? 0.5, 'kw': kw, 'countries': countries};
  }

  Map<String, dynamic> _dhPayload() => {
    'enabled': dh!['enabled'] == true,
    'from': dh!['from'] ?? '23:00',
    'to': dh!['to'] ?? '14:00',
    'message': dhMsg.text.trim(),
    'countries': List<String>.from((dh!['countries'] ?? const []) as List),
    'show_cart': dh!['show_cart'] != false,
    'show_checkout': dh!['show_checkout'] != false,
  };

  /// «23:00» ← نص 12 ساعة للعرض
  String _fmtTime(String? hm, bool ar) {
    final p = (hm ?? '00:00').split(':');
    final h = int.tryParse(p[0]) ?? 0;
    final m = p.length > 1 ? p[1] : '00';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:$m ${h < 12 ? (ar ? 'ص' : 'AM') : (ar ? 'م' : 'PM')}';
  }

  Future<void> _pickTime(String key) async {
    final p = (dh![key] ?? '00:00').toString().split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0),
    );
    if (t != null) setState(() => dh![key] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  Widget _deliveryHours(bool can, bool ar) {
    final on = dh!['enabled'] == true;
    final sel = List<String>.from((dh!['countries'] ?? const []) as List);
    final cs = Theme.of(context).colorScheme;
    Widget time(String key, String label) => Expanded(
      child: InkWell(
        key: Key('dh_$key'),
        borderRadius: BorderRadius.circular(14),
        onTap: can ? () => _pickTime(key) : null,
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.schedule_rounded), isDense: true),
          child: Text(_fmtTime(dh![key]?.toString(), ar), style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ),
    );
    return SectionCard(
      title: ar ? 'تنبيه خارج أوقات التوصيل' : 'Outside delivery hours notice',
      icon: Icons.nightlight_round,
      trailing: Switch.adaptive(key: const Key('dh_enabled'), value: on, onChanged: can ? (v) => setState(() => dh!['enabled'] = v) : null),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: on ? 1 : .5,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ar ? 'يظهر للعميل أعلى السلة وصفحة الدفع إذا طلب في هذه الفترة (بتوقيت الكويت).' : 'Shown on cart and checkout during this period (Kuwait time).',
              style: TextStyle(color: cs.outline, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Row(children: [time('from', ar ? 'من الساعة' : 'From'), const SizedBox(width: 10), time('to', ar ? 'إلى الساعة' : 'To')]),
            const SizedBox(height: 12),
            TextField(
              key: const Key('dh_message'),
              controller: dhMsg,
              enabled: can,
              maxLines: 2,
              maxLength: 300,
              decoration: InputDecoration(labelText: ar ? 'نص التنبيه' : 'Message', helperText: ar ? 'يمكنك استخدام {from} و {to}' : 'You can use {from} and {to}'),
            ),
            const SizedBox(height: 6),
            Text(ar ? 'الدول (بدون اختيار = كل الدول)' : 'Countries (none = all)', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in names.entries)
                  FilterChip(
                    label: Text('${Fmt.countryFlag(e.key)} ${e.value}'),
                    selected: sel.contains(e.key),
                    onSelected: can ? (v) => setState(() => dh!['countries'] = v ? [...sel, e.key] : sel.where((x) => x != e.key).toList()) : null,
                  ),
              ],
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(ar ? 'إظهاره في السلة' : 'Show in cart'),
              value: dh!['show_cart'] != false,
              onChanged: can ? (v) => setState(() => dh!['show_cart'] = v) : null,
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(ar ? 'إظهاره في صفحة الدفع' : 'Show at checkout'),
              value: dh!['show_checkout'] != false,
              onChanged: can ? (v) => setState(() => dh!['show_checkout'] = v) : null,
            ),
          ],
        ),
      ),
    );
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
                    final r = await saveSettings(context, data!, {'shipping': _payload(), if (dh != null) 'delivery_hours': _dhPayload()});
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
            if (dh != null) _deliveryHours(can, ar),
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
