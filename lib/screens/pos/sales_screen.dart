import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';
import 'scan_screen.dart';

/// فواتير المحل: فلاتر (الكل، مدفوعة، مستحقة، عند الاستلام، ملغاة)، ربح كل فاتورة، تحديد/تحديد الكل بالمجموع
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key, this.customerId, this.filter = '', this.date, this.title});

  final int? customerId;

  /// فلتر البداية: paid | due | cod | void
  final String filter;

  /// فواتير يوم واحد (YYYY-MM-DD)
  final String? date;

  /// عنوان الصفحة (افتراضياً «فواتير المحل»)
  final String? title;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  late String filter = widget.filter;
  String q = '';
  final selected = <int>{};
  late final ctl = PagedController(
    (page) => Pos.get(context, 'sales', {
      'q': q,
      'page': page,
      'customer_id': widget.customerId,
      'date': widget.date,
      if (filter == 'void') 'status': 'void',
      if (filter == 'paid' || filter == 'due' || filter == 'cod') 'pay': filter,
    }),
    key: 'sales',
  );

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
    if (!await confirm(context, 'حذف ${ids.length} فاتورة نهائياً؟\nيرجع المخزون ولا يمكن التراجع.', ok: 'حذف نهائي', danger: true) || !mounted) return;
    final r = await Pos.run(context, Pos.post(context, 'sales/bulk-delete', {'ids': ids}));
    if (r == null || !mounted) return;
    toast(r['message']?.toString() ?? 'تم الحذف');
    setState(selected.clear);
    ctl.refresh();
  }

  void _set(String f) {
    setState(() {
      filter = f;
      selected.clear();
    });
    ctl.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ctl,
    builder: (context, _) {
      final sel = ctl.items.where((s) => selected.contains(n(s['id']).toInt())).toList();
      // net من الخادم: بعد المرتجع وبدون المنتجات الخارجية (مثل الربح والتقارير)
      final selTotal = sel.fold<num>(0, (a, s) => a + (s['net'] != null ? n(s['net']) : n(s['total']) - n(s['refunded'])));
      final selProfit = sel.fold<num>(0, (a, s) => a + n(s['profit']));
      final hasProfit = ctl.items.any((s) => s.containsKey('profit'));
      return Scaffold(
        appBar: AppBar(
          title: Text(selected.isEmpty ? (widget.title ?? 'فواتير المحل') : '${selected.length} محددة'),
          actions: [
            if (selected.isNotEmpty) IconButton(tooltip: 'إلغاء التحديد', onPressed: () => setState(selected.clear), icon: const Icon(Icons.close_rounded)),
            IconButton(
              key: const Key('select_all'),
              tooltip: 'تحديد الكل',
              onPressed: () => setState(() {
                if (selected.length == ctl.items.length) {
                  selected.clear();
                } else {
                  selected.addAll(ctl.items.map((s) => n(s['id']).toInt()));
                }
              }),
              icon: Icon(selected.isNotEmpty && selected.length == ctl.items.length ? Icons.deselect_rounded : Icons.select_all_rounded),
            ),
          ],
        ),
        bottomNavigationBar: selected.isEmpty
            ? null
            : SafeArea(
                child: Container(
                  key: const Key('selection_bar'),
                  padding: const EdgeInsets.all(14),
                  color: Brand.navy2,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${selected.length} فاتورة · ${money(selTotal)}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (hasProfit)
                        Text(
                          'الربح ${money(selProfit)}',
                          style: const TextStyle(color: Brand.gold, fontWeight: FontWeight.w800),
                        ),
                      // حذف نهائي جماعي (المالك)
                      if (context.watch<Session>().role == 'owner')
                        IconButton(
                          key: const Key('bulk_delete'),
                          tooltip: 'حذف نهائي',
                          onPressed: _bulkDelete,
                          icon: const Icon(Icons.delete_forever_rounded, color: Colors.white),
                        ),
                    ],
                  ),
                ),
              ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: SearchField(
                hint: 'رقم الفاتورة، العميل، الجوال أو IMEI',
                onScan: () => scanCode(context, title: 'امسح IMEI / السيريال'),
                onChanged: (v) {
                  q = v;
                  ctl.refresh();
                },
              ),
            ),
            FilterChips(options: const [('', 'الكل', null), ('paid', 'مدفوعة', null), ('due', 'مستحقة', null), ('cod', 'عند الاستلام', null), ('void', 'ملغاة', null)], value: filter, onChanged: _set),
            Expanded(
              child: PagedList(
                controller: ctl,
                emptyIcon: Icons.receipt_long_outlined,
                header: _summary(mapOf(ctl.meta['summary'])),
                itemBuilder: (context, s) => _SaleTile(
                  s,
                  selected: selected.contains(n(s['id']).toInt()),
                  selecting: selected.isNotEmpty,
                  onSelect: () => setState(() {
                    final id = n(s['id']).toInt();
                    selected.contains(id) ? selected.remove(id) : selected.add(id);
                  }),
                  onOpen: () async {
                    await push(context, SaleDetailScreen(id: n(s['id']).toInt()));
                    ctl.refresh();
                  },
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _summary(Map<String, dynamic> s) {
    if (s.isEmpty) return const SizedBox(height: 4);
    return StatGrid([
      StatBox('عدد الفواتير', '${s['count'] ?? 0}', icon: Icons.receipt_rounded, color: Brand.teal),
      StatBox('المبيعات', money(s['total']), icon: Icons.payments_rounded, color: Brand.green),
      if (s['profit'] != null) StatBox('الربح', money(s['profit']), icon: Icons.trending_up_rounded, color: Brand.blue),
      StatBox('مستحق', money(s['due']), icon: Icons.schedule_rounded, color: Brand.red),
    ]);
  }
}

class _SaleTile extends StatelessWidget {
  const _SaleTile(this.s, {required this.selected, required this.selecting, required this.onSelect, required this.onOpen});

  final Map<String, dynamic> s;
  final bool selected, selecting;
  final VoidCallback onSelect, onOpen;

  @override
  Widget build(BuildContext context) {
    final voided = s['status'] == 'void';
    final due = n(s['due']) > 0;
    final cod = s['cod'] == true;
    final cs = Theme.of(context).colorScheme;
    final items = (s['items'] is List ? (s['items'] as List).join('، ') : '');
    return Card(
      key: Key('sale_${s['id']}'),
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      color: selected ? Brand.teal.withValues(alpha: .1) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: selecting ? onSelect : onOpen,
        onLongPress: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (selecting)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined, color: Brand.teal),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('${s['number']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        if (voided) const StatusChip('cancelled', label: 'ملغاة', dense: true),
                        if (!voided && due) StatusChip('pending', label: cod ? 'عند الاستلام' : 'مستحقة', dense: true),
                        if (!voided && !due) const StatusChip('paid', label: 'مدفوعة', dense: true),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text([s['customer'], s['phone']].where((e) => e != null && e.toString().isNotEmpty).join(' · ').ifEmpty('بدون عميل'), style: TextStyle(color: cs.outline, fontSize: 12.5)),
                    if (items.isNotEmpty) Text(items, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                    Text('${Fmt.date(s['at'])} · ${s['who'] ?? ''}', style: TextStyle(color: cs.outline, fontSize: 11.5)),
                    for (final h in listOf(s['hits']).take(3))
                      Container(
                        key: Key('sale_hit_${s['id']}_${h['serial'] ?? h['name']}'),
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          h['serial'] != null ? '🔎 IMEI ${h['serial']}${h['name'] != null ? ' — ${h['name']}' : ''}' : '🔎 ${h['name']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.teal),
                        ),
                      ),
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
                  if (due && !voided)
                    Text(
                      'باقي ${moneyShort(s['due'])}',
                      style: const TextStyle(color: Brand.red, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  if (s['profit'] != null && !voided)
                    Text(
                      'ربح ${moneyShort(s['profit'])}',
                      style: const TextStyle(color: Brand.green, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String v) => isEmpty ? v : this;
}

/// صفحة الفاتورة: المنتجات (IMEI والكفالة)، الدفعات، تحصيل، مرتجع، إلغاء، حذف (المالك)، واتساب، PDF
class SaleDetailScreen extends StatefulWidget {
  const SaleDetailScreen({super.key, required this.id});

  final int id;

  @override
  State<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends State<SaleDetailScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'sales/${widget.id}');

  Map<String, dynamic> get sale => mapOf(data?['sale']);

  void _apply(Map<String, dynamic>? r) {
    if (r == null) return;
    if (r['sale'] is Map) {
      setState(() => data = {'sale': r['sale']});
    } else {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = context.watch<Session>().role == 'owner';
    final s = sale;
    final voided = s['status'] == 'void';
    final due = n(s['due']);
    return Scaffold(
      appBar: AppBar(
        title: Text(s['number']?.toString() ?? 'الفاتورة'),
        actions: [
          if (data != null) IconButton(tooltip: 'طباعة', onPressed: () => salePdf(context, widget.id, '${s['number']}', print: true), icon: const Icon(Icons.print_rounded)),
          if (data != null)
            PopupMenuButton<String>(
              key: const Key('sale_menu'),
              onSelected: (v) => switch (v) {
                'share' => salePdf(context, widget.id, '${s['number']}'),
                'wa' => _whatsapp(),
                'return' => _return(),
                'void' => _void(),
                'delete' => _delete(),
                'link' => Pos.open(s['receipt_url'].toString()),
                _ => null,
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'share', child: Text('مشاركة PDF')),
                const PopupMenuItem(value: 'wa', child: Text('إرسال واتساب')),
                if (s['receipt_url'] != null) const PopupMenuItem(value: 'link', child: Text('فتح رابط الإيصال')),
                if (!voided) const PopupMenuItem(value: 'return', child: Text('مرتجع')),
                if (!voided) const PopupMenuItem(value: 'void', child: Text('إلغاء الفاتورة')),
                if (owner)
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('حذف نهائي', style: TextStyle(color: Brand.red)),
                  ),
              ],
            ),
        ],
      ),
      body: body((d) {
        final items = listOf(s['items']);
        final pays = listOf(s['payments']);
        final c = mapOf(s['customer']);
        final v = mapOf(s['void']);
        final total = n(s['total']).toDouble();
        final paidAmt = n(s['paid']).toDouble();
        final progress = total <= 0 ? 1.0 : (paidAmt / total).clamp(0.0, 1.0);
        final stColor = voided ? Brand.red : (due > 0 ? Brand.amber : Brand.green);
        final stText = voided ? 'ملغاة' : (due > 0 ? 'مستحقة على العميل' : 'مدفوعة بالكامل');
        final cs = Theme.of(context).colorScheme;
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 40),
          children: [
            // رأس الفاتورة
            Container(
              key: const Key('sale_hero'),
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              decoration: BoxDecoration(
                gradient: Brand.header,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [BoxShadow(color: Brand.teal.withValues(alpha: .2), blurRadius: 20, offset: const Offset(0, 8))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .55), borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.receipt_long_rounded, color: Brand.navy),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'فاتورة بيع',
                              style: TextStyle(color: Brand.navy2, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '#${s['number'] ?? ''}',
                              style: const TextStyle(color: Brand.navy, fontSize: 17, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: stColor, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          stText,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      money(total),
                      style: const TextStyle(color: Brand.navy, fontSize: 32, fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [Fmt.date(s['completed_at'] ?? s['created_at']), if (s['cashier'] != null) 'الكاشير: ${s['cashier']}'].join('  ·  '),
                    style: const TextStyle(color: Brand.navy2, fontSize: 12.5),
                  ),
                  if (!voided) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(value: progress, minHeight: 8, backgroundColor: Colors.white.withValues(alpha: .5), color: due > 0 ? Brand.amber : Brand.green),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'المدفوع ${money(paidAmt)}',
                            style: const TextStyle(color: Brand.navy, fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (due > 0)
                          Text(
                            'المتبقي ${money(due)}',
                            style: const TextStyle(color: Brand.red, fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            // أزرار سريعة
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  _QuickAction(key: const Key('qa_print'), icon: Icons.print_rounded, label: 'طباعة', color: Brand.navy2, onTap: () => salePdf(context, widget.id, '${s['number']}', print: true)),
                  _QuickAction(key: const Key('qa_wa'), icon: Icons.chat_rounded, label: 'واتساب', color: const Color(0xFF1DA851), onTap: _whatsapp),
                  _QuickAction(key: const Key('qa_share'), icon: Icons.ios_share_rounded, label: 'مشاركة', color: Brand.teal, onTap: () => salePdf(context, widget.id, '${s['number']}')),
                  if (due > 0 && !voided)
                    _QuickAction(key: const Key('collect_btn'), icon: Icons.payments_rounded, label: 'تحصيل', color: Brand.green, onTap: _collect)
                  else if (!voided)
                    _QuickAction(key: const Key('qa_return'), icon: Icons.assignment_return_rounded, label: 'مرتجع', color: Brand.amber, onTap: _return),
                ],
              ),
            ),
            if (voided)
              SectionCard(
                title: 'الفاتورة ملغاة',
                icon: Icons.block_rounded,
                child: Text(
                  '${v['reason'] ?? ''}${v['by'] != null ? ' — ${v['by']}' : ''}',
                  style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w700),
                ),
              ),
            // العميل
            if (c.isNotEmpty)
              SectionCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: Brand.teal.withValues(alpha: .15),
                      child: Text(
                        (c['name'] ?? '؟').toString().trim().isEmpty ? '؟' : c['name'].toString().trim().characters.first,
                        style: const TextStyle(color: Brand.teal, fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${c['name'] ?? 'عميل'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                          if ((c['phone'] ?? '').toString().isNotEmpty)
                            Text(
                              '+${c['phone']}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(color: cs.outline, fontWeight: FontWeight.w600),
                            ),
                          if ((c['address'] ?? '').toString().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.location_on_outlined, size: 16, color: cs.outline),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(c['address'].toString(), style: TextStyle(fontSize: 12.5, color: cs.outline)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if ((c['phone'] ?? '').toString().isNotEmpty) IconButton.filledTonal(onPressed: () => Pos.open('tel:+${c['phone']}'), icon: const Icon(Icons.call_rounded)),
                  ],
                ),
              ),
            // المنتجات والمجاميع بشكل الإيصال
            SectionCard(
              title: 'المنتجات (${items.length})',
              icon: Icons.shopping_bag_outlined,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var k = 0; k < items.length; k++) ...[if (k > 0) const _Dashed(), _ItemRow(items[k])],
                  const _Dashed(),
                  KV('المجموع', money(s['subtotal'])),
                  if (n(s['discount']) > 0) KV('الخصم', '- ${money(s['discount'])}', valueColor: Brand.green),
                  if ((s['discount_reason'] ?? '').toString().isNotEmpty) KV('سبب الخصم', s['discount_reason'].toString()),
                  if (n(s['delivery_fee']) > 0) ...[KV('المنتجات', money(n(s['total']) - n(s['delivery_fee']))), KV('🛵 التوصيل', money(s['delivery_fee']), key: const Key('sale_delivery_fee'))],
                  if (n(s['rounding']) != 0) KV('التقريب', money(s['rounding'])),
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: Brand.yellow.withValues(alpha: .22), borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                        Text(money(total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                      ],
                    ),
                  ),
                  KV('المدفوع', money(paidAmt)),
                  if (n(s['change']) > 0) KV('الباقي للعميل', money(s['change'])),
                  if (n(s['refunded']) > 0) KV('المرتجع', money(s['refunded']), valueColor: Brand.red),
                  if (due > 0) KV('المستحق', money(due), valueColor: Brand.red, bold: true),
                  if (n(s['saved']) > 0) KV('وفّر العميل', money(s['saved']), valueColor: Brand.green),
                  if ((s['note'] ?? '').toString().isNotEmpty) KV('ملاحظة', s['note'].toString()),
                ],
              ),
            ),
            if (s['profit'] != null)
              SectionCard(
                title: 'الربح',
                icon: Icons.trending_up_rounded,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: StatBox('التكلفة', money(s['cost']), color: Brand.slate)),
                        const SizedBox(width: 8),
                        Expanded(child: StatBox(s['delivery_cost'] != null ? 'الربح بعد التوصيل' : 'الربح', money(s['profit']), color: n(s['profit']) < 0 ? Brand.red : Brand.green)),
                      ],
                    ),
                    if (s['delivery_cost'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: KV('🛵 أجرة المندوب (عليك)', '- ${money(s['delivery_cost'])}', valueColor: Brand.red, key: const Key('sale_delivery_cost')),
                      ),
                  ],
                ),
              ),
            if (pays.isNotEmpty)
              SectionCard(
                title: 'الدفعات',
                icon: Icons.payments_outlined,
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Column(
                  children: [
                    for (final p in pays)
                      Line(
                        p['method_label']?.toString() ?? Pos.method(p['method']),
                        leading: CircleAvatar(
                          backgroundColor: (p['kind'] == 'refund' ? Brand.red : Brand.teal).withValues(alpha: .12),
                          child: Icon(Pos.methodIcon(p['method'].toString()), color: p['kind'] == 'refund' ? Brand.red : Brand.teal, size: 20),
                        ),
                        sub: [Fmt.date(p['at']), p['cashier'], if ((p['ref'] ?? '').toString().isNotEmpty) '#${p['ref']}', if (p['kind'] == 'refund') 'مرتجع'].whereType<Object>().join(' · '),
                        amount: money(p['amount']),
                        amountColor: p['kind'] == 'refund' ? Brand.red : null,
                      ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }

  Future<void> _collect() async {
    final amount = TextEditingController(text: moneyShort(sale['due']).replaceAll(',', ''));
    final ref = TextEditingController();
    var method = 'cash';
    final ok = await sheet<bool>(
      context,
      title: 'تحصيل المبلغ',
      builder: (c, set) => Column(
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
          Field(ref, 'رقم العملية (اختياري)'),
          FilledButton(key: const Key('collect_ok'), onPressed: () => Navigator.pop(c, true), child: const Text('تحصيل')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final paidNow = dbl(amount.text) ?? 0;
    final r = await Pos.run(context, Pos.post(context, 'sales/${widget.id}/pay', {'method': method, 'amount': paidNow, if (ref.text.trim().isNotEmpty) 'ref': ref.text.trim()}));
    _apply(r);
    if (r == null || !mounted) return;
    // صارت الفاتورة مدفوعة: رسالة «تم الدفع، شكراً لك» مع الفاتورة أو بدونها
    final s = r['sale'] is Map ? mapOf(r['sale']) : sale;
    if (r['sale'] is Map && n(s['due']) <= 0.0005) {
      final c = mapOf(s['customer']);
      await paidThanksSheet(context, path: 'sales/${widget.id}/thanks', phone: c['phone']?.toString(), name: c['name']?.toString(), amount: paidNow, number: s['number']?.toString());
    }
  }

  Future<void> _void() async {
    final reason = await promptText(context, 'سبب إلغاء الفاتورة', hint: '3 أحرف على الأقل');
    if (reason == null || !mounted) return;
    _apply(await Pos.run(context, Pos.post(context, 'sales/${widget.id}/void', {'reason': reason})));
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'حذف الفاتورة نهائياً؟ ترجع الكميات للمخزون ولا يمكن التراجع.', ok: 'حذف نهائي', danger: true) || !mounted) return;
    final r = await Pos.run(context, Pos.delete(context, 'sales/${widget.id}'));
    if (r != null && mounted) Navigator.pop(context);
  }

  Future<void> _whatsapp() async {
    var phone = (mapOf(sale['customer'])['phone'] ?? '').toString();
    var paper = '80';
    final ok = await sheet<bool>(
      context,
      title: 'إرسال الفاتورة على واتساب',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('حجم الفاتورة', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          PaperChoice(value: paper, onChanged: (v) => set(() => paper = v)),
          const SizedBox(height: 12),
          PhoneInput(initial: phone, label: 'جوال العميل', onChanged: (v) => phone = v),
          FilledButton.icon(key: const Key('wa_send'), onPressed: () => Navigator.pop(c, true), icon: const Icon(Icons.send_rounded), label: const Text('إرسال')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await sendSaleWhatsapp(context, widget.id, phone, paper);
  }

  Future<void> _return() async {
    final items = listOf(sale['items']).where((i) => n(i['qty']) - n(i['returned_qty']) > 0).toList();
    if (items.isEmpty) {
      toast('لا توجد كميات للإرجاع.', error: true);
      return;
    }
    final qty = {for (final i in items) n(i['id']).toInt(): 0};
    final damaged = <int>{};
    final reason = TextEditingController();
    var method = 'cash';
    final ok = await sheet<bool>(
      context,
      title: 'مرتجع',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final i in items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Row(
                      children: [
                        Text('المتاح ${n(i['qty']) - n(i['returned_qty'])}'),
                        const Spacer(),
                        IconButton(
                          onPressed: qty[n(i['id']).toInt()]! > 0 ? () => set(() => qty[n(i['id']).toInt()] = qty[n(i['id']).toInt()]! - 1) : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text(
                          '${qty[n(i['id']).toInt()]}',
                          key: Key('ret_qty_${i['id']}'),
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                        IconButton(
                          key: Key('ret_plus_${i['id']}'),
                          onPressed: qty[n(i['id']).toInt()]! < n(i['qty']) - n(i['returned_qty']) ? () => set(() => qty[n(i['id']).toInt()] = qty[n(i['id']).toInt()]! + 1) : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: damaged.contains(n(i['id']).toInt()),
                      onChanged: (v) => set(() => v == true ? damaged.add(n(i['id']).toInt()) : damaged.remove(n(i['id']).toInt())),
                      title: const Text('تالف (لا يرجع للمخزون)'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          const Text('طريقة إرجاع المبلغ'),
          const SizedBox(height: 6),
          Choice<String>(
            options: [
              for (final m in ['cash', 'knet', 'card', 'bank', 'link']) (m, Pos.method(m), null),
            ],
            value: method,
            onChanged: (v) => set(() => method = v),
          ),
          const SizedBox(height: 10),
          Field(reason, 'السبب'),
          FilledButton(key: const Key('return_ok'), onPressed: () => Navigator.pop(c, true), child: const Text('تسجيل المرتجع')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final lines = [
      for (final e in qty.entries)
        if (e.value > 0) {'item_id': e.key, 'qty': e.value, 'damaged': damaged.contains(e.key)},
    ];
    if (lines.isEmpty) return;
    _apply(await Pos.run(context, Pos.post(context, 'sales/${widget.id}/return', {'items': lines, 'method': method, if (reason.text.trim().isNotEmpty) 'reason': reason.text.trim()})));
  }
}

/// سطر منتج في الفاتورة: IMEI تحت كل منتج + شارة الكفالة (خضراء داخل المدة)
/// زر سريع دائري في رأس الفاتورة
class _QuickAction extends StatelessWidget {
  const _QuickAction({super.key, required this.icon, required this.label, required this.color, required this.onTap});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), shape: BoxShape.circle),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    ),
  );
}

/// خط متقطع مثل الإيصال
class _Dashed extends StatelessWidget {
  const _Dashed();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        children: [for (var i = 0; i < (box.maxWidth / 9).floor(); i++) Container(width: 5, height: 1.4, margin: const EdgeInsets.only(right: 4), color: Theme.of(context).colorScheme.outlineVariant)],
      ),
    ),
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.i);

  final Map<String, dynamic> i;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final serials = (i['serials'] is List ? i['serials'] as List : const []).map((e) => e is Map ? (e['serial'] ?? '').toString() : e.toString()).where((e) => e.isNotEmpty).toList();
    final until = i['warranty_until']?.toString();
    final months = n(i['warranty_months']).toInt();
    final inWarranty = until != null && (DateTime.tryParse(until)?.isAfter(DateTime.now().subtract(const Duration(days: 1))) ?? false);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetImage(i['image']?.toString(), size: 52),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text([i['name'], i['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — '), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  '${i['qty']} × ${money(i['unit_price'])}${n(i['discount']) > 0 ? ' · خصم ${moneyShort(i['discount'])}' : ''}${n(i['returned_qty']) > 0 ? ' · مرتجع ${i['returned_qty']}' : ''}',
                  style: TextStyle(fontSize: 12.5, color: cs.outline),
                ),
                for (final sn in serials)
                  Text(
                    'IMEI: $sn',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                if (until != null && months > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: (inWarranty ? Brand.green : cs.outline).withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      'كفالة $months شهر · من ${Fmt.date(i['warranty_start'], time: false)} إلى ${Fmt.date(until, time: false)}',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: inWarranty ? Brand.green : cs.outline),
                    ),
                  ),
                if ((i['note'] ?? '').toString().isNotEmpty) Text(i['note'].toString(), style: TextStyle(fontSize: 12, color: cs.outline)),
              ],
            ),
          ),
          Text(money(i['line_total']), style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
