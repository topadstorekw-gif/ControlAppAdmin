import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../widgets/common.dart';

/// وسائل الدفع: الدفع عند الاستلام (الدول، الاسم، حالة الطلب الأولى)
class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> with Loader {
  Map<String, dynamic> cod = {};
  final title = TextEditingController();
  final desc = TextEditingController();

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/payments');
    cod = Map<String, dynamic>.from(r['payments']['cod'] as Map);
    cod['countries'] = List<String>.from((cod['countries'] ?? []) as List);
    title.text = (cod['title'] ?? '').toString();
    desc.text = (cod['description'] ?? '').toString();
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('payments_edit');
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('payments'))),
      body: body((d) {
        final names = Map<String, dynamic>.from(d['country_names'] as Map);
        final shipping = List<String>.from((d['shipping_countries'] ?? []) as List);
        final countries = cod['countries'] as List<String>;
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: ar ? 'الدفع عند الاستلام' : 'Cash on delivery',
              icon: Icons.payments_rounded,
              trailing: Switch.adaptive(value: cod['enabled'] == true, onChanged: can ? (v) => setState(() => cod['enabled'] = v) : null),
              child: Column(
                children: [
                  TextField(
                    controller: title,
                    enabled: can,
                    decoration: InputDecoration(labelText: ar ? 'الاسم كما يظهر للعميل' : 'Name shown to customer'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: desc,
                    enabled: can,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: ar ? 'الوصف' : 'Description'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: cod['order_status']?.toString(),
                    decoration: InputDecoration(labelText: ar ? 'حالة الطلب عند إنشائه' : 'Initial order status'),
                    items: [
                      for (final s in ['new', 'processing', 'on_hold', 'cancelled', 'completed']) DropdownMenuItem(value: s, child: Text(context.l.status(s))),
                    ],
                    onChanged: can ? (v) => setState(() => cod['order_status'] = v) : null,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'كل الدول' : 'All countries'),
                    value: cod['all_countries'] == true,
                    onChanged: can ? (v) => setState(() => cod['all_countries'] = v) : null,
                  ),
                  if (cod['all_countries'] != true)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in names.entries)
                          FilterChip(
                            label: Text('${Fmt.countryFlag(e.key)} ${e.value}${shipping.contains(e.key) ? '' : (ar ? ' (الشحن متوقف)' : ' (no shipping)')}'),
                            selected: countries.contains(e.key),
                            onSelected: can ? (v) => setState(() => v ? countries.add(e.key) : countries.remove(e.key)) : null,
                          ),
                      ],
                    ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'المعاملات' : 'Transactions',
              icon: Icons.receipt_long_rounded,
              child: Text(
                ar
                    ? 'حالة الدفع لكل طلب تظهر في تفاصيل الطلب، ويمكن تعديلها من «تعديل الطلب». طلبات الدفع عند الاستلام تصبح «مدفوعة» تلقائياً عند اكتمالها.'
                    : 'Payment status of each order appears in the order details and can be changed from "Edit order". COD orders become paid automatically when completed.',
              ),
            ),
            if (can)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BusyButton(
                  label: context.tr('save'),
                  icon: Icons.check_rounded,
                  onPressed: () async {
                    final r = await run(
                      apiOf(context).put('admin/payments', {
                        'cod': {...cod, 'title': title.text.trim(), 'description': desc.text.trim(), 'countries': countries},
                      }),
                    );
                    if (r != null) reload();
                  },
                ),
              ),
          ],
        );
      }),
    );
  }
}
