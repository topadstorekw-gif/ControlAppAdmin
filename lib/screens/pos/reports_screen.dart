import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../orders_screen.dart';
import 'expenses_screen.dart';
import 'pos_core.dart';
import 'pos_customers_screen.dart';
import 'sales_screen.dart';
import 'stock_screen.dart';

/// فترة من/إلى (الافتراضي: من أول الشهر لليوم)
typedef Range = ({String from, String to});

Range monthRange() {
  final t = today();
  return (from: '${t.substring(0, 8)}01', to: t);
}

/// الربح بعد التوصيل = ربح المنتجات + (رسوم التوصيل − أجرة المندوب) — نفس رقم لوحة الويب
num profitAfterDelivery(Map d) => n(d['gross_profit']) + n(mapOf(d['delivery'])['net']);

Color _sign(num v) => v < 0 ? Brand.red : Brand.green;

/// تقارير الشركة (مختصرة مثل لوحة الويب): رأس المال، الأرباح، حسب المنتج، حسب الفاتورة، المستحقات، حركة المخزون
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.initial = 0});

  final int initial;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> with SingleTickerProviderStateMixin {
  static const _tabs = ['رأس المال', 'رأس المال حسب المنتج', 'الأرباح', 'حسب المنتج', 'حسب الفاتورة', 'المستحقات', 'حركة المخزون'];
  static const _ranged = {2, 3, 4, 6};
  late final tabs = TabController(length: _tabs.length, vsync: this, initialIndex: widget.initial)..addListener(() => setState(() {}));
  Range range = monthRange();

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('تقارير الشركة'),
      bottom: TabBar(
        controller: tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [for (final t in _tabs) Tab(text: t)],
      ),
    ),
    body: Column(
      children: [
        if (_ranged.contains(tabs.index)) DateRangeBar(value: range, onChanged: (r) => setState(() => range = r)),
        Expanded(
          child: TabBarView(
            controller: tabs,
            children: [
              const _Capital(),
              const CapitalProducts(),
              _Profit(range: range),
              _Products(range: range),
              _Invoices(range: range),
              const _Dues(),
              MovesView(from: range.from, to: range.to),
            ],
          ),
        ),
      ],
    ),
  );
}

/// التاريخ من / إلى
class DateRangeBar extends StatelessWidget {
  const DateRangeBar({super.key, required this.value, required this.onChanged});

  final Range value;
  final ValueChanged<Range> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget box(String label, String v, Key key, void Function(String) set) => Expanded(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await pickDate(context, v);
          if (d != null) set(d);
        },
        child: InputDecorator(
          decoration: InputDecoration(labelText: label, isDense: true, prefixIcon: const Icon(Icons.event_rounded, size: 20)),
          child: Text(v, textDirection: TextDirection.ltr, textAlign: TextAlign.start),
        ),
      ),
    );
    void emit(String f, String t) => onChanged(f.compareTo(t) <= 0 ? (from: f, to: t) : (from: t, to: f));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [box('من', value.from, const Key('range_from'), (d) => emit(d, value.to)), const SizedBox(width: 10), box('إلى', value.to, const Key('range_to'), (d) => emit(value.from, d))],
      ),
    );
  }
}

/// معادلة كبيرة: صندوق ملوّن
class _EqBox extends StatelessWidget {
  const _EqBox(this.label, this.value, this.sub, this.color, {super.key});

  final String label, value, sub;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: color.withValues(alpha: .25)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 22),
          ),
        ),
        Text(sub, style: const TextStyle(fontSize: 11.5)),
      ],
    ),
  );
}

Widget _warn(String text) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
  child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .1), borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        const Icon(Icons.warning_amber_rounded, color: Brand.amber),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: Brand.amber, fontSize: 13)),
        ),
      ],
    ),
  ),
);

Widget _empty(String text, IconData icon) => ListView(
  children: [
    const SizedBox(height: 60),
    EmptyView(icon: icon, text: text),
  ],
);

/// تبويب بفترة: يعيد التحميل عند تغيير التاريخ
mixin _RangeReload<T extends StatefulWidget> on State<T>, Loader<T> {
  Range get range;
  Range? _last;

  @override
  void didUpdateWidget(T old) {
    super.didUpdateWidget(old);
    if (_last != null && _last != range) {
      _last = range;
      setState(() => data = null);
      reload();
    }
  }

  Map<String, String> get rq {
    _last = range;
    return {'from': range.from, 'to': range.to};
  }
}

// ===== رأس المال: البضاعة الموجودة بسعر التكلفة =====
class _Capital extends StatefulWidget {
  const _Capital();

  @override
  State<_Capital> createState() => _CapitalState();
}

class _CapitalState extends State<_Capital> with Loader, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/capital');

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((d) {
      final inv = mapOf(d['inventory']);
      final e = mapOf(d['equity']);
      return ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              key: const Key('capital_box'),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(gradient: Brand.header, borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  const Text(
                    'رأس المال',
                    style: TextStyle(color: Brand.navy, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    money(e['capital'] ?? inv['cost_value']),
                    style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w900, fontSize: 28),
                  ),
                  const Text('البضاعة الموجودة بسعر التكلفة', style: TextStyle(color: Brand.navy, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text(
                    '${inv['units'] ?? 0} قطعة (${inv['items'] ?? 0} صنف)',
                    style: const TextStyle(color: Brand.navy, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
          if (n(inv['missing_cost']) > 0) _warn('${inv['missing_cost']} منتج بدون سعر تكلفة — رأس المال أقل من الحقيقة. أضف التكلفة من صفحة المنتجات.'),
        ],
      );
    });
  }
}

// ===== رأس المال حسب المنتج: المنتج، الكمية، سعر الشراء، المجموع + المجموع النهائي (يشمل المخفي والمستعمل) =====

class CapitalProducts extends StatefulWidget {
  const CapitalProducts({super.key});

  @override
  State<CapitalProducts> createState() => _CapitalProductsState();
}

class _CapitalProductsState extends State<CapitalProducts> with Loader, AutomaticKeepAliveClientMixin {
  String kind = 'all', q = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/capital-products');

  static const _num = TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()]);

  Widget _row(List<Widget> cells, {Key? key, Color? color, EdgeInsets pad = const EdgeInsets.symmetric(horizontal: 12, vertical: 8)}) => Container(
    key: key,
    color: color,
    padding: pad,
    child: Row(
      children: [
        Expanded(flex: 10, child: cells[0]),
        Expanded(flex: 3, child: Center(child: cells[1])),
        Expanded(flex: 5, child: Center(child: cells[2])),
        Expanded(
          flex: 5,
          child: Align(alignment: AlignmentDirectional.centerEnd, child: cells[3]),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs = Theme.of(context).colorScheme;
    return body((d) {
      final all = ((d['items'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final nq = NumInput.norm(q).trim().toLowerCase();
      final items = all
          .where((i) => kind == 'all' || (kind == 'used') == (i['used'] == true))
          .where((i) => nq.isEmpty || '${i['name']} ${i['variant'] ?? ''} ${i['ram'] ?? ''}'.toLowerCase().contains(nq))
          .toList();
      final total = items.fold<num>(0, (a, i) => a + n(i['capital']));
      final units = items.fold<num>(0, (a, i) => a + n(i['qty']));
      final hasUsed = all.any((i) => i['used'] == true);
      const head = TextStyle(fontSize: 12, fontWeight: FontWeight.w800);
      return Column(
        children: [
          SearchField(hint: 'ابحث عن منتج', onChanged: (v) => setState(() => q = v)),
          if (hasUsed)
            FilterChips(
              key: const Key('cp_kind'),
              value: kind,
              options: [('all', 'الكل', null), ('new', 'المنتجات', null), ('used', 'الأجهزة المستعملة', null)],
              onChanged: (v) => setState(() => kind = v),
            ),
          if (n(d['missing_cost']) > 0) _warn('${d['missing_cost']} منتج بدون سعر شراء — مجموعه 0 ورأس المال أقل من الحقيقة.'),
          _row(const [Text('المنتج', style: head), Text('الكمية', style: head), Text('سعر الشراء', style: head), Text('المجموع', style: head)], color: cs.surfaceContainerHighest),
          Expanded(
            child: items.isEmpty
                ? const EmptyView(icon: Icons.inventory_2_outlined, text: 'لا توجد بضاعة')
                : RefreshIndicator(
                    onRefresh: reload,
                    child: ListView.separated(
                      key: const Key('cp_list'),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, k) {
                        final i = items[k];
                        final sub = [if ((i['variant'] ?? '').toString().isNotEmpty) i['variant'], if ((i['ram'] ?? '').toString().isNotEmpty) i['ram']].join(' · ');
                        return _row(key: Key('cp_${i['id']}_$k'), [
                          Row(
                            children: [
                              NetImage(i['image']?.toString(), size: 34, radius: 8),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      i['name']?.toString() ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                    ),
                                    if (i['used'] == true || sub.isNotEmpty)
                                      Text(
                                        [if (i['used'] == true) 'مستعمل', if (sub.isNotEmpty) sub].join(' · '),
                                        style: TextStyle(fontSize: 11, color: i['used'] == true ? Brand.purple : cs.outline),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Text('${i['qty'] ?? 0}', style: _num.copyWith(fontWeight: FontWeight.w700)),
                          i['cost'] == null ? const Text('—', style: TextStyle(color: Brand.red)) : Text(moneyShort(i['cost']), style: _num),
                          Text(moneyShort(i['capital']), style: _num.copyWith(fontWeight: FontWeight.w800)),
                        ]);
                      },
                    ),
                  ),
          ),
          // المجموع النهائي
          Container(
            key: const Key('cp_total'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(gradient: Brand.header),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kind == 'used' ? 'رأس مال المستعمل' : (kind == 'new' ? 'رأس مال المنتجات' : 'المجموع النهائي لرأس المال'),
                          style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${items.length} صنف · $units قطعة${kind == 'all' && n(d['used_total']) > 0 ? ' · منها مستعمل ${money(d['used_total'])}' : ''}',
                          style: const TextStyle(color: Brand.navy, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    money(total),
                    style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w900, fontSize: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }
}

// ===== الأرباح: الربح − المصاريف = الصافي =====
class _Profit extends StatefulWidget {
  const _Profit({required this.range});

  final Range range;

  @override
  State<_Profit> createState() => _ProfitState();
}

class _ProfitState extends State<_Profit> with Loader, _RangeReload, AutomaticKeepAliveClientMixin {
  @override
  Range get range => widget.range;

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/profit', rq);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((p) {
      final op = profitAfterDelivery(p);
      final dl = mapOf(p['delivery']);
      final spent = n(p['expenses']) + n(p['fees']);
      final net = n(p['net_profit']);
      final cats = listOf(p['expenses_by_category']);
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _EqBox('الربح', money(op), 'من ${p['orders'] ?? 0} فاتورة وطلب', Brand.green)),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text('−', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                    ),
                    Expanded(child: _EqBox('المصاريف', money(spent), 'إيجار، رواتب، …', Brand.red)),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Text('=', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                ),
                SizedBox(
                  width: double.infinity,
                  child: _EqBox(net < 0 ? 'خسارة' : 'الصافي لك', money(net.abs()), 'د.ك', net < 0 ? Brand.red : Brand.teal, key: const Key('net_profit')),
                ),
              ],
            ),
          ),
          if (n(p['missing_cost']) > 0) _warn('${p['missing_cost']} صنف مباع بدون تكلفة — الربح غير دقيق. أضف التكلفة من صفحة المنتجات.'),
          SectionCard(
            title: 'كيف طلع الربح؟',
            icon: Icons.calculate_rounded,
            child: Column(
              children: [
                KV('المبيعات', money(p['revenue'])),
                KV('تكلفة البضاعة', money(-n(p['cogs']))),
                if (n(dl['count']) > 0) KV('أجرة المندوب والشحن', money(-n(dl['cost']))),
                const Divider(),
                KV('الربح', money(op), bold: true, valueColor: _sign(op)),
              ],
            ),
          ),
          SectionCard(
            title: 'المصاريف',
            icon: Icons.money_off_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (spent > 0.0005) ...[
                  for (final c in cats) KV(c['name'].toString(), money(c['amount'])),
                  if (n(p['fees']) > 0.0005) KV('عمولات كي نت والبطاقات', money(p['fees'])),
                  const Divider(),
                  KV('المجموع', money(spent), bold: true),
                ] else
                  const Text('لا توجد مصاريف في هذه الفترة.'),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const Key('go_expenses'),
                  onPressed: () async {
                    await push(context, const ExpensesScreen());
                    reload();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('إضافة / إدارة المصاريف'),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }
}

// ===== الربح حسب المنتج =====
class _Products extends StatefulWidget {
  const _Products({required this.range});

  final Range range;

  @override
  State<_Products> createState() => _ProductsState();
}

class _ProductsState extends State<_Products> with Loader, _RangeReload, AutomaticKeepAliveClientMixin {
  @override
  Range get range => widget.range;

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/breakdown', {...rq, 'by': 'product'});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((d) {
      final rows = listOf(d['rows'])..sort((a, b) => n(b['profit']).compareTo(n(a['profit'])));
      if (rows.isEmpty) return _empty('لا توجد مبيعات في هذه الفترة', Icons.bar_chart_rounded);
      final sum = rows.fold<num>(0, (a, r) => a + n(r['profit']));
      return ListView(
        padding: const EdgeInsets.only(top: 6, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(child: Text('${rows.length} منتج')),
                Text(
                  'ربح ${money(sum)}',
                  style: TextStyle(fontWeight: FontWeight.w900, color: _sign(sum)),
                ),
              ],
            ),
          ),
          for (final r in rows)
            Card(
              key: Key('rp_${r['id']}'),
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                leading: NetImage(r['image']?.toString(), size: 44),
                title: Text(
                  r['name'].toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('${r['qty']} قطعة · مبيعات ${moneyShort(r['revenue'])}${r['no_cost'] == true ? ' · بدون تكلفة' : ''}', style: const TextStyle(fontSize: 12)),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      money(r['profit']),
                      style: TextStyle(fontWeight: FontWeight.w900, color: _sign(n(r['profit']))),
                    ),
                    Text('ربح${r['margin'] != null ? ' · ${r['margin']}%' : ''}', style: const TextStyle(fontSize: 11.5)),
                  ],
                ),
                onTap: r['id'] == null ? null : () => push(context, ProductSalesScreen(productId: n(r['id']).toInt(), range: range)),
              ),
            ),
        ],
      );
    });
  }
}

// ===== الربح حسب الفاتورة =====
class _Invoices extends StatefulWidget {
  const _Invoices({required this.range});

  final Range range;

  @override
  State<_Invoices> createState() => _InvoicesState();
}

class _InvoicesState extends State<_Invoices> with AutomaticKeepAliveClientMixin {
  late final ctl = PagedController((page) => Pos.get(context, 'reports/invoices', {'from': widget.range.from, 'to': widget.range.to, 'source': 'all', 'page': page}), key: 'invoices');

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    ctl.refresh();
  }

  @override
  void didUpdateWidget(_Invoices old) {
    super.didUpdateWidget(old);
    if (old.range != widget.range) ctl.refresh();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        ListenableBuilder(
          listenable: ctl,
          builder: (context, _) => ctl.meta['total'] == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Align(alignment: AlignmentDirectional.centerStart, child: Text('${ctl.meta['total']} فاتورة وطلب')),
                ),
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            emptyIcon: Icons.receipt_long_outlined,
            itemBuilder: (context, x) {
              final pos = x['src'] == 'pos';
              final pr = n(x['profit']);
              return Card(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: ListTile(
                  leading: IconBox(pos ? Icons.storefront_rounded : Icons.shopping_bag_rounded, color: pos ? Brand.teal : Brand.blue),
                  title: Text(
                    '${x['number'] ?? '#${x['id']}'}',
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.start,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text([pos ? 'المحل' : 'المتجر', if ((x['customer'] ?? '').toString().isNotEmpty) x['customer'], Fmt.date(x['at'])].join(' · '), style: const TextStyle(fontSize: 12)),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(pr),
                        style: TextStyle(fontWeight: FontWeight.w900, color: _sign(pr)),
                      ),
                      Text('ربح · من ${moneyShort(x['revenue'])}', style: const TextStyle(fontSize: 11.5)),
                    ],
                  ),
                  onTap: () => push(context, pos ? SaleDetailScreen(id: n(x['id']).toInt()) : OrderDetailScreen(orderId: n(x['id']).toInt())),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ===== المستحقات على العملاء (الآن) =====
class _Dues extends StatefulWidget {
  const _Dues();

  @override
  State<_Dues> createState() => _DuesState();
}

class _DuesState extends State<_Dues> with Loader, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'customers', {'due': 1});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((d) {
      final cs = listOf(d['customers']);
      final noCust = n(d['no_customer_due']);
      final total = n(d['due_total']) + noCust;
      return ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: _EqBox('المستحق على العملاء', money(total), 'فلوس لك لم تُدفع بعد', Brand.red, key: const Key('dues_total')),
          ),
          if (cs.isEmpty && noCust <= 0.0005) const EmptyView(icon: Icons.thumb_up_alt_rounded, text: 'لا توجد مستحقات — كل العملاء دافعين 👍'),
          for (final c in cs)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                leading: const IconBox(Icons.person_rounded, color: Brand.red),
                title: Text((c['name'] ?? c['phone'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${c['phone'] ?? ''}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                trailing: Text(
                  money(c['due']),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.red),
                ),
                onTap: () async {
                  await push(context, PosCustomerScreen(id: n(c['id']).toInt()));
                  reload();
                },
              ),
            ),
          if (noCust > 0.0005)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                leading: const IconBox(Icons.receipt_long_rounded, color: Brand.amber),
                title: const Text('فواتير بدون اسم عميل', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('عرض الفواتير المستحقة'),
                trailing: Text(
                  money(noCust),
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.red),
                ),
                onTap: () => push(context, const SalesScreen(filter: 'due', title: 'الفواتير المستحقة')),
              ),
            ),
          if (n(d['pages']) > 1)
            Padding(
              padding: const EdgeInsets.all(12),
              child: OutlinedButton(onPressed: () => push(context, const PosCustomersScreen()), child: const Text('عرض الكل')),
            ),
        ],
      );
    });
  }
}

// ===== مبيعات منتج واحد (المحل + الأونلاين) =====
class ProductSalesScreen extends StatefulWidget {
  const ProductSalesScreen({super.key, required this.productId, this.range});

  final int productId;
  final Range? range;

  @override
  State<ProductSalesScreen> createState() => _ProductSalesScreenState();
}

class _ProductSalesScreenState extends State<ProductSalesScreen> with Loader {
  late Range range = widget.range ?? monthRange();

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/product-sales', {'product_id': widget.productId, 'from': range.from, 'to': range.to});

  @override
  Widget build(BuildContext context) {
    final pr = mapOf(data?['product']);
    return Scaffold(
      appBar: AppBar(title: Text(pr['name']?.toString() ?? 'مبيعات المنتج')),
      body: Column(
        children: [
          DateRangeBar(
            value: range,
            onChanged: (r) {
              setState(() => range = r);
              reload();
            },
          ),
          Expanded(
            child: body((d) {
              final t = mapOf(d['totals']);
              final sales = listOf(d['sales']);
              return ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 40),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        NetImage(pr['image']?.toString(), size: 56, radius: 14),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(pr['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                      ],
                    ),
                  ),
                  StatGrid([
                    StatBox('القطع المباعة', '${t['qty'] ?? 0} (المحل ${t['pos'] ?? 0} · أونلاين ${t['online'] ?? 0})', icon: Icons.widgets_rounded, color: Brand.blue),
                    StatBox('المبيعات', money(t['revenue']), icon: Icons.payments_rounded, color: Brand.teal),
                    StatBox('التكلفة', money(t['cost']), icon: Icons.inventory_2_rounded, color: Brand.amber),
                    StatBox('الربح${t['margin'] != null ? ' · ${t['margin']}%' : ''}', money(t['profit']), icon: Icons.trending_up_rounded, color: _sign(n(t['profit']))),
                  ]),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Text('كل المبيعات', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  if (sales.isEmpty) const EmptyView(icon: Icons.bar_chart_rounded, text: 'لا توجد مبيعات لهذا المنتج في هذه الفترة. جرّب فترة أطول.'),
                  for (final x in sales)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: ListTile(
                        leading: IconBox(x['src'] == 'pos' ? Icons.storefront_rounded : Icons.shopping_bag_rounded, color: x['src'] == 'pos' ? Brand.teal : Brand.blue),
                        title: Text('${x['number'] ?? '#${x['id']}'}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                        subtitle: Text(
                          [
                            x['src'] == 'pos' ? 'المحل' : 'أونلاين',
                            Fmt.date(x['at']),
                            if ((x['customer'] ?? '').toString().isNotEmpty) x['customer'],
                            if ((x['variant'] ?? '').toString().isNotEmpty) x['variant'],
                            '× ${x['qty']}',
                            if (n(x['returned']) > 0) 'مرتجع ${x['returned']}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(money(x['revenue']), style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('ربح ${moneyShort(x['profit'])}', style: TextStyle(fontSize: 11.5, color: _sign(n(x['profit'])))),
                          ],
                        ),
                        onTap: () => push(context, x['src'] == 'pos' ? SaleDetailScreen(id: n(x['id']).toInt()) : OrderDetailScreen(orderId: n(x['id']).toInt())),
                      ),
                    ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}
