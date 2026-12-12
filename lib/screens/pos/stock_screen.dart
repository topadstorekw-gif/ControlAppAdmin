import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';
import 'purchases_screen.dart';
import 'sales_screen.dart';

/// المخزون: قيمة المخزون، حركات المخزون، الأرقام التسلسلية/IMEI، تواريخ الانتهاء
class StockScreen extends StatelessWidget {
  const StockScreen({super.key, this.initial = 0});

  final int initial;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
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
            Tab(text: 'الانتهاء'),
          ],
        ),
      ),
      body: const TabBarView(children: [_Value(), _Movements(), SerialsView(), _Expiry()]),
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
            StatBox('القيمة بسعر البيع', money(v['retail_value']), icon: Icons.sell_rounded, color: Brand.blue),
            StatBox('الربح المتوقع', money(v['expected_profit']), icon: Icons.trending_up_rounded, color: Brand.green),
            StatBox('عدد القطع', '${v['units'] ?? 0}', icon: Icons.widgets_rounded, color: Brand.amber),
            StatBox('أصناف بها مخزون', '${v['items'] ?? 0}', icon: Icons.category_rounded, color: Brand.navy2),
            if (n(v['missing_cost']) > 0) StatBox('بدون تكلفة', '${v['missing_cost']}', icon: Icons.warning_amber_rounded, color: Brand.red),
          ]),
        ],
      );
    });
  }
}

class _Movements extends StatefulWidget {
  const _Movements();

  @override
  State<_Movements> createState() => _MovementsState();
}

class _MovementsState extends State<_Movements> with AutomaticKeepAliveClientMixin {
  String type = '';
  late final ctl = PagedController((page) => Pos.get(context, 'movements', {'type': type, 'page': page}), key: 'movements');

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
    return ListenableBuilder(
      listenable: ctl,
      builder: (context, _) {
        final types = listOf(ctl.meta['types']);
        return Column(
          children: [
            if (types.isNotEmpty)
              FilterChips(
                options: [('', 'الكل', null), for (final t in types) (t['id'].toString(), t['label'].toString(), null)],
                value: type,
                onChanged: (v) {
                  setState(() => type = v);
                  ctl.refresh();
                },
              ),
            Expanded(
              child: PagedList(
                controller: ctl,
                emptyIcon: Icons.swap_vert_rounded,
                itemBuilder: (context, m) {
                  final ch = n(m['change']).toInt();
                  return Card(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ListTile(
                      leading: IconBox(ch >= 0 ? Icons.add_rounded : Icons.remove_rounded, color: ch >= 0 ? Brand.green : Brand.red),
                      title: Text(m['product']?.toString() ?? '—', maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [m['type_label'], m['ref'], m['note'], m['admin'], Fmt.date(m['at'])].where((e) => e != null && e.toString().isNotEmpty).join(' · '),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${ch >= 0 ? '+' : ''}$ch',
                            style: TextStyle(fontWeight: FontWeight.w900, color: ch >= 0 ? Brand.green : Brand.red),
                          ),
                          Text('= ${m['after']}', style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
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

class _Expiry extends StatefulWidget {
  const _Expiry();

  @override
  State<_Expiry> createState() => _ExpiryState();
}

class _ExpiryState extends State<_Expiry> with Loader, AutomaticKeepAliveClientMixin {
  int days = 30;

  @override
  bool get wantKeepAlive => true;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'expiry', {'days': days});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
      children: [
        FilterChips(
          options: const [('7', '7 أيام', null), ('30', '30 يوم', null), ('90', '90 يوم', null), ('365', 'سنة', null)],
          value: '$days',
          onChanged: (v) {
            setState(() => days = int.parse(v));
            reload();
          },
        ),
        Expanded(
          child: body((d) {
            final rows = listOf(d['items']);
            if (rows.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyView(icon: Icons.event_available_rounded, text: 'لا توجد منتجات قريبة الانتهاء'),
                ],
              );
            }
            return ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                for (final r in rows)
                  Card(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ListTile(
                      leading: IconBox(Icons.event_busy_rounded, color: r['expired'] == true ? Brand.red : Brand.amber),
                      title: Text(r['name'].toString()),
                      subtitle: Text('ينتهي ${r['expiry_date']} · ${r['expired'] == true ? 'منتهي' : 'بعد ${r['days']} يوم'} · الكمية ${r['qty']} · ${r['purchase'] ?? ''}'),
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
