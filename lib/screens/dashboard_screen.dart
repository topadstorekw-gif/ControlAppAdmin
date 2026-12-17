import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/sync.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'pos/sales_screen.dart';
import 'home_shell.dart';
import 'delivery_feedback.dart';
import 'orders_screen.dart';
import 'pos/pos_hub_screen.dart';
import 'products_screen.dart';
import 'reviews_screen.dart';
import 'pos/sell_screen.dart';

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
  Future<Map<String, dynamic>> fetch() async {
    final api = apiOf(context);
    final r = await api.get('dashboard', {'days': days});
    final orderCounts = <String, dynamic>{};
    final due = _storeDue(api, orderCounts); // بالتوازي مع بيانات المحل
    // مبيعات اليوم = المتجر + المحل (نقطة البيع)، إلا إذا جمعها الخادم مسبقاً
    final t = Map<String, dynamic>.from((r['today'] ?? {}) as Map);
    if (t['pos'] == null) {
      try {
        final p = await api.get('admin/systempos/reports/today');
        r['pos_today'] = p; // لبطاقة المحل بدون طلب ثانٍ
        final pos = (p['today'] is Map ? p['today']['pos'] : null) as Map?;
        if (pos != null) {
          final ps = ((pos['revenue'] as num?) ?? 0).toDouble(), pc = ((pos['count'] as num?) ?? 0).toInt();
          t['store'] = {'sales': t['sales'], 'orders': t['orders']};
          t['pos'] = {'sales': ps, 'orders': pc};
          t['sales'] = ((t['sales'] as num?) ?? 0) + ps;
          t['orders'] = ((t['orders'] as num?) ?? 0) + pc;
          r['today'] = t;
        }
      } on ApiException catch (_) {}
    }
    r['store_due'] = await due;
    r['order_counts'] = orderCounts; // عدد طلبات المتجر لكل حالة (لمربع «طلبات جديدة»)
    return r;
  }

  /// مجموع طلبات المتجر غير المدفوعة (الخادم لا يعطيه مباشرة): آخر 200 طلب، بالتوازي
  static Future<num?> _storeDue(ApiClient api, [Map<String, dynamic>? countsOut]) async {
    try {
      num sum = 0;
      void add(Map r) {
        for (final o in ((r['orders'] ?? []) as List).whereType<Map>()) {
          if (OrdersScreen.isDue(o)) sum += (o['total'] as num?) ?? 0;
        }
      }

      final first = await api.get('admin/orders', {'page': 1});
      if (countsOut != null && first['counts'] is Map) countsOut.addAll(Map<String, dynamic>.from(first['counts'] as Map));
      add(first);
      final pages = math.min(((first['pages'] as num?) ?? 1).toInt(), 8);
      for (final r in await Future.wait([
        for (var p = 2; p <= pages; p++) api.get('admin/orders', {'page': p}),
      ])) {
        add(r);
      }
      return sum;
    } on ApiException catch (_) {
      return null;
    }
  }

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
        return ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 28),
          children: [
            FadeSlideIn(
              child: _TodayCard(today: Map<String, dynamic>.from((d['today'] ?? {}) as Map), name: s.admin?['name']?.toString() ?? ''),
            ),
            FadeSlideIn(index: 1, child: _NewSaleCard(onDone: reload)),
            FadeSlideIn(index: 2, child: _attention(counts)),
            if (s.role == 'owner' || s.role == 'manager')
              PosDashCard(
                data: d['pos_today'] is Map ? Map<String, dynamic>.from(d['pos_today'] as Map) : null,
                today: d['today'] is Map ? Map<String, dynamic>.from(d['today'] as Map) : null,
                storeDue: d['store_due'] as num?,
              ),
            if (s.role == 'owner' || s.role == 'manager') PosShortcuts(onReturn: reload),
            // اختصارات المتجر: تقييم التوصيل، التوصيل السيئ، «قيّم طلبك»، إشعارات العملاء
            StoreShortcuts(onReturn: reload),
            FadeSlideIn(
              index: 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    for (final n in [7, 14, 30]) ButtonSegment(value: n, label: Text('$n ${context.tr('days')}')),
                  ],
                  selected: {days},
                  onSelectionChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => days = v.first);
                    reload();
                  },
                ),
              ),
            ),
            FadeSlideIn(index: 4, child: _kpis(d)),
            _SalesChart(series: ((d['series'] ?? []) as List).map((e) => (e as num).toDouble()).toList(), previous: ((d['previous'] ?? []) as List).map((e) => (e as num).toDouble()).toList()),
            _latest(d),
            _top(d),
          ],
        );
      }),
    );
  }

  Widget _attention(Map<String, dynamic> c) {
    // الأرقام الحية من المزامنة الدورية (نفس شارة الطلبات في الشريط السفلي) بدل رقم وقت فتح الرئيسية
    final live = context.watch<SyncState>().counts;
    int n(String k) => ((live[k] ?? c[k]) as num?)?.toInt() ?? 0;
    // «طلبات جديدة» = كل طلبات المتجر التي لم تُجهّز/تُشحن بعد: جديد + قيد التجهيز + معلّق
    // (طلبات الدفع عند الاستلام قد تدخل مباشرة «قيد التجهيز» حسب إعداد المتجر، فكان الرقم 0)
    final oc = data?['order_counts'] is Map ? Map<String, dynamic>.from(data!['order_counts'] as Map) : <String, dynamic>{};
    int m(String k) => (oc[k] as num?)?.toInt() ?? 0;
    final int open = oc.isEmpty ? n('new_orders') + n('processing_orders') : math.max<int>(n('new_orders'), m('new')) + math.max<int>(n('processing_orders'), m('processing')) + m('on_hold');
    final tiles = [
      _AttnTile(
        key: const Key('attn_new_orders'),
        label: context.tr('new_orders'),
        count: open,
        icon: Icons.shopping_bag_rounded,
        colors: const [Color(0xFF3B9BFF), Color(0xFF0B5CAD)],
        onTap: () async {
          await push(context, OrdersScreen(initialStatus: OrdersScreen.open, title: context.tr('new_orders')));
          reload();
        },
      ),
      _AttnTile(
        key: const Key('attn_reviews'),
        label: context.tr('pending_reviews'),
        count: n('pending_reviews'),
        icon: Icons.reviews_rounded,
        colors: const [Color(0xFFFFD814), Color(0xFFFFA41C)],
        onTap: () async {
          await push(context, const ReviewsScreen());
          reload();
        },
      ),
      _AttnTile(
        key: const Key('attn_low'),
        label: context.tr('low_stock'),
        count: n('low_stock'),
        icon: Icons.warning_rounded,
        colors: const [Color(0xFFFFB547), Color(0xFFD9730D)],
        onTap: () => push(context, const ProductsScreen(initialStock: 'low')),
      ),
      _AttnTile(
        key: const Key('attn_out'),
        label: context.tr('out_of_stock'),
        count: n('out_of_stock'),
        icon: Icons.remove_shopping_cart_rounded,
        colors: const [Color(0xFFFF6B5A), Color(0xFFB12704)],
        onTap: () => push(context, const ProductsScreen(initialStock: 'out')),
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: tiles[0]),
              const SizedBox(width: 10),
              Expanded(child: tiles[1]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: tiles[2]),
              const SizedBox(width: 10),
              Expanded(child: tiles[3]),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpis(Map<String, dynamic> d) {
    final ar = context.l.isAr;
    Widget kpi(String label, num? raw, String Function(double) fmt, dynamic change, IconData icon) {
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
                  IconBox(icon, color: Brand.teal, size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: CountUp(
                  value: (raw ?? 0).toDouble(),
                  format: fmt,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 4),
              if (ch != null)
                Text(
                  '${up ? '▲' : '▼'} ${ch.abs()}%',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: up ? Brand.green : Brand.red),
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
                child: kpi(context.tr('sales'), d['sales'] as num?, (v) => Fmt.money(v, ar: ar), d['sales_change'], Icons.payments_outlined),
              ),
              SizedBox(width: w, child: kpi(context.tr('orders'), d['orders'] as num?, (v) => '${v.round()}', d['orders_change'], Icons.receipt_long_outlined)),
              SizedBox(
                width: w,
                child: kpi(context.tr('avg_order'), d['avg'] as num?, (v) => Fmt.money(v, ar: ar), d['avg_change'], Icons.analytics_outlined),
              ),
              SizedBox(width: w, child: kpi(context.tr('new_customers'), d['customers'] as num?, (v) => '${v.round()}', d['customers_change'], Icons.person_add_alt_outlined)),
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
                    // فاتورة المحل (src=pos) تفتح صفحة الفاتورة، وطلب المتجر صفحة الطلب
                    onTap: () => push(context, o['src'] == 'pos' ? SaleDetailScreen(id: (o['id'] as num).toInt()) : OrderDetailScreen(orderId: (o['id'] as num).toInt())),
                    leading: IconBox(Fmt.statusIcon(o['status'].toString()), color: Fmt.statusColor(o['status'].toString()), size: 40),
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
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: (t['qty'] as num) / maxQ),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 7, color: Brand.sun),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// زر «بيع جديد» (نقطة البيع) مكان حالة المتجر — حالة المتجر في «المزيد»
class _NewSaleCard extends StatelessWidget {
  const _NewSaleCard({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Pressable(
        onTap: () async {
          await push(context, const SellScreen());
          onDone();
        },
        child: Container(
          key: const Key('dash_new_sale'),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            gradient: Brand.accent,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: Brand.yellow.withValues(alpha: .35), blurRadius: 16, offset: const Offset(0, 6))],
          ),
          child: const Row(
            children: [
              Icon(Icons.point_of_sale_rounded, size: 34, color: Brand.navy),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بيع جديد',
                      style: TextStyle(color: Brand.navy, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Brand.navy),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.today, required this.name});

  final Map<String, dynamic> today;
  final String name;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final h = DateTime.now().hour;
    final greet = ar ? (h < 12 ? 'صباح الخير' : 'مساء الخير') : (h < 12 ? 'Good morning' : 'Good evening');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      decoration: BoxDecoration(
        gradient: Brand.header,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Brand.teal.withValues(alpha: .22), blurRadius: 24, offset: const Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            // دوائر زخرفية بلون المتجر
            PositionedDirectional(end: -40, top: -50, child: _Blob(size: 150, color: Colors.white.withValues(alpha: .4))),
            PositionedDirectional(start: -30, bottom: -60, child: _Blob(size: 130, color: Brand.yellow.withValues(alpha: .25))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$greet${name.isEmpty ? '' : '، $name'} 👋',
                    style: const TextStyle(color: Brand.navy, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${context.tr('sales')} · ${context.tr('today')}',
                              style: const TextStyle(color: Color(0xFF0F5E66), fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: CountUp(
                                value: ((today['sales'] as num?) ?? 0).toDouble(),
                                format: (v) => Fmt.money(v, ar: ar),
                                style: const TextStyle(color: Brand.navy, fontSize: 28, fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (today['pos'] is Map)
                              Text(
                                ar
                                    ? 'المتجر ${Fmt.money(today['store']?['sales'] as num?, ar: ar)} · المحل ${Fmt.money(today['pos']['sales'] as num?, ar: ar)}'
                                    : 'Store ${Fmt.money(today['store']?['sales'] as num?, ar: ar)} · Shop ${Fmt.money(today['pos']['sales'] as num?, ar: ar)}',
                                key: const Key('today_split'),
                                style: const TextStyle(color: Color(0xFF0F5E66), fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(gradient: Brand.accent, borderRadius: BorderRadius.circular(16)),
                        child: Column(
                          children: [
                            CountUp(
                              value: ((today['orders'] as num?) ?? 0).toDouble(),
                              format: (v) => '${v.round()}',
                              style: const TextStyle(color: Brand.navy, fontSize: 22, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              context.tr('orders'),
                              style: const TextStyle(color: Brand.navy, fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// مربع «يحتاج انتباهك»: أيقونة بتدرّج لوني، رقم كبير، وشريط ملوّن عندما يوجد شيء
class _AttnTile extends StatelessWidget {
  const _AttnTile({super.key, required this.label, required this.count, required this.icon, required this.colors, required this.onTap});

  final String label;
  final int count;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = count > 0;
    final main = colors.last;
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 88,
        decoration: BoxDecoration(
          color: active ? Color.alphaBlend(main.withValues(alpha: dark ? .16 : .07), Theme.of(context).cardTheme.color ?? cs.surface) : Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: active ? main.withValues(alpha: .35) : cs.outlineVariant.withValues(alpha: .6)),
          boxShadow: [if (active) BoxShadow(color: main.withValues(alpha: .14), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Row(
            children: [
              // شريط جانبي ملوّن
              AnimatedContainer(duration: const Duration(milliseconds: 300), width: 4, color: active ? main : Colors.transparent),
              const SizedBox(width: 8),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: active ? colors : [cs.outlineVariant, cs.outline.withValues(alpha: .7)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  boxShadow: [if (active) BoxShadow(color: main.withValues(alpha: .35), blurRadius: 10, offset: const Offset(0, 4))],
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CountUp(
                      value: count.toDouble(),
                      format: (v) => '${v.round()}',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.1, color: active ? (dark ? colors.first : main) : cs.outline),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, height: 1.2, fontWeight: FontWeight.w600, color: active ? cs.onSurface : cs.outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

/// نقطة حالة المتجر تنبض بهدوء
class _SalesChart extends StatelessWidget {
  const _SalesChart({required this.series, required this.previous});

  final List<double> series; // [0] = اليوم
  final List<double> previous; // [0] = آخر يوم في الفترة السابقة (مثل series)

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox.shrink();
    final cur = series.reversed.toList();
    // الخادم يرتّب الفترتين من الأحدث للأقدم ← نعكس الاثنتين حتى تتقابل الأيام
    final previous = this.previous.reversed.toList();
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
      belowBarData: BarAreaData(
        show: !dashed,
        gradient: LinearGradient(colors: [c.withValues(alpha: .28), c.withValues(alpha: 0)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
      ),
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
              lineBarsData: [if (previous.length == cur.length) line(previous, cs.outline, dashed: true), line(cur, Brand.sun)],
            ),
          ),
        ),
      ),
    );
  }
}
