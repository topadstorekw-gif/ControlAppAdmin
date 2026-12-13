import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'expenses_screen.dart';
import '../orders_screen.dart';
import 'pos_core.dart';
import 'pos_customers_screen.dart';
import 'pos_settings_screen.dart';
import 'purchases_screen.dart';
import 'reports_screen.dart';
import 'sales_screen.dart';
import 'sell_screen.dart';
import 'stock_screen.dart';
import 'used_screen.dart';

/// الصفحة الرئيسية لنقطة البيع (المحل): بيع جديد + الفواتير + العملاء + المشتريات + التقارير…
class PosHubScreen extends StatefulWidget {
  const PosHubScreen({super.key});

  @override
  State<PosHubScreen> createState() => _PosHubScreenState();
}

class _PosHubScreenState extends State<PosHubScreen> with Loader {
  Map<String, dynamic>? today;
  Map<String, dynamic>? overview;

  @override
  Future<Map<String, dynamic>> fetch() async {
    final boot = await Pos.get(context, 'boot');
    if (boot['ready'] == false) throw ApiException('نقطة البيع تحتاج تحديث قاعدة البيانات: لوحة التحكم ← «تحديث الآن».');
    final can = mapOf(boot['can']);
    if (can['see_cost'] == true && mounted) {
      try {
        final r = await Future.wait([Pos.get(context, 'reports/today'), Pos.get(context, 'overview')]);
        today = r[0];
        overview = r[1];
      } on ApiException catch (_) {
        today = null;
      }
    }
    return boot;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('نقطة البيع'),
      actions: [
        IconButton(key: const Key('pos_search_btn'), tooltip: 'بحث', onPressed: () => push(context, const PosSearchScreen()), icon: const Icon(Icons.search_rounded)),
        if (Pos.cashier != null)
          IconButton(
            tooltip: 'خروج الكاشير',
            onPressed: () async {
              await Pos.logout(context);
              setState(() {});
            },
            icon: const Icon(Icons.logout_rounded),
          ),
      ],
    ),
    body: body((d) {
      final can = mapOf(d['can']);
      final manage = can['see_cost'] == true;
      final t = mapOf(today?['today']);
      final o = overview ?? {};
      var i = 0;
      Widget tile(String key, IconData icon, String label, Color color, Widget page, {String? sub, bool show = true}) => !show
          ? const SizedBox.shrink()
          : FadeSlideIn(
              index: i++,
              child: Pressable(
                onTap: () async {
                  await push(context, page);
                  reload();
                },
                child: Card(
                  key: Key('hub_$key'),
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconBox(icon, color: color, size: 40),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                            if (sub != null)
                              Text(
                                sub,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
      final tiles = [
        tile('sales', Icons.receipt_long_rounded, 'فواتير المحل', Brand.blue, const SalesScreen()),
        tile('customers', Icons.people_alt_rounded, 'عملاء المحل والآجل', Brand.teal, const PosCustomersScreen(), sub: today == null ? null : 'الآجل ${money(today!['receivables'])}'),
        tile(
          'purchases',
          Icons.shopping_cart_rounded,
          'فواتير الشراء',
          Brand.orange,
          const PurchasesScreen(),
          show: can['purchases'] == true,
          sub: n(o['draft_purchases']) > 0 ? '${o['draft_purchases']} مسودة' : null,
        ),
        tile('suppliers', Icons.store_rounded, 'الموردين', Brand.navy2, const SuppliersScreen(), show: can['suppliers'] == true, sub: o['dues'] is Map ? 'مستحق ${money(o['dues']['total'])}' : null),
        tile('expenses', Icons.money_off_rounded, 'المصروفات', Brand.red, const ExpensesScreen(), show: manage),
        tile('reports', Icons.insights_rounded, 'تقارير الشركة', Brand.green, const ReportsScreen(), show: manage),
        tile('stock', Icons.inventory_2_rounded, 'المخزون والحركات', Brand.amber, const StockScreen(), show: manage, sub: o.isEmpty ? null : 'منخفض ${o['low'] ?? 0} · نفد ${o['out'] ?? 0}'),
        tile('serials', Icons.qr_code_2_rounded, 'IMEI / السيريال', Brand.link, const StockScreen(initial: 2), show: manage),
        tile('used', Icons.phone_android_rounded, 'الأجهزة المستعملة', Brand.purple, const UsedDevicesScreen()),
        tile('settings', Icons.tune_rounded, 'إعدادات المحل', Brand.slate, const PosSettingsScreen(), show: manage),
        tile('cashiers', Icons.badge_rounded, 'الكاشيرية', Brand.sun, const CashiersScreen(), show: manage),
      ];
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Pressable(
              onTap: () async {
                await push(context, const SellScreen());
                reload();
              },
              child: Container(
                key: const Key('hub_sell'),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: Brand.accent,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [BoxShadow(color: Brand.yellow.withValues(alpha: .4), blurRadius: 18, offset: const Offset(0, 6))],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.point_of_sale_rounded, size: 44, color: Brand.navy),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'بيع جديد',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Brand.navy),
                          ),
                          Text(Pos.cashier == null ? 'افتح شاشة البيع' : 'الكاشير: ${Pos.cashier}', style: const TextStyle(color: Brand.navy)),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_back_ios_new_rounded, color: Brand.navy, textDirection: TextDirection.ltr),
                  ],
                ),
              ),
            ),
          ),
          if (today != null)
            StatGrid([
              StatBox('مبيعات اليوم', money(t['revenue']), icon: Icons.payments_rounded, color: Brand.teal),
              StatBox('ربح اليوم', money(t['net_profit']), icon: Icons.trending_up_rounded, color: Brand.green),
              StatBox('فواتير المحل اليوم', '${mapOf(t['pos'])['count'] ?? 0}', icon: Icons.storefront_rounded, color: Brand.blue),
              StatBox('طلبات أونلاين اليوم', '${mapOf(t['online'])['count'] ?? 0}', icon: Icons.language_rounded, color: Brand.link),
            ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.2,
              children: tiles.where((w) => w is! SizedBox).toList(),
            ),
          ),
          if (o['recent'] is List && (o['recent'] as List).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: SectionCard(
                title: 'آخر حركات المخزون',
                icon: Icons.swap_vert_rounded,
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Column(
                  children: [
                    for (final m in listOf(o['recent']))
                      Line(
                        m['product']?.toString() ?? '—',
                        sub: '${m['type_label'] ?? ''} · ${Fmt.ago(m['at'])}',
                        amount: '${n(m['change']) >= 0 ? '+' : ''}${m['change']}',
                        amountColor: n(m['change']) >= 0 ? Brand.green : Brand.red,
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

/// بطاقة «المحل اليوم» في الرئيسية (المالك والمدير): مبيعات وربح اليوم + زر بيع جديد
/// تختفي بصمت إذا نقطة البيع غير مفعّلة أو تحتاج «تحديث الآن» أو رمز كاشير
class PosDashCard extends StatefulWidget {
  const PosDashCard({super.key, this.data, this.today, this.storeDue});

  /// بيانات reports/today إن جلبتها الرئيسية (بدون طلب مكرر)
  final Map<String, dynamic>? data;

  /// مبيعات اليوم المجمّعة (المتجر + المحل) من الرئيسية: {sales, orders}
  final Map<String, dynamic>? today;

  /// مجموع طلبات المتجر غير المدفوعة (يُضاف لآجل المحل)
  final num? storeDue;

  @override
  State<PosDashCard> createState() => _PosDashCardState();
}

class _PosDashCardState extends State<PosDashCard> {
  late Map<String, dynamic>? d = widget.data;

  @override
  void initState() {
    super.initState();
    if (d == null) _load();
  }

  @override
  void didUpdateWidget(PosDashCard old) {
    super.didUpdateWidget(old);
    if (widget.data != null && widget.data != old.data) d = widget.data;
  }

  Future<void> _load() async {
    try {
      final r = await apiOf(context).get(Pos.path('reports/today'));
      if (mounted) setState(() => d = r);
    } on ApiException catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (d == null && widget.today == null) return const SizedBox.shrink();
    final t = mapOf(d?['today']);
    final pos = mapOf(t['pos']);
    // مبيعات اليوم = المتجر + المحل
    final all = widget.today;
    final todaySales = all != null ? all['sales'] : (pos.isNotEmpty ? pos['revenue'] : t['revenue']);
    final count = all != null ? all['orders'] : pos['count'];
    // المستحق = آجل المحل + طلبات المتجر غير المدفوعة
    final due = n(d?['receivables']) + n(widget.storeDue);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: _DashTile(
              key: const Key('dash_pos_today'),
              label: 'مبيعات اليوم',
              sub: count == null ? 'المتجر + المحل' : '$count طلب · المتجر + المحل',
              value: money(todaySales),
              icon: Icons.receipt_long_rounded,
              color: Brand.teal,
              onTap: () async {
                await push(context, const OrdersScreen(todayOnly: true, title: 'مبيعات اليوم'));
                _load();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _DashTile(
              key: const Key('dash_pos_due'),
              label: 'المستحق',
              sub: 'غير مدفوع · المتجر + المحل',
              value: money(due),
              icon: Icons.hourglass_bottom_rounded,
              color: due > 0 ? Brand.red : Brand.green,
              onTap: () async {
                await push(context, const OrdersScreen(initialPay: 'due', title: 'الطلبات المستحقة'));
                _load();
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// اختصارات إدارة المحل في الرئيسية (نفس مربعات «المزيد ← نقطة البيع») للمالك والمدير: شبكة 5 × 2 بأيقونات ملوّنة
class PosShortcuts extends StatelessWidget {
  const PosShortcuts({super.key, this.onReturn});

  final VoidCallback? onReturn;

  static const items = <(String, IconData, String, Color)>[
    ('sales', Icons.receipt_long_rounded, 'فواتير المحل', Brand.blue),
    ('customers', Icons.people_alt_rounded, 'العملاء', Brand.teal),
    ('purchases', Icons.shopping_cart_rounded, 'فواتير الشراء', Brand.orange),
    ('suppliers', Icons.store_rounded, 'الموردين', Brand.navy2),
    ('expenses', Icons.money_off_rounded, 'المصروفات', Brand.red),
    ('reports', Icons.insights_rounded, 'التقارير', Brand.green),
    ('stock', Icons.inventory_2_rounded, 'المخزون', Brand.amber),
    ('serials', Icons.qr_code_2_rounded, 'IMEI', Brand.link),
    ('used', Icons.phone_android_rounded, 'المستعمل', Brand.purple),
    ('settings', Icons.tune_rounded, 'الإعدادات', Brand.slate),
    ('cashiers', Icons.badge_rounded, 'الكاشيرية', Brand.sun),
  ];

  static Widget page(String key) => switch (key) {
    'sales' => const SalesScreen(),
    'customers' => const PosCustomersScreen(),
    'purchases' => const PurchasesScreen(),
    'suppliers' => const SuppliersScreen(),
    'expenses' => const ExpensesScreen(),
    'reports' => const ReportsScreen(),
    'stock' => const StockScreen(),
    'serials' => const StockScreen(initial: 2),
    'used' => const UsedDevicesScreen(),
    'settings' => const PosSettingsScreen(),
    _ => const CashiersScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      key: const Key('pos_shortcuts'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  const Icon(Icons.storefront_rounded, size: 20, color: Brand.teal),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text('إدارة المحل', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                  TextButton(
                    key: const Key('pos_shortcuts_all'),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () async {
                      await push(context, const PosHubScreen());
                      onReturn?.call();
                    },
                    child: const Text('نقطة البيع'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.05,
              children: [
                for (final (key, icon, label, color) in items)
                  InkWell(
                    key: Key('sc_$key'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await push(context, page(key));
                      onReturn?.call();
                    },
                    child: Column(
                      children: [
                        const SizedBox(height: 6),
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(14)),
                          child: Icon(icon, color: color, size: 24),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2, color: cs.onSurface),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// مربع قابل للضغط في الرئيسية (مبيعات اليوم / الآجل)
class _DashTile extends StatelessWidget {
  const _DashTile({super.key, required this.label, required this.sub, required this.value, required this.icon, required this.color, required this.onTap});

  final String label, sub, value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: .25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: color),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.outline),
            ),
          ],
        ),
      ),
    ),
  );
}
