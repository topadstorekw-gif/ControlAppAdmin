import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../customers_screen.dart';
import '../orders_screen.dart';

/// سجل النشاط الكامل وحظر عناوين IP (المالك والمدير، مثل لوحة الويب #tracking):
/// GET admin/activity?q&type=group:…&who=customers|guests&ip_status&customer_id&ip&page ← {activities, groups, total, pages}
/// GET admin/activity/ips?q&status=all|blocked|allowed&page، GET/POST admin/ip-blocks {ip, reason, notes}، PUT/DELETE admin/ip-blocks/{id}

IconData activityIcon(String? g) => switch (g) {
  'cart' => Icons.shopping_cart_outlined,
  'order' => Icons.receipt_long_outlined,
  'auth' => Icons.login_rounded,
  'account' => Icons.manage_accounts_outlined,
  'security' => Icons.shield_outlined,
  'visit' => Icons.door_front_door_outlined,
  'search' => Icons.search,
  _ => Icons.visibility_outlined,
};

/// حظر IP: السبب + تحذير واضح قبل الحظر ← POST admin/ip-blocks. customers = عدد العملاء المعروفين على هذا العنوان.
Future<bool> blockIp(BuildContext context, {String ip = '', int? customers}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _BlockDialog(ip: ip, customers: customers),
    ) ==
    true;

class _BlockDialog extends StatefulWidget {
  const _BlockDialog({required this.ip, this.customers});

  final String ip;
  final int? customers;

  @override
  State<_BlockDialog> createState() => _BlockDialogState();
}

class _BlockDialogState extends State<_BlockDialog> {
  late final ip = TextEditingController(text: widget.ip);
  final reason = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    ip.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (ip.text.trim().isEmpty) {
      toast('اكتب عنوان IP.', error: true);
      return;
    }
    setState(() => busy = true);
    final r = await run(apiOf(context).post('admin/ip-blocks', {'ip': NumInput.norm(ip.text.trim()), 'reason': reason.text.trim()}));
    if (!mounted) return;
    setState(() => busy = false);
    if (r != null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.customers ?? 0;
    return AlertDialog(
      title: const Text('حظر عنوان IP'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('ib_ip'),
              controller: ip,
              readOnly: widget.ip.isNotEmpty,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'عنوان IP', hintText: '185.23.10.4'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('ib_reason'),
              controller: reason,
              maxLength: 190,
              decoration: const InputDecoration(labelText: 'السبب (لك فقط)'),
            ),
            Container(
              key: const Key('ib_warn'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Brand.red.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
              child: Text(
                '⚠️ المحظور ما يقدر يفتح المتجر أبداً.\n'
                'شبكات الجوال والمجمعات يتشارك فيها ناس كثير بنفس العنوان، فممكن تحظر عملاء ما لهم ذنب.'
                '${n > 0 ? '\n\nهذا العنوان دخل منه ${n == 1 ? 'عميل مسجّل واحد' : '$n عملاء مسجّلين'}.' : ''}\n\n'
                'تقدر تلغي الحظر بأي وقت.',
                style: const TextStyle(height: 1.5, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(
          key: const Key('ib_ok'),
          style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          onPressed: busy ? null : _save,
          child: const Text('حظر'),
        ),
      ],
    );
  }
}

/// ضغطة على عنوان IP: نسخ، سجل نشاطه، حظر
Future<void> showIpSheet(BuildContext context, String ip, {bool blocked = false, int? customers, VoidCallback? onChanged}) async {
  final a = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ip,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          ListTile(key: const Key('ip_copy'), leading: const Icon(Icons.copy_rounded), title: const Text('نسخ'), onTap: () => Navigator.pop(c, 'copy')),
          ListTile(key: const Key('ip_log'), leading: const Icon(Icons.history_rounded), title: const Text('كل نشاط هذا العنوان'), onTap: () => Navigator.pop(c, 'log')),
          if (blocked)
            ListTile(
              key: const Key('ip_blocks'),
              leading: const Icon(Icons.block_rounded, color: Brand.red),
              title: const Text('محظور — افتح قائمة الحظر'),
              onTap: () => Navigator.pop(c, 'list'),
            )
          else
            ListTile(
              key: const Key('ip_block'),
              leading: const Icon(Icons.block_rounded, color: Brand.red),
              title: const Text('حظر هذا العنوان', style: TextStyle(color: Brand.red)),
              onTap: () => Navigator.pop(c, 'block'),
            ),
        ],
      ),
    ),
  );
  if (a == null || !context.mounted) return;
  switch (a) {
    case 'copy':
      await Clipboard.setData(ClipboardData(text: ip));
      toast('تم النسخ');
    case 'log':
      await push(context, ActivityLogScreen(ip: ip));
    case 'list':
      await push(context, const IpBlocksScreen());
      onChanged?.call();
    case 'block':
      if (await blockIp(context, ip: ip, customers: customers)) onChanged?.call();
  }
}

/// سجل النشاط الكامل (مع فلتر عنوان IP أو عميل معيّن)
class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key, this.ip, this.customerId, this.customerName});

  final String? ip;
  final int? customerId;
  final String? customerName;

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  String group = '';
  String who = '';
  String q = '';
  late final PagedController ctl;

  @override
  void initState() {
    super.initState();
    ctl = PagedController(
      (page) => apiOf(context).get('admin/activity', {
        'page': page,
        if (q.isNotEmpty) 'q': q,
        if (group.isNotEmpty) 'type': 'group:$group',
        if (who.isNotEmpty) 'who': who,
        'ip': ?widget.ip,
        'customer_id': ?widget.customerId,
      }),
      key: 'activities',
    );
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final one = widget.ip != null || widget.customerId != null;
    return Scaffold(
      appBar: AppBar(title: Text(widget.ip != null ? 'نشاط ${widget.ip}' : (widget.customerId != null ? 'نشاط ${widget.customerName ?? 'العميل'}' : 'سجل النشاط'))),
      body: Column(
        children: [
          if (!one)
            SearchField(
              hint: 'اسم العميل أو رقمه أو IP أو المنتج',
              onChanged: (v) {
                q = v;
                ctl.refresh();
              },
            ),
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final groups = Map<String, dynamic>.from((ctl.meta['groups'] ?? {}) as Map);
              return Column(
                children: [
                  FilterChips(
                    key: const Key('al_group'),
                    value: group,
                    options: [('', 'كل الأنواع', null), for (final e in groups.entries) (e.key, '${e.value}', null)],
                    onChanged: (v) {
                      setState(() => group = v);
                      ctl.refresh();
                    },
                  ),
                  if (!one)
                    FilterChips(
                      key: const Key('al_who'),
                      value: who,
                      options: const [('', 'الجميع', null), ('customers', 'عملاء مسجّلين', null), ('guests', 'زوار', null)],
                      onChanged: (v) {
                        setState(() => who = v);
                        ctl.refresh();
                      },
                    ),
                ],
              );
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.history_rounded,
              itemBuilder: (context, e) => ActivityRow(e, onChanged: ctl.refresh),
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر نشاط: ضغطة تفتح الطلب أو العميل، وضغطة على IP تفتح خياراته
class ActivityRow extends StatelessWidget {
  const ActivityRow(this.e, {super.key, this.onChanged});

  final Map<dynamic, dynamic> e;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ip = (e['ip'] ?? '').toString();
    final blocked = e['blocked'] == true;
    final order = e['order'] is Map ? (e['order']['id'] as num?)?.toInt() : null;
    final customer = e['customer'] is Map ? (e['customer']['id'] as num?)?.toInt() : null;
    final sub = [if (e['customer'] is Map) e['customer']['name'], e['device'], Fmt.date(e['at'])].where((x) => x != null && '$x'.isNotEmpty).join(' · ');
    return Card(
      key: Key('al_${e['id']}'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: ListTile(
        dense: true,
        onTap: order != null ? () => push(context, OrderDetailScreen(orderId: order)) : (customer != null ? () => push(context, CustomerDetailScreen(customerId: customer)) : null),
        leading: Icon(activityIcon(e['group']?.toString()), size: 20, color: cs.primary),
        title: Text('${e['type_ar'] ?? e['type']}${(e['label'] ?? '').toString().isNotEmpty ? ' · ${e['label']}' : ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (ip.isNotEmpty)
              InkWell(
                key: Key('al_ip_${e['id']}'),
                onTap: () => showIpSheet(context, ip, blocked: blocked, onChanged: onChanged),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    blocked ? '$ip ⛔' : ip,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: blocked ? Brand.red : cs.primary, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// العناوين المحظورة + كل العناوين اللي دخلت المتجر
class IpBlocksScreen extends StatefulWidget {
  const IpBlocksScreen({super.key});

  @override
  State<IpBlocksScreen> createState() => _IpBlocksScreenState();
}

class _IpBlocksScreenState extends State<IpBlocksScreen> with Loader {
  String tab = 'blocked';
  String q = '';
  late final PagedController ips = PagedController((page) => apiOf(context).get('admin/activity/ips', {'page': page, 'q': q}), key: 'ips');

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/ip-blocks');

  @override
  void dispose() {
    ips.dispose();
    super.dispose();
  }

  void _changed() {
    reload();
    if (ips.page > 0) ips.refresh();
  }

  Future<void> _edit(Map b) async {
    final reason = await promptText(context, 'سبب الحظر', initial: (b['reason'] ?? '').toString());
    if (reason == null || !mounted) return;
    // الخادم يحفظ السبب والملاحظات معاً: نرجّع الملاحظات كما هي حتى لا تنمسح
    if (await run(apiOf(context).put('admin/ip-blocks/${b['id']}', {'reason': reason.trim(), 'notes': b['notes']})) != null) reload();
  }

  Future<void> _unblock(Map b) async {
    if (!await confirm(context, 'إلغاء حظر ${b['ip']}؟ بيقدر يفتح المتجر من جديد.', ok: 'إلغاء الحظر') || !mounted) return;
    if (await run(apiOf(context).delete('admin/ip-blocks/${b['id']}')) != null) _changed();
  }

  Widget _blocks(Map<String, dynamic> d) {
    final blocks = ((d['blocks'] ?? []) as List).cast<Map>();
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 90),
      children: [
        if ((d['my_ip'] ?? '').toString().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text('عنوانك الحالي: ${d['my_ip']}', style: TextStyle(color: cs.outline, fontSize: 12.5)),
          ),
        if (blocks.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: EmptyView(icon: Icons.verified_user_outlined, text: 'ما فيه عناوين محظورة'),
          ),
        for (final b in blocks)
          Card(
            key: Key('ib_${b['id']}'),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    b['ip'].toString(),
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Brand.red),
                  ),
                  KV('السبب', (b['reason'] ?? '').toString().isEmpty ? '—' : b['reason'].toString()),
                  if ((b['notes'] ?? '').toString().isNotEmpty) KV('ملاحظات', b['notes'].toString()),
                  KV('محاولات الدخول بعد الحظر', '${b['attempts'] ?? 0}'),
                  KV('تاريخ الحظر', Fmt.date(b['created_at'])),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(key: Key('ib_edit_${b['id']}'), onPressed: () => _edit(b), child: const Text('تعديل السبب')),
                      OutlinedButton(key: Key('ib_del_${b['id']}'), onPressed: () => _unblock(b), child: const Text('إلغاء الحظر')),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _ips() => Column(
    children: [
      SearchField(
        hint: 'IP أو اسم العميل',
        onChanged: (v) {
          q = v;
          ips.refresh();
        },
      ),
      Expanded(
        child: PagedList(
          controller: ips,
          emptyIcon: Icons.lan_outlined,
          itemBuilder: (context, r) {
            final names = ((r['customers'] ?? []) as List).map((c) => (c as Map)['name']).join('، ');
            final fails = (r['failed_logins'] as num?)?.toInt() ?? 0;
            final blocked = r['blocked'] == true;
            return Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ListTile(
                key: Key('ipr_${r['ip']}'),
                onTap: () => showIpSheet(context, r['ip'].toString(), blocked: blocked, customers: (r['customers_count'] as num?)?.toInt(), onChanged: _changed),
                leading: Icon(blocked ? Icons.block_rounded : Icons.lan_outlined, color: blocked ? Brand.red : null),
                title: Text(r['ip'].toString(), textDirection: TextDirection.ltr, textAlign: TextAlign.end),
                subtitle: Text(
                  [if (names.isNotEmpty) names, '${r['visits']} زيارة', if (fails > 0) '⚠️ $fails دخول فاشل', Fmt.ago(r['last'])].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('حظر عناوين IP')),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('ib_add'),
      heroTag: 'ib-add',
      onPressed: () async {
        if (await blockIp(context)) _changed();
      },
      icon: const Icon(Icons.block_rounded),
      label: const Text('حظر عنوان'),
    ),
    body: Column(
      children: [
        const SizedBox(height: 8),
        FilterChips(
          key: const Key('ib_tab'),
          value: tab,
          options: [('blocked', 'المحظورة', data == null ? null : ((data!['blocks'] ?? []) as List).length), ('all', 'كل العناوين', null)],
          onChanged: (v) => setState(() => tab = v),
        ),
        Expanded(child: tab == 'blocked' ? body(_blocks) : _ips()),
      ],
    ),
  );
}
