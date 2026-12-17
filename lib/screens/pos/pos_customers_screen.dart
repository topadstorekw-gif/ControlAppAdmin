import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';
import 'sales_screen.dart';

/// عملاء المحل والآجل (منفصلون تماماً عن عملاء المتجر)
class PosCustomersScreen extends StatefulWidget {
  const PosCustomersScreen({super.key});

  @override
  State<PosCustomersScreen> createState() => _PosCustomersScreenState();
}

class _PosCustomersScreenState extends State<PosCustomersScreen> {
  String q = '';
  bool due = false;
  final selected = <int>{}; // تحديد متعدد للحذف (المالك)
  late final ctl = PagedController((page) => Pos.get(context, 'customers', {'q': q, 'page': page, if (due) 'due': 1}), key: 'customers');

  @override
  void initState() {
    super.initState();
    ctl.refresh();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _bulkDelete() async {
    final ids = selected.toList();
    if (!await confirm(context, 'حذف ${ids.length} عميل؟\nالفواتير تبقى باسمهم ورقمهم.', ok: 'حذف', danger: true) || !mounted) return;
    final r = await Pos.run(context, Pos.post(context, 'customers/bulk-delete', {'ids': ids}));
    if (r == null || !mounted) return;
    toast(r['message']?.toString() ?? 'تم الحذف');
    setState(selected.clear);
    ctl.refresh();
  }

  void _toggle(int id) => setState(() => selected.contains(id) ? selected.remove(id) : selected.add(id));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(selected.isEmpty ? 'عملاء المحل' : '${selected.length} محدد'),
      actions: [
        if (selected.isNotEmpty) IconButton(tooltip: 'إلغاء التحديد', onPressed: () => setState(selected.clear), icon: const Icon(Icons.close_rounded)),
        if (context.watch<Session>().role == 'owner')
          IconButton(
            key: const Key('pc_select_all'),
            tooltip: 'تحديد الكل',
            onPressed: () => setState(() {
              if (selected.length == ctl.items.length) {
                selected.clear();
              } else {
                selected.addAll(ctl.items.map((c) => n(c['id']).toInt()));
              }
            }),
            icon: const Icon(Icons.select_all_rounded),
          ),
        if (selected.isNotEmpty)
          IconButton(
            key: const Key('pc_bulk_delete'),
            tooltip: 'حذف',
            onPressed: _bulkDelete,
            icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
          ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('add_pos_customer'),
      onPressed: () async {
        if (await editPosCustomer(context, null) != null) ctl.refresh();
      },
      icon: const Icon(Icons.person_add_rounded),
      label: const Text('عميل جديد'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SearchField(
            hint: 'الاسم أو الجوال',
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
        ),
        FilterChips(
          options: const [('all', 'الكل', null), ('due', 'عليهم آجل', null)],
          value: due ? 'due' : 'all',
          onChanged: (v) {
            setState(() => due = v == 'due');
            ctl.refresh();
          },
        ),
        Expanded(
          child: ListenableBuilder(
            listenable: ctl,
            builder: (context, _) => PagedList(
              controller: ctl,
              emptyIcon: Icons.people_outline_rounded,
              header: n(ctl.meta['due_total']) > 0 || n(ctl.meta['no_customer_due']) > 0
                  ? Column(
                      children: [
                        if (n(ctl.meta['due_total']) > 0)
                          StatGrid([
                            StatBox('عدد العملاء', '${ctl.meta['total'] ?? 0}', icon: Icons.people_rounded, color: Brand.teal),
                            StatBox('إجمالي الآجل', money(ctl.meta['due_total']), icon: Icons.schedule_rounded, color: Brand.red),
                          ]),
                        // فواتير غير مدفوعة بيعت بدون اختيار عميل: لا تظهر تحت أي عميل
                        if (due && n(ctl.meta['no_customer_due']) > 0)
                          Card(
                            key: const Key('no_customer_due'),
                            margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                            color: Brand.red.withValues(alpha: .07),
                            child: ListTile(
                              leading: const Icon(Icons.receipt_long_rounded, color: Brand.red),
                              title: const Text('فواتير مستحقة بدون عميل', style: TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: const Text('اضغط لعرض كل الفواتير غير المدفوعة'),
                              trailing: Text(
                                money(ctl.meta['no_customer_due']),
                                style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w800),
                              ),
                              onTap: () => push(context, const SalesScreen(filter: 'due')),
                            ),
                          ),
                      ],
                    )
                  : null,
              itemBuilder: (context, c) => Card(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                color: selected.contains(n(c['id']).toInt()) ? Brand.teal.withValues(alpha: .1) : null,
                child: ListTile(
                  key: Key('pc_${c['id']}'),
                  onLongPress: context.read<Session>().role == 'owner' ? () => _toggle(n(c['id']).toInt()) : null,
                  leading: selected.isNotEmpty
                      ? Checkbox(value: selected.contains(n(c['id']).toInt()), onChanged: (_) => _toggle(n(c['id']).toInt()))
                      : CircleAvatar(
                          backgroundColor: Brand.teal.withValues(alpha: .15),
                          child: Text(
                            (c['name'] ?? '?').toString().characters.firstOrNull ?? '?',
                            style: const TextStyle(color: Brand.teal, fontWeight: FontWeight.w800),
                          ),
                        ),
                  title: Text((c['name'] ?? '').toString().isEmpty ? c['phone'].toString() : c['name'].toString()),
                  subtitle: Text('${c['phone']} · ${c['count'] ?? 0} فاتورة · ${money(c['spent'])}'),
                  trailing: n(c['due']) > 0
                      ? Text(
                          money(c['due']),
                          style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w800),
                        )
                      : null,
                  onTap: () async {
                    if (selected.isNotEmpty) return _toggle(n(c['id']).toInt());
                    await push(context, PosCustomerScreen(id: n(c['id']).toInt()));
                    ctl.refresh();
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// إضافة/تعديل عميل محل: POST customers {phone, name, email, address, notes}
Future<Map<String, dynamic>?> editPosCustomer(BuildContext context, Map<String, dynamic>? c) async {
  var phone = c?['phone']?.toString() ?? '';
  final name = TextEditingController(text: c?['name']?.toString() ?? '');
  final email = TextEditingController(text: c?['email']?.toString() ?? '');
  final address = TextEditingController(text: c?['address']?.toString() ?? '');
  final notes = TextEditingController(text: c?['notes']?.toString() ?? '');
  final ok = await sheet<bool>(
    context,
    title: c == null ? 'عميل جديد' : 'تعديل العميل',
    builder: (ctx, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c == null)
          PhoneInput(initial: phone, fieldKey: const Key('pc_phone'), onChanged: (v) => phone = v)
        else
          // العميل يُعرَف برقمه عند الخادم: تغيير الرقم ينشئ عميلاً جديداً، فالرقم هنا للعرض فقط
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'رقم الجوال', helperText: 'لتغيير الرقم أضف عميلاً جديداً بالرقم الجديد'),
              child: Text('+$phone', key: const Key('pc_phone_ro'), textDirection: TextDirection.ltr),
            ),
          ),
        Field(name, 'الاسم'),
        Field(email, 'البريد (اختياري)'),
        Field(address, 'العنوان', lines: 2),
        Field(notes, 'ملاحظات', lines: 2),
        FilledButton(key: const Key('pc_save'), onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return null;
  final r = await Pos.run(context, Pos.post(context, 'customers', {'phone': phone, 'name': name.text.trim(), 'email': email.text.trim(), 'address': address.text.trim(), 'notes': notes.text.trim()}));
  return r == null ? null : mapOf(r['customer']);
}

class PosCustomerScreen extends StatefulWidget {
  const PosCustomerScreen({super.key, required this.id});

  final int id;

  @override
  State<PosCustomerScreen> createState() => _PosCustomerScreenState();
}

class _PosCustomerScreenState extends State<PosCustomerScreen> with Loader {
  String inv = ''; // '' الكل، due غير مدفوعة، paid مدفوعة

  static bool _isDue(Map s) => s['status'] != 'void' && n(s['due']) > 0.0005;

  /// الفواتير: فلتر الكل/غير مدفوعة/مدفوعة + بطاقة لكل فاتورة بحالتها
  Widget _invoices(List<Map<String, dynamic>> sales) {
    final dueList = sales.where(_isDue).toList();
    final paidList = sales.where((s) => s['status'] != 'void' && !_isDue(s)).toList();
    final shown = inv == 'due' ? dueList : (inv == 'paid' ? paidList : sales);
    return SectionCard(
      title: 'الفواتير (${sales.length})',
      icon: Icons.receipt_long_rounded,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
      trailing: TextButton(
        onPressed: () => push(context, SalesScreen(customerId: widget.id)),
        child: const Text('الكل'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _InvStat('غير مدفوعة', dueList.length, money(dueList.fold<num>(0, (a, s) => a + n(s['due']))), Brand.red)),
              const SizedBox(width: 8),
              Expanded(child: _InvStat('مدفوعة', paidList.length, money(paidList.fold<num>(0, (a, s) => a + n(s['total']))), Brand.green)),
            ],
          ),
          const SizedBox(height: 10),
          Choice<String>(
            options: [('', 'الكل ${sales.length}', null), ('due', 'غير مدفوعة ${dueList.length}', Icons.hourglass_bottom_rounded), ('paid', 'مدفوعة ${paidList.length}', Icons.check_circle_rounded)],
            value: inv,
            onChanged: (v) => setState(() => inv = v),
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'لا توجد فواتير هنا',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            ),
          for (final s in shown.take(30))
            _InvCard(
              s,
              onTap: () async {
                await push(context, SaleDetailScreen(id: n(s['id']).toInt()));
                reload();
              },
            ),
        ],
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'customers/${widget.id}');

  Map<String, dynamic> get c => mapOf(data?['customer']).isNotEmpty ? mapOf(data?['customer']) : (data ?? {});

  @override
  Widget build(BuildContext context) {
    final due = n(c['due']);
    return Scaffold(
      appBar: AppBar(
        title: Text((c['name'] ?? '').toString().isEmpty ? 'العميل' : c['name'].toString()),
        actions: [
          if (data != null)
            IconButton(
              tooltip: 'تعديل',
              onPressed: () async {
                if (await editPosCustomer(context, c) != null) reload();
              },
              icon: const Icon(Icons.edit_rounded),
            ),
          // حذف ملف العميل (المالك) — الفواتير تبقى باسمه ورقمه
          if (data != null && context.watch<Session>().role == 'owner')
            IconButton(
              key: const Key('pc_delete'),
              tooltip: 'حذف العميل',
              onPressed: () async {
                if (!await confirm(context, 'حذف هذا العميل؟\nالفواتير تبقى باسمه ورقمه.', ok: 'حذف', danger: true) || !context.mounted) return;
                if (await Pos.run(context, Pos.delete(context, 'customers/${widget.id}')) != null && context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: body((d) {
        final pos = mapOf(c['pos']);
        final sales = listOf(d['sales'] ?? c['sales']);
        final products = listOf(d['products'] ?? c['products']);
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 40),
          children: [
            SectionCard(
              child: Column(
                children: [
                  // الجوال: الرقم المحلي + شارة رمز الدولة
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Text('الجوال', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                        const Spacer(),
                        PhoneBadge(c['phone']?.toString() ?? '', key: const Key('pc_phone_badge')),
                      ],
                    ),
                  ),
                  if ((c['email'] ?? '').toString().isNotEmpty) KV('البريد', c['email'].toString()),
                  if ((c['address'] ?? '').toString().isNotEmpty) KV('العنوان', c['address'].toString()),
                  if ((c['notes'] ?? '').toString().isNotEmpty) KV('ملاحظات', c['notes'].toString()),
                  KV('عميل منذ', Fmt.date(c['created_at'], time: false)),
                ],
              ),
            ),
            StatGrid([
              StatBox('الفواتير', '${pos['count'] ?? 0}', icon: Icons.receipt_rounded, color: Brand.teal),
              StatBox('المشتريات', money(c['total_spent'] ?? pos['total']), icon: Icons.payments_rounded, color: Brand.green),
              StatBox('آخر زيارة', Fmt.date(pos['last'], time: false), icon: Icons.event_rounded, color: Brand.blue),
              StatBox('الآجل', money(due), icon: Icons.schedule_rounded, color: due > 0 ? Brand.red : Brand.green),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (due > 0) FilledButton.icon(key: const Key('pc_pay'), onPressed: _pay, icon: const Icon(Icons.payments_rounded), label: const Text('تحصيل آجل')),
                  if (due > 0) OutlinedButton.icon(key: const Key('pc_remind'), onPressed: _remind, icon: const Icon(Icons.chat_rounded), label: const Text('تذكير واتساب')),
                  OutlinedButton.icon(
                    onPressed: () => push(context, StatementScreen(path: 'customers/${widget.id}/statement', title: 'كشف حساب ${c['name'] ?? ''}')),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('كشف الحساب'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => push(context, SalesScreen(customerId: widget.id)),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('كل الفواتير'),
                  ),
                ],
              ),
            ),
            if (sales.isNotEmpty) _invoices(sales),
            if (products.isNotEmpty)
              SectionCard(
                title: 'ماذا اشترى',
                icon: Icons.shopping_bag_outlined,
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Column(
                  children: [for (final p in products.take(20)) Line(p['name'].toString(), sub: Fmt.date(p['last'], time: false), amount: '× ${p['qty']}')],
                ),
              ),
          ],
        );
      }),
    );
  }

  Future<void> _pay() async {
    final amount = TextEditingController(text: moneyShort(c['due']).replaceAll(',', ''));
    var method = 'cash';
    final ok = await sheet<bool>(
      context,
      title: 'تحصيل من العميل',
      builder: (ctx, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Choice<String>(
            options: [
              for (final m in ['cash', 'knet', 'card', 'bank', 'link']) (m, Pos.method(m), Pos.methodIcon(m)),
            ],
            value: method,
            onChanged: (v) => set(() => method = v),
          ),
          const SizedBox(height: 12),
          Field(amount, 'المبلغ', number: true),
          FilledButton(key: const Key('pc_pay_ok'), onPressed: () => Navigator.pop(ctx, true), child: const Text('تحصيل')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final paidNow = dbl(amount.text) ?? 0;
    final before = n(c['due']);
    final phone = c['phone']?.toString(), name = c['name']?.toString();
    final r = await Pos.run(context, Pos.post(context, 'customers/${widget.id}/pay', {'method': method, 'amount': paidNow}));
    if (r == null || !mounted) return;
    reload();
    // بعد التحصيل: رسالة «تم استلام المبلغ، شكراً لك» من المتجر (مع فواتير التحصيل أو بدونها)
    final left = r['due_left'] != null ? n(r['due_left']) : before - paidNow;
    final ids = [for (final x in (r['sale_ids'] is List ? r['sale_ids'] as List : const [])) n(x).toInt()];
    if ((phone ?? '').isEmpty) return;
    await paidThanksSheet(
      context,
      path: 'customers/${widget.id}/thanks',
      name: name,
      amount: paidNow,
      askPhone: false,
      canAttach: ids.isNotEmpty,
      saleIds: ids,
      fullyPaid: left <= 0.0005,
      left: left < 0 ? 0 : left,
    );
  }

  Future<void> _remind() async {
    final r = await Pos.run(context, Pos.post(context, 'customers/${widget.id}/remind', {}), toastOk: false);
    if (r == null) return;
    if (r['wa_link'] != null) {
      await Pos.open(r['wa_link'].toString());
    } else {
      toast(r['message']?.toString() ?? 'تم إرسال التذكير.');
    }
  }
}

/// كشف حساب (عميل أو مورد): rows[{date, label/title, debit, credit, balance}]
class _InvStat extends StatelessWidget {
  const _InvStat(this.label, this.count, this.amount, this.color);

  final String label;
  final int count;
  final String amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: color.withValues(alpha: .3)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label ($count)',
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            amount,
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}

/// بطاقة فاتورة في صفحة العميل: الرقم والتاريخ والمبلغ وحالة الدفع
class _InvCard extends StatelessWidget {
  const _InvCard(this.s, {required this.onTap});

  final Map<String, dynamic> s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final voided = s['status'] == 'void';
    final due = n(s['due']);
    final isDue = !voided && due > 0.0005;
    final color = voided ? Theme.of(context).colorScheme.outline : (isDue ? Brand.red : Brand.green);
    final label = voided ? 'ملغاة' : (isDue ? (due < n(s['total']) - 0.0005 ? 'باقي ${money(due)}' : 'غير مدفوعة') : 'مدفوعة');
    return Card(
      key: Key('inv_${s['id']}'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(
                    children: [
                      Icon(voided ? Icons.block_rounded : (isDue ? Icons.hourglass_bottom_rounded : Icons.check_circle_rounded), color: color),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('#${s['number']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(Fmt.date(s['at']), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            money(s['total']),
                            style: TextStyle(fontWeight: FontWeight.w900, decoration: voided ? TextDecoration.lineThrough : null),
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                            child: Text(
                              label,
                              style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatementScreen extends StatefulWidget {
  const StatementScreen({super.key, required this.path, required this.title, this.rowsKey = 'rows'});

  final String path;
  final String title;
  final String rowsKey;

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, widget.path);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: body((d) {
      final rows = listOf(d[widget.rowsKey]);
      final cs = Theme.of(context).colorScheme;
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          if (d['balance'] != null) StatGrid([StatBox('الرصيد', money(d['balance']), icon: Icons.account_balance_wallet_rounded, color: n(d['balance']) > 0 ? Brand.red : Brand.green)], columns: 1),
          if (rows.isEmpty) const EmptyView(icon: Icons.description_outlined, text: 'لا توجد حركات'),
          for (final r in rows)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((r['label'] ?? r['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(Fmt.date(r['date'], time: false), style: TextStyle(color: cs.outline, fontSize: 12)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (n(r['debit']) > 0)
                          Text(
                            '+ ${money(r['debit'])}',
                            style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w700),
                          ),
                        if (n(r['credit']) > 0)
                          Text(
                            '- ${money(r['credit'])}',
                            style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w700),
                          ),
                        Text('الرصيد ${moneyShort(r['balance'])}', style: TextStyle(color: cs.outline, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    }),
  );
}

/// يحمّل قائمة كاملة مرة واحدة (للقوائم المنسدلة)
Future<List<Map<String, dynamic>>> loadList(BuildContext context, String path, String key, [Map<String, dynamic>? q]) async {
  try {
    return listOf((await Pos.get(context, path, q))[key]);
  } on ApiException catch (e) {
    toast(e.message, error: true);
    return [];
  }
}
