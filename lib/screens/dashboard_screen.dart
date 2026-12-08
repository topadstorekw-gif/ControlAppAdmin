import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'reviews_screen.dart';
import 'settings/store_status_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.onOpenTab});

  final ValueChanged<int> onOpenTab;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with Loader {
  int days = 7;
  int _seen = 0;

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('dashboard', {'days': days});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = context.watch<SyncState>().version;
    if (v != _seen) {
      _seen = v;
      if (data != null) reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(data?['store']?[ar ? 'name_ar' : 'name_en']?.toString().isNotEmpty == true ? data!['store'][ar ? 'name_ar' : 'name_en'].toString() : context.tr('dashboard')),
        actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh_rounded), tooltip: context.tr('refresh'))],
      ),
      body: body((d) {
        final counts = Map<String, dynamic>.from((d['counts'] ?? {}) as Map);
        final st = Map<String, dynamic>.from((d['store_status'] ?? {}) as Map);
        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('${ar ? 'مرحباً' : 'Hello'} ${s.admin?['name'] ?? ''} 👋', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            _StoreStatusCard(status: st, canEdit: s.can('store_status_edit'), onChanged: reload),
            _TodayCard(today: Map<String, dynamic>.from((d['today'] ?? {}) as Map)),
            _attention(counts),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: SegmentedButton<int>(
                segments: [
                  for (final n in [7, 14, 30]) ButtonSegment(value: n, label: Text('$n ${context.tr('days')}')),
                ],
                selected: {days},
                onSelectionChanged: (v) {
                  setState(() => days = v.first);
                  reload();
                },
              ),
            ),
            _kpis(d),
            _SalesChart(series: ((d['series'] ?? []) as List).map((e) => (e as num).toDouble()).toList(), previous: ((d['previous'] ?? []) as List).map((e) => (e as num).toDouble()).toList()),
            _latest(d),
            _lowStock(d),
            _top(d),
          ],
        );
      }),
    );
  }

  Widget _attention(Map<String, dynamic> c) {
    Widget tile(String label, int n, IconData icon, Color color, VoidCallback onTap) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(color: color.withValues(alpha: .10), borderRadius: BorderRadius.circular(16)),
          child: Column(
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 6),
              Text(
                '$n',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
              ),
              Text(label, maxLines: 2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5)),
            ],
          ),
        ),
      ),
    );
    int n(String k) => (c[k] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(
        children: [
          tile(context.tr('new_orders'), n('new_orders'), Icons.fiber_new_rounded, const Color(0xFF2563EB), () => widget.onOpenTab(1)),
          const SizedBox(width: 8),
          tile(context.tr('pending_reviews'), n('pending_reviews'), Icons.star_half_rounded, const Color(0xFFD97706), () => push(context, const ReviewsScreen())),
          const SizedBox(width: 8),
          tile(context.tr('low_stock'), n('low_stock'), Icons.warning_amber_rounded, const Color(0xFFEA580C), () => push(context, const ProductsScreen(initialStock: 'low'))),
          const SizedBox(width: 8),
          tile(context.tr('out_of_stock'), n('out_of_stock'), Icons.remove_shopping_cart_outlined, const Color(0xFFDC2626), () => push(context, const ProductsScreen(initialStock: 'out'))),
        ],
      ),
    );
  }

  Widget _kpis(Map<String, dynamic> d) {
    final ar = context.l.isAr;
    Widget kpi(String label, String value, dynamic change, IconData icon) {
      final ch = (change as num?)?.toInt();
      final up = (ch ?? 0) >= 0;
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 4),
              if (ch != null)
                Text(
                  '${up ? '▲' : '▼'} ${ch.abs()}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: up ? const Color(0xFF16A34A) : const Color(0xFFDC2626)),
                )
              else
                Text('—', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final cols = c.maxWidth > 600 ? 4 : 2;
          final w = (c.maxWidth - (cols - 1) * 10) / cols;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: w,
                child: kpi(context.tr('sales'), Fmt.money(d['sales'] as num?, ar: ar), d['sales_change'], Icons.payments_outlined),
              ),
              SizedBox(width: w, child: kpi(context.tr('orders'), '${d['orders'] ?? 0}', d['orders_change'], Icons.receipt_long_outlined)),
              SizedBox(
                width: w,
                child: kpi(context.tr('avg_order'), Fmt.money(d['avg'] as num?, ar: ar), d['avg_change'], Icons.analytics_outlined),
              ),
              SizedBox(width: w, child: kpi(context.tr('new_customers'), '${d['customers'] ?? 0}', d['customers_change'], Icons.person_add_alt_outlined)),
            ],
          );
        },
      ),
    );
  }

  Widget _latest(Map<String, dynamic> d) {
    final list = ((d['latest'] ?? []) as List).cast<Map>();
    return SectionCard(
      title: context.tr('latest_orders'),
      icon: Icons.receipt_long_rounded,
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
      trailing: TextButton(onPressed: () => widget.onOpenTab(1), child: Text(context.tr('view_all'))),
      child: list.isEmpty
          ? Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('empty')))
          : Column(
              children: [
                for (final o in list)
                  ListTile(
                    onTap: () => push(context, OrderDetailScreen(orderId: (o['id'] as num).toInt())),
                    leading: CircleAvatar(
                      backgroundColor: Fmt.statusColor(o['status'].toString()).withValues(alpha: .14),
                      child: Icon(Fmt.statusIcon(o['status'].toString()), color: Fmt.statusColor(o['status'].toString()), size: 20),
                    ),
                    title: Text('#${o['number']} · ${o['customer'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${Fmt.countryFlag(o['country']?.toString())} ${Fmt.ago(o['created_at'], ar: context.l.isAr)}'),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Fmt.money(o['total'] as num?, ar: context.l.isAr),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        StatusChip(o['status'].toString(), dense: true),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _lowStock(Map<String, dynamic> d) {
    final list = ((d['low_stock'] ?? []) as List).cast<Map>();
    if (list.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: context.tr('low_stock'),
      icon: Icons.warning_amber_rounded,
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
      child: Column(
        children: [
          for (final p in list)
            ListTile(
              dense: true,
              onTap: () => push(context, ProductDetailScreen(productId: (p['id'] as num).toInt())),
              title: Text(p['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: StatusChip((p['stock'] as num) == 0 ? 'cancelled' : 'pending', label: '${p['stock']}', dense: true),
            ),
        ],
      ),
    );
  }

  Widget _top(Map<String, dynamic> d) {
    final list = ((d['top'] ?? []) as List).cast<Map>();
    if (list.isEmpty) return const SizedBox.shrink();
    final maxQ = list.map((e) => (e['qty'] as num).toDouble()).fold<double>(1, math.max);
    return SectionCard(
      title: context.tr('top_products'),
      icon: Icons.emoji_events_outlined,
      child: Column(
        children: [
          for (final t in list)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(t['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis)),
                      Text('× ${t['qty']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: (t['qty'] as num) / maxQ, minHeight: 6),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _StoreStatusCard extends StatelessWidget {
  const _StoreStatusCard({required this.status, required this.canEdit, required this.onChanged});

  final Map<String, dynamic> status;
  final bool canEdit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final open = status['site_enabled'] != false;
    final buying = status['purchase_enabled'] != false;
    final color = !open ? const Color(0xFFDC2626) : (!buying ? const Color(0xFFD97706) : const Color(0xFF16A34A));
    final label = !open ? context.tr('store_closed') : (!buying ? context.tr('purchase_off') : context.tr('store_open'));
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ListTile(
        key: const Key('store_status_card'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: color.withValues(alpha: .4), blurRadius: 8)],
          ),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(context.tr('store_status')),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await push(context, const StoreStatusScreen());
          onChanged();
        },
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.today});

  final Map<String, dynamic> today;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [cs.primary, Color.lerp(cs.primary, Colors.black, .25)!], begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${context.tr('sales')} · ${context.tr('today')}', style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    Fmt.money(today['sales'] as num?, ar: context.l.isAr),
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              Text(
                '${today['orders'] ?? 0}',
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
              ),
              Text(context.tr('orders'), style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ],
      ),
    );
  }
}

class _SalesChart extends StatelessWidget {
  const _SalesChart({required this.series, required this.previous});

  final List<double> series; // [0] = اليوم
  final List<double> previous; // [0] = أقدم يوم في الفترة السابقة

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox.shrink();
    final cur = series.reversed.toList();
    final cs = Theme.of(context).colorScheme;
    final maxY = [...cur, ...previous, 1.0].reduce(math.max) * 1.2;
    LineChartBarData line(List<double> v, Color c, {bool dashed = false}) => LineChartBarData(
      spots: [for (var i = 0; i < v.length; i++) FlSpot(i.toDouble(), v[i])],
      isCurved: true,
      preventCurveOverShooting: true,
      color: c,
      barWidth: dashed ? 1.6 : 3,
      dashArray: dashed ? [5, 4] : null,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(show: !dashed, color: c.withValues(alpha: .10)),
    );
    return SectionCard(
      title: context.tr('sales'),
      icon: Icons.show_chart_rounded,
      trailing: Text(context.tr('vs_prev'), style: TextStyle(fontSize: 11, color: cs.outline)),
      child: SizedBox(
        height: 190,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY,
              gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: .4), strokeWidth: .8)),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 40,
                    getTitlesWidget: (v, m) => Text(Fmt.compact(v), style: TextStyle(fontSize: 10, color: cs.outline)),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: math.max(1, (cur.length / 6).floorToDouble()),
                    getTitlesWidget: (v, m) {
                      final d = DateTime.now().subtract(Duration(days: cur.length - 1 - v.toInt()));
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${d.day}/${d.month}', style: TextStyle(fontSize: 10, color: cs.outline)),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipItems: (spots) => [for (final s in spots) LineTooltipItem(Fmt.money(s.y, ar: false), const TextStyle(color: Colors.white, fontSize: 12))],
                ),
              ),
              lineBarsData: [if (previous.length == cur.length) line(previous, cs.outline, dashed: true), line(cur, cs.primary)],
            ),
          ),
        ),
      ),
    );
  }
}
