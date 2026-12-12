import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';
import 'sales_screen.dart';

/// تقارير الشركة: اليوم، الأرباح، المنتجات/الأقسام/العلامات/المصدر، الفواتير، رأس المال، الرقابة
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, this.initial = 0});

  final int initial;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 6,
    initialIndex: initial,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('تقارير الشركة'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'اليوم'),
            Tab(text: 'الأرباح'),
            Tab(text: 'المنتجات'),
            Tab(text: 'الفواتير'),
            Tab(text: 'رأس المال'),
            Tab(text: 'الرقابة'),
          ],
        ),
      ),
      body: const TabBarView(children: [_Today(), _Profit(), _Breakdown(), _Invoices(), _Capital(), _Control()]),
    ),
  );
}

/// فترة التقرير
class Period {
  const Period(this.from, this.to, this.label);

  final String from, to, label;

  static String _d(DateTime d) => d.toIso8601String().substring(0, 10);

  static List<Period> presets() {
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day);
    final m = DateTime(now.year, now.month);
    final pm = DateTime(now.year, now.month - 1);
    return [
      Period(_d(t), _d(t), 'اليوم'),
      Period(_d(t.subtract(const Duration(days: 1))), _d(t.subtract(const Duration(days: 1))), 'أمس'),
      Period(_d(t.subtract(const Duration(days: 6))), _d(t), '7 أيام'),
      Period(_d(m), _d(t), 'هذا الشهر'),
      Period(_d(pm), _d(m.subtract(const Duration(days: 1))), 'الشهر الماضي'),
      Period(_d(DateTime(now.year)), _d(t), 'هذه السنة'),
    ];
  }
}

class PeriodBar extends StatelessWidget {
  const PeriodBar({super.key, required this.value, required this.onChanged});

  final Period value;
  final ValueChanged<Period> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      children: [
        for (final p in Period.presets())
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: ChoiceChip(label: Text(p.label), selected: p.label == value.label, showCheckmark: false, onSelected: (_) => onChanged(p)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: ActionChip(
            avatar: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(value.label == 'مخصص' ? '${value.from} ← ${value.to}' : 'مخصص'),
            onPressed: () async {
              final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)));
              if (r != null) onChanged(Period(Period._d(r.start), Period._d(r.end), 'مخصص'));
            },
          ),
        ),
      ],
    ),
  );
}

abstract class _Ranged extends StatefulWidget {
  const _Ranged();
}

mixin _RangedState<T extends _Ranged> on State<T>, Loader<T> {
  Period period = Period.presets()[3];

  void setPeriod(Period p) {
    setState(() {
      period = p;
      data = null;
    });
    reload();
  }

  Widget ranged(Widget Function(Map<String, dynamic>) b) => Column(
    children: [
      PeriodBar(value: period, onChanged: setPeriod),
      Expanded(child: body(b)),
    ],
  );
}

class _Today extends StatefulWidget {
  const _Today();

  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> with Loader, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/today');

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((d) {
      final t = mapOf(d['today']);
      final y = mapOf(d['yesterday']);
      final hours = (d['hours'] is List ? d['hours'] as List : const []).map((e) => n(e).toDouble()).toList();
      final top = listOf(d['top']);
      final recent = listOf(d['recent']);
      final methods = listOf(d['methods']);
      final dueExp = listOf(d['expenses_due']);
      String vs(dynamic a, dynamic b) {
        final x = n(a), z = n(b);
        if (z == 0) return '';
        final p = (x - z) / z.abs() * 100;
        return ' (${p >= 0 ? '+' : ''}${p.toStringAsFixed(0)}% عن أمس)';
      }

      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          StatGrid([
            StatBox('المبيعات${vs(t['revenue'], y['revenue'])}', money(t['revenue']), icon: Icons.payments_rounded, color: Brand.teal),
            StatBox('صافي الربح${vs(t['net_profit'], y['net_profit'])}', money(t['net_profit']), icon: Icons.trending_up_rounded, color: Brand.green),
            StatBox('الطلبات والفواتير', '${t['orders'] ?? 0}', icon: Icons.receipt_rounded, color: Brand.blue),
            StatBox('متوسط الفاتورة', money(t['average']), icon: Icons.calculate_rounded, color: Brand.amber),
            StatBox('المحل', money(mapOf(t['pos'])['revenue']), icon: Icons.storefront_rounded, color: Brand.navy2),
            StatBox('أونلاين', money(mapOf(t['online'])['revenue']), icon: Icons.language_rounded, color: Brand.link),
            StatBox('الآجل على العملاء', money(d['receivables']), icon: Icons.schedule_rounded, color: Brand.red),
            StatBox('مخزون منخفض', '${d['low_stock'] ?? 0}', icon: Icons.inventory_rounded, color: Brand.orange),
          ]),
          if (hours.any((h) => h > 0))
            SectionCard(
              title: 'المبيعات حسب الساعة',
              icon: Icons.bar_chart_rounded,
              child: SizedBox(
                height: 160,
                child: BarChart(
                  BarChartData(
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      leftTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      topTitles: const AxisTitles(),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 18,
                          getTitlesWidget: (v, _) => v.toInt() % 3 == 0 ? Text('${v.toInt()}', style: const TextStyle(fontSize: 10)) : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < hours.length; i++)
                        BarChartGroupData(
                          x: i,
                          barRods: [BarChartRodData(toY: hours[i], color: Brand.teal, width: 7, borderRadius: BorderRadius.circular(3))],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (methods.isNotEmpty)
            SectionCard(
              title: 'طرق الدفع اليوم (المحل)',
              icon: Icons.account_balance_wallet_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final m in methods)
                    Line(
                      m['label']?.toString() ?? Pos.method(m['method']),
                      leading: Icon(Pos.methodIcon((m['method'] ?? '').toString()), color: Brand.teal),
                      sub: m['count'] != null ? '${m['count']} عملية' : null,
                      amount: money(m['amount']),
                    ),
                ],
              ),
            ),
          if (top.isNotEmpty)
            SectionCard(
              title: 'الأكثر مبيعاً اليوم',
              icon: Icons.local_fire_department_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [for (final p in top) Line(p['name'].toString(), sub: '× ${p['qty']} · ربح ${moneyShort(p['profit'])}', amount: money(p['revenue']))],
              ),
            ),
          if (recent.isNotEmpty)
            SectionCard(
              title: 'آخر العمليات',
              icon: Icons.history_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final r in recent)
                    Line(
                      '${r['src'] == 'pos' ? '🏪' : '🌐'} ${r['number']}',
                      sub: '${r['customer'] ?? ''} · ${Fmt.ago(r['at'])}',
                      amount: money(r['total']),
                      onTap: r['src'] == 'pos' ? () => push(context, SaleDetailScreen(id: n(r['id']).toInt())) : null,
                    ),
                ],
              ),
            ),
          if (dueExp.isNotEmpty)
            SectionCard(
              title: 'مصروفات مستحقة قريباً',
              icon: Icons.event_note_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [for (final e in dueExp) Line(e['title'].toString(), sub: e['due_date']?.toString(), amount: money(e['amount']), amountColor: Brand.red)],
              ),
            ),
        ],
      );
    });
  }
}

class _Profit extends _Ranged {
  const _Profit();

  @override
  State<_Profit> createState() => _ProfitState();
}

class _ProfitState extends State<_Profit> with Loader, _RangedState, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/profit', {'from': period.from, 'to': period.to});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ranged((d) {
      final pos = mapOf(d['pos']);
      final on = mapOf(d['online']);
      final cats = listOf(d['expenses_by_category']);
      final days = listOf(d['days']);
      return ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          StatGrid([
            StatBox('الإيرادات', money(d['revenue']), icon: Icons.payments_rounded, color: Brand.teal),
            StatBox('تكلفة البضاعة', money(d['cogs']), icon: Icons.inventory_2_rounded, color: Brand.amber),
            StatBox('الربح الإجمالي', money(d['gross_profit']), icon: Icons.trending_up_rounded, color: Brand.green),
            StatBox('الهامش', d['margin'] == null ? '—' : '${d['margin']}%', icon: Icons.percent_rounded, color: Brand.blue),
            StatBox('العمولات', money(d['fees']), icon: Icons.credit_card_rounded, color: Brand.orange),
            StatBox('المصروفات', money(d['expenses']), icon: Icons.money_off_rounded, color: Brand.red),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: Brand.header, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'صافي الربح',
                      style: TextStyle(color: Brand.navy, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ),
                  Text(
                    money(d['net_profit']),
                    key: const Key('net_profit'),
                    style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w900, fontSize: 22),
                  ),
                ],
              ),
            ),
          ),
          if (n(d['missing_cost']) > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text('⚠️ ${d['missing_cost']} منتج مباع بدون تكلفة — الربح قد يكون أعلى من الحقيقي.', style: const TextStyle(color: Brand.amber)),
            ),
          SectionCard(
            title: 'المحل مقابل أونلاين',
            icon: Icons.compare_arrows_rounded,
            child: Column(
              children: [
                KV('فواتير المحل', '${pos['count'] ?? 0} · ${money(pos['revenue'])}'),
                KV('ربح المحل', money(pos['profit']), valueColor: Brand.green),
                const Divider(),
                KV('طلبات أونلاين', '${on['count'] ?? 0} · ${money(on['revenue'])}'),
                KV('ربح أونلاين', money(on['profit']), valueColor: Brand.green),
              ],
            ),
          ),
          if (days.length > 1)
            SectionCard(
              title: 'المبيعات والربح يومياً',
              icon: Icons.show_chart_rounded,
              child: SizedBox(
                height: 180,
                child: LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [for (var i = 0; i < days.length; i++) FlSpot(i.toDouble(), n(days[i]['revenue']).toDouble())],
                        color: Brand.teal,
                        isCurved: true,
                        dotData: const FlDotData(show: false),
                      ),
                      LineChartBarData(
                        spots: [for (var i = 0; i < days.length; i++) FlSpot(i.toDouble(), n(days[i]['profit'] ?? days[i]['gross_profit']).toDouble())],
                        color: Brand.green,
                        isCurved: true,
                        dotData: const FlDotData(show: false),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (cats.isNotEmpty)
            SectionCard(
              title: 'المصروفات حسب التصنيف',
              icon: Icons.pie_chart_outline_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(children: [for (final c in cats) Line(c['name'].toString(), amount: money(c['amount']))]),
            ),
        ],
      );
    });
  }
}

Color marginColor(dynamic c) => switch (c) {
  'red' => Brand.red,
  'yellow' => Brand.amber,
  'green' => Brand.green,
  _ => Colors.grey,
};

class _Breakdown extends _Ranged {
  const _Breakdown();

  @override
  State<_Breakdown> createState() => _BreakdownState();
}

class _BreakdownState extends State<_Breakdown> with Loader, _RangedState, AutomaticKeepAliveClientMixin {
  String by = 'product';

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/breakdown', {'from': period.from, 'to': period.to, 'by': by});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        FilterChips(
          options: const [('product', 'المنتجات', null), ('category', 'الأقسام', null), ('brand', 'العلامات', null), ('source', 'المصدر', null)],
          value: by,
          onChanged: (v) {
            setState(() {
              by = v;
              data = null;
            });
            reload();
          },
        ),
        Expanded(
          child: ranged((d) {
            final rows = listOf(d['rows']);
            if (rows.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyView(icon: Icons.bar_chart_rounded, text: 'لا توجد مبيعات في هذه الفترة'),
                ],
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.only(bottom: 40),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final r = rows[i];
                final mc = marginColor(r['color']);
                return Card(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(r['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            Text(money(r['revenue']), style: const TextStyle(fontWeight: FontWeight.w800)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text('× ${r['qty']} · ربح ${moneyShort(r['profit'])} · ${r['share']}% من المبيعات', style: const TextStyle(fontSize: 12.5)),
                            const Spacer(),
                            if (r['margin'] != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(color: mc.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                                child: Text(
                                  '${r['margin']}%',
                                  style: TextStyle(color: mc, fontWeight: FontWeight.w800, fontSize: 12),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: (n(r['share']) / 100).clamp(0, 1).toDouble(), minHeight: 5, color: Brand.teal, borderRadius: BorderRadius.circular(4)),
                      ],
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ],
    );
  }
}

class _Invoices extends StatefulWidget {
  const _Invoices();

  @override
  State<_Invoices> createState() => _InvoicesState();
}

class _InvoicesState extends State<_Invoices> with AutomaticKeepAliveClientMixin {
  Period period = Period.presets()[3];
  String source = 'all';
  late final ctl = PagedController((page) => Pos.get(context, 'reports/invoices', {'from': period.from, 'to': period.to, 'source': source, 'page': page}), key: 'invoices');

  @override
  bool get wantKeepAlive => true;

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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        PeriodBar(
          value: period,
          onChanged: (p) {
            setState(() => period = p);
            ctl.refresh();
          },
        ),
        FilterChips(
          options: const [('all', 'الكل', null), ('pos', 'المحل', null), ('online', 'أونلاين', null)],
          value: source,
          onChanged: (v) {
            setState(() => source = v);
            ctl.refresh();
          },
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            itemBuilder: (context, r) {
              final mc = marginColor(r['color']);
              return Card(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: ListTile(
                  leading: Text(r['src'] == 'pos' ? '🏪' : '🌐', style: const TextStyle(fontSize: 22)),
                  title: Text('${r['number']} · ${r['customer'] ?? ''}'),
                  subtitle: Text('${Fmt.date(r['at'])} · ربح ${moneyShort(r['profit'])}${r['margin'] != null ? ' (${r['margin']}%)' : ''}', style: TextStyle(color: mc)),
                  trailing: Text(money(r['revenue']), style: const TextStyle(fontWeight: FontWeight.w800)),
                  onTap: r['src'] == 'pos' ? () => push(context, SaleDetailScreen(id: n(r['id']).toInt())) : null,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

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
      final a = mapOf(d['assets']);
      final l = mapOf(d['liabilities']);
      final e = mapOf(d['equity']);
      final inv = mapOf(d['inventory']);
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(gradient: Brand.header, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  const Text('صافي قيمة الشركة', style: TextStyle(color: Brand.navy)),
                  Text(
                    money(e['net_worth']),
                    style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w900, fontSize: 26),
                  ),
                  Text('حتى ${d['as_of'] ?? ''}', style: const TextStyle(color: Brand.navy, fontSize: 12)),
                ],
              ),
            ),
          ),
          SectionCard(
            title: 'الأصول',
            icon: Icons.account_balance_rounded,
            child: Column(
              children: [
                for (final acc in listOf(a['accounts'])) KV('${acc['name']}', money(acc['balance'])),
                KV('النقد في الحسابات', money(a['cash'])),
                KV('قيمة المخزون (بالتكلفة)', money(a['inventory'])),
                KV('الآجل على العملاء', money(a['receivables'])),
                KV('إجمالي الأصول', money(a['total']), bold: true),
              ],
            ),
          ),
          SectionCard(
            title: 'الالتزامات',
            icon: Icons.receipt_long_rounded,
            child: Column(
              children: [
                KV('مستحق للموردين', money(l['suppliers']), valueColor: Brand.red),
                KV('مصروفات مستحقة', money(l['expenses_due']), valueColor: Brand.red),
                KV('إجمالي الالتزامات', money(l['total']), bold: true),
              ],
            ),
          ),
          SectionCard(
            title: 'المخزون',
            icon: Icons.inventory_2_rounded,
            child: Column(
              children: [
                KV('عدد القطع', '${inv['units'] ?? 0}'),
                KV('القيمة بسعر البيع', money(inv['retail_value'])),
                KV('الربح المتوقع', money(inv['expected_profit']), valueColor: Brand.green),
                if (n(inv['missing_cost']) > 0) KV('منتجات بدون تكلفة', '${inv['missing_cost']}', valueColor: Brand.amber),
              ],
            ),
          ),
          SectionCard(
            title: 'حقوق المالك',
            icon: Icons.person_rounded,
            child: Column(
              children: [
                KV('الرصيد الافتتاحي', money(e['opening'])),
                KV('إيداعات المالك', money(e['owner_deposits'])),
                KV('سحوبات المالك', money(e['owner_withdrawals'])),
                KV('الأرباح المحتجزة', money(e['retained']), valueColor: Brand.green),
              ],
            ),
          ),
        ],
      );
    });
  }
}

class _Control extends _Ranged {
  const _Control();

  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control> with Loader, _RangedState, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'reports/control', {'from': period.from, 'to': period.to});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ranged((d) {
      final t = mapOf(d['totals']);
      final cashiers = listOf(d['cashiers']);
      final voids = listOf(d['voids']);
      final below = listOf(d['below']);
      final disc = listOf(d['discounts']);
      final acts = listOf(d['activity']);
      Widget open(Map<String, dynamic> r) => IconButton(
        icon: const Icon(Icons.chevron_left_rounded),
        onPressed: () => push(context, SaleDetailScreen(id: n(r['id']).toInt())),
      );
      return ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          StatGrid([
            StatBox('فواتير ملغاة', '${t['voids'] ?? 0} · ${moneyShort(t['voids_total'])}', icon: Icons.cancel_rounded, color: Brand.red),
            StatBox('بأقل من التكلفة', '${t['below'] ?? 0} · خسارة ${moneyShort(t['below_loss'])}', icon: Icons.trending_down_rounded, color: Brand.amber),
            StatBox('خصومات', '${t['discounts'] ?? 0} · ${moneyShort(t['off'])}', icon: Icons.percent_rounded, color: Brand.blue),
            StatBox('مرتجع', money(t['refunded']), icon: Icons.undo_rounded, color: Brand.orange),
          ]),
          if (cashiers.isNotEmpty)
            SectionCard(
              title: 'مبيعات كل كاشير',
              icon: Icons.badge_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final c in cashiers)
                    Line(
                      c['name'].toString(),
                      sub: '${c['count']} فاتورة · متوسط ${moneyShort(c['average'])} · خصومات ${moneyShort(c['off_total'])} · ملغاة ${c['voids']} · ربح ${moneyShort(c['profit'])}',
                      amount: money(c['total']),
                    ),
                ],
              ),
            ),
          if (voids.isNotEmpty)
            SectionCard(
              title: 'الفواتير الملغاة',
              icon: Icons.cancel_outlined,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final v in voids)
                    Line(
                      '${v['number']} · ${money(v['total'])}',
                      sub: '${v['void_reason'] ?? ''} · ${v['cashier'] ?? ''} ← ألغاها ${v['voided_by'] ?? ''} · ${Fmt.date(v['voided_at'])}',
                      trailing: open(v),
                    ),
                ],
              ),
            ),
          if (below.isNotEmpty)
            SectionCard(
              title: 'البيع بأقل من التكلفة',
              icon: Icons.trending_down_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final b in below) Line('${b['number']} · خسارة ${money(b['loss'])}', sub: '${listOf(b['items']).map((i) => i['name']).join('، ')} · ${b['cashier'] ?? ''}', trailing: open(b)),
                ],
              ),
            ),
          if (disc.isNotEmpty)
            SectionCard(
              title: 'الخصومات',
              icon: Icons.percent_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(
                children: [
                  for (final x in disc) Line('${x['number']} · خصم ${money(x['off'])} (${x['pct']}%)', sub: '${x['reason'] ?? ''} · ${x['cashier'] ?? ''} · ${Fmt.date(x['at'])}', trailing: open(x)),
                ],
              ),
            ),
          if (acts.isNotEmpty)
            SectionCard(
              title: 'عمليات حساسة',
              icon: Icons.policy_rounded,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Column(children: [for (final a in acts) Line(a['label'].toString(), sub: '${a['cashier'] ?? ''} · ${Fmt.date(a['at'])}')]),
            ),
        ],
      );
    });
  }
}
