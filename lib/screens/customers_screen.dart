import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'customer_addresses.dart';
import 'customer_info_screen.dart';
import 'orders_screen.dart';
import 'settings/ip_blocks_screen.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String status = 'all';
  String q = '';
  late final PagedController ctl;

  @override
  void initState() {
    super.initState();
    ctl = PagedController((page) => apiOf(context).get('admin/customers', {'page': page, 'status': status, 'q': q}), key: 'customers');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('customers'))),
    body: Column(
      children: [
        SearchField(
          hint: context.tr('search_customers'),
          onChanged: (v) {
            q = v;
            ctl.refresh();
          },
        ),
        ListenableBuilder(
          listenable: ctl,
          builder: (context, _) {
            final c = Map<String, dynamic>.from((ctl.meta['counts'] ?? {}) as Map);
            int? n(String k) => (c[k] as num?)?.toInt();
            return FilterChips(
              value: status,
              options: [
                ('all', context.tr('all'), n('all')),
                ('active', context.tr('active'), n('active')),
                ('unverified', context.tr('unverified'), n('unverified')),
                ('blocked', context.tr('blocked'), n('blocked')),
              ],
              onChanged: (v) {
                setState(() => status = v);
                ctl.refresh();
              },
            );
          },
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            emptyIcon: Icons.people_outline,
            itemBuilder: (context, c) => Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ListTile(
                onTap: () async {
                  await push(context, CustomerDetailScreen(customerId: (c['id'] as num).toInt()));
                  ctl.refresh();
                },
                leading: CircleAvatar(child: Text((c['name'] ?? c['full_name'] ?? '?').toString().characters.first)),
                title: Text((c['name'] ?? c['full_name'] ?? '').toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([c['email'], fullPhone(c)].where((e) => e != null && e.toString().isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${c['orders'] ?? c['orders_count'] ?? 0} ${context.tr('orders_count')}', style: const TextStyle(fontSize: 12)),
                    const SizedBox(height: 4),
                    _CustomerStatus(c),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CustomerStatus extends StatelessWidget {
  const _CustomerStatus(this.c);

  final Map c;

  @override
  Widget build(BuildContext context) {
    final st = c['status'] == 'blocked' ? 'blocked' : (c['verified'] == false || (c.containsKey('email_verified_at') && c['email_verified_at'] == null) ? 'unverified' : 'active');
    return StatusChip(st, label: context.tr(st), dense: true);
  }
}

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final int customerId;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/customers/${widget.customerId}');

  Future<void> _action(String a) async {
    final r = await run(apiOf(context).post('admin/customers/${widget.customerId}/action', {'action': a}));
    if (r != null) reload();
  }

  Future<void> _edit(Map<String, dynamic> c) async {
    final ar = context.l.isAr;
    final name = TextEditingController(text: (c['name'] ?? c['full_name'] ?? '').toString());
    final email = TextEditingController(text: (c['email'] ?? '').toString());
    final phone = TextEditingController(text: (c['phone'] ?? '').toString());
    final country = TextEditingController(text: (c['phone_country'] ?? 'KW').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(d.tr('edit')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(labelText: ar ? 'الاسم' : 'Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(labelText: d.tr('email')),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: TextField(
                      controller: country,
                      decoration: const InputDecoration(labelText: 'KW'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(labelText: ar ? 'الجوال' : 'Phone'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(d.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(d.tr('save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await run(apiOf(context).post('admin/customers/${widget.customerId}', {'full_name': name.text, 'email': email.text, 'phone': phone.text, 'phone_country': country.text.toUpperCase()}));
    if (r != null) reload();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('customer')),
        actions: [if (data != null && s.can('customers_edit')) IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(Map<String, dynamic>.from(data!['customer'] as Map)))],
      ),
      body: body((d) {
        final c = Map<String, dynamic>.from(d['customer'] as Map);
        final orders = ((d['orders'] ?? []) as List).cast<Map>();
        final phone = fullPhone(c);
        final blocked = c['status'] == 'blocked';
        final verified = c['verified'] ?? c['email_verified_at'] != null;
        return ListView(
          padding: const EdgeInsets.only(top: 6, bottom: 24),
          children: [
            Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    CircleAvatar(radius: 32, child: Text((c['name'] ?? c['full_name'] ?? '?').toString().characters.first, style: const TextStyle(fontSize: 26))),
                    const SizedBox(height: 10),
                    Text((c['name'] ?? c['full_name'] ?? '').toString(), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    _CustomerStatus(c),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Column(
                          children: [
                            Text('${c['orders'] ?? c['orders_count'] ?? orders.length}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                            Text(context.tr('orders')),
                          ],
                        ),
                        Column(
                          children: [
                            Text(
                              Fmt.money((c['spent'] ?? c['total_spent'] ?? 0) as num, ar: ar),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            Text(context.tr('spent')),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  KV(context.tr('email'), (c['email'] ?? '—').toString()),
                  KV(ar ? 'الجوال' : 'Phone', phone.isEmpty ? '—' : phone),
                  KV(context.tr('joined'), Fmt.date(c['created_at'], ar: ar, time: false)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (phone.isNotEmpty) ActionChip(avatar: const Icon(Icons.call, size: 18), label: Text(context.tr('call')), onPressed: () => launchUrl(Uri.parse('tel:$phone'))),
                      if (phone.isNotEmpty)
                        ActionChip(
                          avatar: const Icon(Icons.chat, size: 18),
                          label: Text(context.tr('whatsapp')),
                          onPressed: () => launchUrl(Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication),
                        ),
                      if ((c['email'] ?? '').toString().isNotEmpty)
                        ActionChip(avatar: const Icon(Icons.email_outlined, size: 18), label: Text(context.tr('email')), onPressed: () => launchUrl(Uri.parse('mailto:${c['email']}'))),
                    ],
                  ),
                ],
              ),
            ),
            SectionCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  ListTile(
                    key: const Key('cu_info'),
                    leading: const Icon(Icons.fingerprint_rounded, color: Brand.teal),
                    title: Text(ar ? 'معلومات العميل' : 'Customer info'),
                    subtitle: Text(ar ? 'من وين سجّل، جهازه، دولته، وسجل دخوله' : 'Sign-up source, device, country and logins'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => push(context, CustomerInfoScreen(customerId: widget.customerId)),
                  ),
                  if (s.can('activity_view'))
                    ListTile(
                      key: const Key('cu_activity'),
                      leading: const Icon(Icons.history_rounded, color: Brand.blue),
                      title: Text(ar ? 'كل نشاطه في المتجر' : 'Full activity'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => push(context, ActivityLogScreen(customerId: widget.customerId, customerName: c['name']?.toString())),
                    ),
                ],
              ),
            ),
            if (s.can('customers_edit'))
              SectionCard(
                title: context.tr('account'),
                icon: Icons.manage_accounts_outlined,
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
                child: Column(
                  children: [
                    if (verified != true) ListTile(leading: const Icon(Icons.verified_outlined), title: Text(context.tr('activate')), onTap: () => _action('activate')),
                    if (verified != true) ListTile(leading: const Icon(Icons.mark_email_unread_outlined), title: Text(context.tr('resend_verify')), onTap: () => _action('resend')),
                    ListTile(leading: const Icon(Icons.lock_reset_rounded), title: Text(context.tr('send_reset')), onTap: () => _action('reset')),
                    blocked
                        ? ListTile(
                            leading: const Icon(Icons.lock_open_rounded, color: Colors.green),
                            title: Text(context.tr('unblock')),
                            onTap: () => _action('unblock'),
                          )
                        : ListTile(
                            leading: const Icon(Icons.block_rounded, color: Colors.red),
                            title: Text(context.tr('block'), style: const TextStyle(color: Colors.red)),
                            onTap: () async {
                              if (await confirm(context, '${context.tr('block')}؟', danger: true)) _action('block');
                            },
                          ),
                  ],
                ),
              ),
            SectionCard(
              title: '${context.tr('orders')} (${orders.length})',
              icon: Icons.receipt_long_outlined,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: orders.isEmpty
                  ? Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('empty')))
                  : Column(
                      children: [
                        for (final o in orders)
                          ListTile(
                            onTap: () => push(context, OrderDetailScreen(orderId: (o['id'] as num).toInt())),
                            title: Text('#${o['number']}'),
                            subtitle: Text(Fmt.date(o['created_at'], ar: ar)),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  Fmt.money(o['total'] as num?, ar: ar),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                StatusChip(o['status'].toString(), dense: true),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            CustomerAddressesCard(customer: c, addresses: ((d['addresses'] ?? []) as List).cast<Map>(), canEdit: s.can('customers_edit'), onChanged: (l) => setState(() => data!['addresses'] = l)),
          ],
        );
      }),
    );
  }
}

const _dial = {'KW': '965', 'SA': '966', 'AE': '971', 'QA': '974', 'OM': '968', 'BH': '973'};

/// رقم الجوال الكامل مع رمز الدولة (+96551234567)
String fullPhone(Map c) {
  final p = (c['phone'] ?? '').toString();
  if (p.isEmpty || p.startsWith('+')) return p;
  final d = _dial[(c['phone_country'] ?? '').toString().toUpperCase()];
  return d == null ? p : '+$d$p';
}
