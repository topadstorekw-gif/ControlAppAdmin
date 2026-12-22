import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'order_origin.dart';
import 'settings/ip_blocks_screen.dart';

/// «معلومات العميل»: من أين سجّل + IP والدولة والجهاز + سجل الدخول (مثل لوحة الويب #custinfo)
/// GET admin/customers/{id}/info ← {info, logins}، أو GET admin/orders/{id}/customer-info ← {info: {account, order, number}, logins}
/// الموظف يصله «من أين ومتى» فقط (الخادم يخفي IP والجهاز).
class CustomerInfoScreen extends StatefulWidget {
  const CustomerInfoScreen({super.key, this.customerId, this.orderId}) : assert(customerId != null || orderId != null);

  final int? customerId;
  final int? orderId;

  @override
  State<CustomerInfoScreen> createState() => _CustomerInfoScreenState();
}

class _CustomerInfoScreenState extends State<CustomerInfoScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get(widget.orderId != null ? 'admin/orders/${widget.orderId}/customer-info' : 'admin/customers/${widget.customerId}/info');

  static const _approx = {'none': 'الحساب قديم قبل ما يبدأ المتجر يحفظ هذه المعلومات.'};

  Widget _ip(Map i) {
    final ip = (i['ip'] ?? '').toString();
    if (ip.isEmpty) return const SizedBox.shrink();
    final can = context.read<Session>().can('activity_view');
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Text('IP', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
        Expanded(
          flex: 3,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: can ? () => showIpSheet(context, ip) : null,
              child: Text(ip, textDirection: TextDirection.ltr, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ),
      ],
    );
  }

  String _country(Map i) => (i['country_name'] ?? i['country'] ?? '').toString().isEmpty ? '' : '${Fmt.countryFlag(i['country']?.toString())} ${i['country_name'] ?? i['country']}';

  Widget _card(String title, Map i, String atLabel, Key key) {
    final approx = i['approx']?.toString();
    return SectionCard(
      key: key,
      title: title,
      icon: platformIcon(i['source']?.toString()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KV('من أين', (i['source_label'] ?? 'غير معروف').toString(), bold: true),
          KV(atLabel, Fmt.date(i['registered_at'] ?? i['at'])),
          if (_country(i).isNotEmpty) KV('الدولة', _country(i)),
          if ((i['device'] ?? '').toString().isNotEmpty) KV('الجهاز والمتصفح', i['device'].toString()),
          _ip(i),
          if (approx != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_approx[approx] ?? 'تقديري: مأخوذ من $approx، لأن الحساب قديم.', style: const TextStyle(fontSize: 12, color: Brand.amber)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('معلومات العميل')),
    body: body((d) {
      final info = Map<String, dynamic>.from(d['info'] as Map);
      final byOrder = widget.orderId != null;
      final account = byOrder ? info['account'] as Map? : info;
      final logins = ((d['logins'] ?? []) as List).cast<Map>();
      final cs = Theme.of(context).colorScheme;
      return ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 30),
        children: [
          if (byOrder && info['order'] is Map) _card('وقت الطلب #${info['number'] ?? ''}', info['order'] as Map, 'تاريخ الطلب', const Key('ci_order')),
          if (account != null)
            _card('فتح الحساب${(account['name'] ?? '').toString().isEmpty ? '' : ' — ${account['name']}'}', account, 'تاريخ التسجيل', const Key('ci_account'))
          else
            const SectionCard(key: Key('ci_guest'), child: Text('طلب كزائر بدون حساب.')),
          if (account != null)
            SectionCard(
              key: const Key('ci_logins'),
              title: 'سجل الدخول (${logins.length})',
              icon: Icons.login_rounded,
              child: logins.isEmpty
                  ? const Text('ما فيه دخول مسجّل لحد الحين.')
                  : Column(
                      children: [
                        for (final (n, e) in logins.indexed)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (n > 0) const Divider(height: 16),
                              Row(
                                children: [
                                  Icon(platformIcon(e['source']?.toString()), size: 18, color: cs.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text([e['event_label'], ?e['via_label']].join(' '), style: const TextStyle(fontWeight: FontWeight.w700)),
                                  ),
                                  if (e['new_ip'] == true) const StatusChip('pending', label: 'IP جديد', color: Brand.amber, dense: true),
                                ],
                              ),
                              Text(
                                [e['source_label'], Fmt.date(e['at']), if (_country(e).isNotEmpty) _country(e), if ((e['device'] ?? '').toString().isNotEmpty) e['device']].join(' · '),
                                style: TextStyle(fontSize: 12.5, color: cs.outline, height: 1.5),
                              ),
                              if (e['changed_from'] != null) Text('تغيّر المكان: كان من ${e['changed_from']}', style: const TextStyle(fontSize: 12.5, color: Brand.amber)),
                              _ip(e),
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
