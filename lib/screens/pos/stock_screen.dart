import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../orders_screen.dart';
import 'pos_core.dart';
import 'purchases_screen.dart';
import 'sales_screen.dart';

/// المخزون: قيمة المخزون (بالتكلفة)، حركات المخزون، الأرقام التسلسلية/IMEI
class StockScreen extends StatelessWidget {
  const StockScreen({super.key, this.initial = 0});

  final int initial;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: initial,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('المخزون'),
        bottom: const TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: 'القيمة'),
            Tab(text: 'الحركات'),
            Tab(text: 'IMEI / السيريال'),
          ],
        ),
      ),
      body: const TabBarView(children: [_Value(), MovesView(), SerialsView()]),
    ),
  );
}

class _Value extends StatefulWidget {
  const _Value();

  @override
  State<_Value> createState() => _ValueState();
}

class _ValueState extends State<_Value> with Loader, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'inventory/value');

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return body((d) {
      final v = mapOf(d['value']);
      return ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 40),
        children: [
          StatGrid([
            StatBox('القيمة بالتكلفة', money(v['cost_value']), icon: Icons.inventory_2_rounded, color: Brand.teal),
            StatBox('عدد القطع', '${v['units'] ?? 0}', icon: Icons.widgets_rounded, color: Brand.amber),
            StatBox('أصناف بها مخزون', '${v['items'] ?? 0}', icon: Icons.category_rounded, color: Brand.navy2),
            if (n(v['missing_cost']) > 0) StatBox('بدون تكلفة', '${v['missing_cost']}', icon: Icons.warning_amber_rounded, color: Brand.red),
          ]),
        ],
      );
    });
  }
}

/// مجموعات فلتر حركة المخزون (نفس لوحة الويب)
const moveGroups = [
  ('', 'الكل'),
  ('purchase,purchase_cancel', 'شراء'),
  ('pos_sale,pos_void,pos_return,damaged,online_order,preorder,order_change', 'بيع'),
  ('manual,dashboard,app,new,opening,count', 'إدخال يدوي'),
  ('deleted', 'حذف'),
];

const _moveShort = {
  'purchase': 'شراء',
  'purchase_cancel': 'إلغاء شراء',
  'pos_sale': 'بيع',
  'online_order': 'بيع أونلاين',
  // الطلب المحجوز مسبقاً يأخذ الكمية تلقائياً عند وصول البضاعة (متجر matjari 235bdc1)
  'preorder': 'حجز مسبق',
  'pos_void': 'إلغاء بيع',
  'pos_return': 'مرتجع',
  'damaged': 'تالف',
  'order_change': 'تعديل طلب',
  'manual': 'إدخال يدوي',
  'dashboard': 'إدخال يدوي',
  'app': 'إدخال يدوي',
  'new': 'منتج جديد',
  'opening': 'إدخال يدوي',
  'count': 'جرد',
  'deleted': 'حذف منتج',
};

/// حركة المخزون: النوع، المنتج، تغيير الكمية، الكمية الجديدة، التاريخ، المرجع، العميل/المورد
class MovesView extends StatefulWidget {
  const MovesView({super.key, this.from, this.to});

  final String? from, to;

  @override
  State<MovesView> createState() => _MovesViewState();
}

class _MovesViewState extends State<MovesView> with AutomaticKeepAliveClientMixin {
  String type = '';
  late final ctl = PagedController((page) => Pos.get(context, 'movements', {'type': type, 'page': page, 'from': widget.from ?? '', 'to': widget.to ?? ''}), key: 'movements');

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    ctl.refresh();
  }

  @override
  void didUpdateWidget(MovesView old) {
    super.didUpdateWidget(old);
    if (old.from != widget.from || old.to != widget.to) ctl.refresh();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _open(Map<String, dynamic> m) {
    final id = n(m['ref_id']).toInt();
    if (id == 0) return;
    switch (m['ref_type']) {
      case 'sale':
        push(context, SaleDetailScreen(id: id));
      case 'purchase':
        push(context, PurchaseScreen(id: id));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        FilterChips(
          key: const Key('move_types'),
          options: [for (final g in moveGroups) (g.$1, g.$2, null)],
          value: type,
          onChanged: (v) {
            setState(() => type = v);
            ctl.refresh();
          },
        ),
        ListenableBuilder(
          listenable: ctl,
          builder: (context, _) => ctl.meta['total'] == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text('${ctl.meta['total']} حركة', style: const TextStyle(fontSize: 12.5, color: Brand.slate)),
                  ),
                ),
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            emptyIcon: Icons.swap_vert_rounded,
            itemBuilder: (context, m) {
              final ch = n(m['change']).toInt();
              final c = ch >= 0 ? Brand.green : Brand.red;
              final label = _moveShort[m['type']] ?? m['type_label']?.toString() ?? '';
              final canOpen = (m['ref_type'] == 'sale' || m['ref_type'] == 'purchase') && m['ref_id'] != null;
              return Card(
                key: Key('mv_${m['id']}'),
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: canOpen ? () => _open(m) : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                          child: Column(
                            children: [
                              Text(
                                '${ch >= 0 ? '+' : ''}$ch',
                                textDirection: TextDirection.ltr,
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: c),
                              ),
                              Text('= ${m['after']}', style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                    decoration: BoxDecoration(color: Brand.navy2.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
                                    child: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      Fmt.date(m['at']),
                                      style: const TextStyle(fontSize: 11.5, color: Brand.slate),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                m['product']?.toString() ?? '—',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              if (m['ref'] != null || m['party'] != null)
                                Text([if (m['ref'] != null) '#${m['ref']}', if (m['party'] != null) m['party']].join(' · '), style: const TextStyle(fontSize: 12, color: Brand.slate)),
                            ],
                          ),
                        ),
                        if (canOpen) const Icon(Icons.chevron_left_rounded, color: Brand.slate),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// بحث IMEI/الرقم التسلسلي: لمن بيع، متى، الكفالة؛ والحذف للمالك
class SerialsView extends StatefulWidget {
  const SerialsView({super.key});

  @override
  State<SerialsView> createState() => _SerialsViewState();
}

class _SerialsViewState extends State<SerialsView> with Loader, AutomaticKeepAliveClientMixin {
  String q = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'serials', {'q': q});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final owner = context.watch<Session>().role == 'owner';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: SearchField(
            hint: 'IMEI أو الرقم التسلسلي أو المنتج',
            onChanged: (v) {
              q = v;
              reload();
            },
          ),
        ),
        Expanded(
          child: body((d) {
            final rows = listOf(d['serials']);
            if (rows.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyView(icon: Icons.qr_code_2_rounded, text: 'لا توجد أرقام'),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                for (final s in rows)
                  Card(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ListTile(
                      key: Key('sn_${s['id']}'),
                      title: Text(
                        s['serial'].toString(),
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.start,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s['name'].toString()),
                          Text(
                            [
                              s['status_label'],
                              if (s['sale_number'] != null) 'فاتورة ${s['sale_number']}',
                              if (s['order_number'] != null) 'طلب #${s['order_number']}',
                              s['customer'],
                              s['phone'],
                              if (s['sold_at'] != null) Fmt.date(s['sold_at'], time: false),
                              if (s['purchase_number'] != null) 'شراء ${s['purchase_number']}',
                            ].where((e) => e != null && e.toString().isNotEmpty).join(' · '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          if (s['warranty_until'] != null)
                            Text(
                              s['in_warranty'] == true ? 'ضمن الكفالة حتى ${s['warranty_until']}' : 'انتهت الكفالة ${s['warranty_until']}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: s['in_warranty'] == true ? Brand.green : Brand.red),
                            ),
                        ],
                      ),
                      trailing: owner
                          ? IconButton(
                              key: Key('sn_del_${s['id']}'),
                              icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
                              onPressed: () async {
                                if (!await confirm(context, 'حذف الرقم ${s['serial']}؟', ok: 'حذف', danger: true) || !context.mounted) return;
                                if (await Pos.run(context, Pos.delete(context, 'serials/${s['id']}')) != null) reload();
                              },
                            )
                          : null,
                      onTap: s['sale_id'] != null
                          ? () => push(context, SaleDetailScreen(id: n(s['sale_id']).toInt()))
                          // مباع في طلب أونلاين ← يفتح الطلب
                          : s['order_id'] != null
                          ? () => push(context, OrderDetailScreen(orderId: n(s['order_id']).toInt()))
                          : (s['purchase_id'] != null ? () => push(context, PurchaseScreen(id: n(s['purchase_id']).toInt())) : null),
                    ),
                  ),
              ],
            );
          }),
        ),
      ],
    );
  }
}
