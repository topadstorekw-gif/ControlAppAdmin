import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';

/// فواتير المحل: فلاتر (الكل، مدفوعة، مستحقة، عند الاستلام، ملغاة)، ربح كل فاتورة، تحديد/تحديد الكل بالمجموع
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key, this.customerId});

  final int? customerId;

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  String filter = '';
  String q = '';
  final selected = <int>{};
  late final ctl = PagedController(
    (page) => Pos.get(context, 'sales', {
      'q': q,
      'page': page,
      'customer_id': widget.customerId,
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
      final selTotal = sel.fold<num>(0, (a, s) => a + n(s['total']) - n(s['refunded']));
      final selProfit = sel.fold<num>(0, (a, s) => a + n(s['profit']));
      final hasProfit = ctl.items.any((s) => s.containsKey('profit'));
      return Scaffold(
        appBar: AppBar(
          title: Text(selected.isEmpty ? 'فواتير المحل' : '${selected.length} محددة'),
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
                    ],
                  ),
                ),
              ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: SearchField(
                hint: 'رقم الفاتورة، العميل، الجوال',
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
          if (data != null) IconButton(tooltip: 'طباعة', onPressed: () => Pos.pdf(context, 'sales/${widget.id}/pdf', '${s['number']}.pdf', print: true), icon: const Icon(Icons.print_rounded)),
          if (data != null)
            PopupMenuButton<String>(
              key: const Key('sale_menu'),
              onSelected: (v) => switch (v) {
                'share' => Pos.pdf(context, 'sales/${widget.id}/pdf', '${s['number']}.pdf'),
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
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 40),
          children: [
            SectionCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(money(s['total']), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                      ),
                      if (voided) const StatusChip('cancelled', label: 'ملغاة') else if (due > 0) const StatusChip('pending', label: 'مستحقة') else const StatusChip('paid', label: 'مدفوعة'),
                    ],
                  ),
                  KV('التاريخ', Fmt.date(s['completed_at'] ?? s['created_at'])),
                  KV('الكاشير', '${s['cashier'] ?? '—'}'),
                  if (c.isNotEmpty) KV('العميل', [c['name'], c['phone']].where((e) => e != null && e.toString().isNotEmpty).join(' · ')),
                  if ((c['address'] ?? '').toString().isNotEmpty) KV('العنوان', c['address'].toString()),
                  if ((s['note'] ?? '').toString().isNotEmpty) KV('ملاحظة', s['note'].toString()),
                  if (voided) KV('سبب الإلغاء', '${v['reason'] ?? ''} (${v['by'] ?? ''})', valueColor: Brand.red),
                ],
              ),
            ),
            if (due > 0 && !voided)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: FilledButton.icon(
                  key: const Key('collect_btn'),
                  style: FilledButton.styleFrom(backgroundColor: Brand.green, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
                  onPressed: _collect,
                  icon: const Icon(Icons.payments_rounded),
                  label: Text('تحصيل ${money(due)}'),
                ),
              ),
            SectionCard(
              title: 'المنتجات',
              icon: Icons.inventory_2_rounded,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Column(children: [for (final i in items) _ItemRow(i)]),
            ),
            SectionCard(
              child: Column(
                children: [
                  KV('المجموع', money(s['subtotal'])),
                  if (n(s['discount']) > 0) KV('الخصم', '- ${money(s['discount'])}', valueColor: Brand.green),
                  if ((s['discount_reason'] ?? '').toString().isNotEmpty) KV('سبب الخصم', s['discount_reason'].toString()),
                  if (n(s['rounding']) != 0) KV('التقريب', money(s['rounding'])),
                  KV('الإجمالي', money(s['total']), bold: true),
                  KV('المدفوع', money(s['paid'])),
                  if (n(s['change']) > 0) KV('الباقي للعميل', money(s['change'])),
                  if (n(s['refunded']) > 0) KV('المرتجع', money(s['refunded']), valueColor: Brand.red),
                  if (due > 0) KV('المستحق', money(due), valueColor: Brand.red, bold: true),
                  if (n(s['saved']) > 0) KV('وفّر العميل', money(s['saved']), valueColor: Brand.green),
                  if (s['profit'] != null) ...[const Divider(), KV('التكلفة', money(s['cost'])), KV('الربح', money(s['profit']), valueColor: Brand.green, bold: true)],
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
                        leading: Icon(Pos.methodIcon(p['method'].toString()), color: Brand.teal),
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
    _apply(await Pos.run(context, Pos.post(context, 'sales/${widget.id}/pay', {'method': method, 'amount': dbl(amount.text) ?? 0, if (ref.text.trim().isNotEmpty) 'ref': ref.text.trim()})));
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
    final phone = TextEditingController(text: mapOf(sale['customer'])['phone']?.toString() ?? '');
    var pdf = true;
    final ok = await sheet<bool>(
      context,
      title: 'إرسال الفاتورة على واتساب',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(phone, 'رقم الجوال', phone: true),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: pdf, onChanged: (v) => set(() => pdf = v), title: const Text('إرفاق PDF')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('إرسال')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await Pos.run(context, Pos.post(context, 'sales/${widget.id}/whatsapp', {if (phone.text.trim().isNotEmpty) 'phone': phone.text.trim(), 'pdf': pdf}), toastOk: false);
    if (r == null) return;
    if (r['wa_link'] != null) {
      await Pos.open(r['wa_link'].toString());
    } else {
      toast(r['message']?.toString() ?? 'تم الإرسال.');
    }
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
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NetImage(i['image']?.toString(), size: 48),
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
