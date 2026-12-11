import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'store_settings_screen.dart';

/// تنبيه خارج أوقات عمل التوصيل: يظهر للعميل أعلى السلة وصفحة الدفع خلال الفترة المحددة (بتوقيت الكويت).
/// يُحفظ ضمن PUT admin/settings (الحقل delivery_hours).
class DeliveryHoursScreen extends StatefulWidget {
  const DeliveryHoursScreen({super.key});

  @override
  State<DeliveryHoursScreen> createState() => _DeliveryHoursScreenState();
}

class _DeliveryHoursScreenState extends State<DeliveryHoursScreen> with Loader {
  Map<String, dynamic>? dh; // null = المتجر لم يُحدَّث بعد
  Map<String, String> names = {};
  final msg = TextEditingController();

  static const _defaults = {
    'enabled': true,
    'from': '23:00',
    'to': '14:00',
    'message': 'طلبك الآن خارج أوقات عمل التوصيل، وسيتم توصيله في اليوم التالي.',
    'countries': ['KW'],
    'show_cart': true,
    'show_checkout': true,
  };

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/settings');
    dh = r['delivery_hours'] is Map ? Map<String, dynamic>.from(r['delivery_hours'] as Map) : null;
    names = Map<String, String>.from(((r['country_names'] ?? const {}) as Map).map((k, v) => MapEntry('$k', '$v')));
    msg.text = (dh?['message'] ?? '').toString();
    return r;
  }

  @override
  void dispose() {
    msg.dispose();
    super.dispose();
  }

  Map<String, dynamic> _payload() => {
    'enabled': dh!['enabled'] == true,
    'from': dh!['from'] ?? '23:00',
    'to': dh!['to'] ?? '14:00',
    'message': msg.text.trim(),
    'countries': List<String>.from((dh!['countries'] ?? const []) as List),
    'show_cart': dh!['show_cart'] != false,
    'show_checkout': dh!['show_checkout'] != false,
  };

  static String fmtTime(String? hm, bool ar) {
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

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('delivery_hours'))),
      bottomNavigationBar: !can || data == null || dh == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: BusyButton(
                  key: const Key('save_dh'),
                  label: context.tr('save'),
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    if (dh!['from'] == dh!['to']) {
                      toast(ar ? 'وقت النهاية يجب أن يختلف عن وقت البداية.' : 'End time must differ from start.', error: true);
                      return;
                    }
                    final r = await saveSettings(context, data!, {'delivery_hours': _payload()});
                    if (r != null) reload();
                  },
                ),
              ),
            ),
      body: body((d) {
        if (dh == null) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SectionCard(
                title: ar ? 'يحتاج تحديث المتجر' : 'Store update needed',
                icon: Icons.system_update_alt_rounded,
                child: Text(
                  ar
                      ? 'هذه الميزة غير موجودة في نسخة المتجر الحالية على السيرفر. حدّث المتجر من «المزيد ← النظام ← تحديث الآن» (أو من لوحة الويب) ثم ارجع لهذه الصفحة.'
                      : 'Your store server does not have this feature yet. Update the store (More → System → Update now) and come back.',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  dh = Map<String, dynamic>.from(_defaults);
                  msg.text = _defaults['message'] as String;
                }),
                icon: const Icon(Icons.visibility_outlined),
                label: Text(ar ? 'عرض الإعدادات على أي حال' : 'Show settings anyway'),
              ),
            ],
          );
        }
        final on = dh!['enabled'] == true;
        final sel = List<String>.from((dh!['countries'] ?? const []) as List);
        Widget time(String key, String label) => Expanded(
          child: InkWell(
            key: Key('dh_$key'),
            borderRadius: BorderRadius.circular(14),
            onTap: can ? () => _pickTime(key) : null,
            child: InputDecorator(
              decoration: InputDecoration(labelText: label, prefixIcon: const Icon(Icons.schedule_rounded)),
              child: Text(fmtTime(dh![key]?.toString(), ar), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
        );
        final preview = msg.text.trim().isEmpty
            ? (_defaults['message'] as String)
            : msg.text.trim().replaceAll('{from}', fmtTime(dh!['from']?.toString(), ar)).replaceAll('{to}', fmtTime(dh!['to']?.toString(), ar));
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: ar ? 'تنبيه خارج أوقات التوصيل' : 'Outside delivery hours',
              icon: Icons.nightlight_round,
              trailing: Switch.adaptive(key: const Key('dh_enabled'), value: on, onChanged: can ? (v) => setState(() => dh!['enabled'] = v) : null),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ar
                        ? 'إذا طلب العميل خلال هذه الفترة يظهر له تنبيه أعلى السلة وصفحة الدفع أن التوصيل سيكون لاحقاً. الوقت بتوقيت الكويت، ويمكن أن تعبر الفترة منتصف الليل (مثل 11 مساءً ← 2 ظهراً).'
                        : 'Customers ordering in this period see a notice on cart and checkout. Kuwait time; may cross midnight.',
                    style: TextStyle(color: cs.outline, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: on ? 1 : .5,
                    child: Row(children: [time('from', ar ? 'يظهر من الساعة' : 'From'), const SizedBox(width: 10), time('to', ar ? 'إلى الساعة' : 'To')]),
                  ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'نص التنبيه' : 'Message',
              icon: Icons.chat_bubble_outline_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('dh_message'),
                    controller: msg,
                    enabled: can,
                    maxLines: 3,
                    maxLength: 300,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(helperText: ar ? 'يمكنك استخدام {from} و {to} لعرض الأوقات' : 'Use {from} and {to}'),
                  ),
                  const SizedBox(height: 10),
                  Text(ar ? 'كما يراه العميل:' : 'Preview:', style: TextStyle(color: cs.outline, fontSize: 12)),
                  const SizedBox(height: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4E5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Brand.sun.withValues(alpha: .6)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.schedule_rounded, color: Brand.amber),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            preview,
                            style: const TextStyle(color: Color(0xFF5A3A00), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'أين ولمن يظهر' : 'Where & who',
              icon: Icons.public_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    key: const Key('dh_cart'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'في صفحة السلة' : 'On cart page'),
                    value: dh!['show_cart'] != false,
                    onChanged: can ? (v) => setState(() => dh!['show_cart'] = v) : null,
                  ),
                  SwitchListTile.adaptive(
                    key: const Key('dh_checkout'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'في صفحة الدفع' : 'On checkout'),
                    value: dh!['show_checkout'] != false,
                    onChanged: can ? (v) => setState(() => dh!['show_checkout'] = v) : null,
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
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
