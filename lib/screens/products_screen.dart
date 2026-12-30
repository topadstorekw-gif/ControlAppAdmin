import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'catalog/product_images.dart';
import 'home_shell.dart';
import 'pos/pos_core.dart';
import 'pos/reports_screen.dart';
import 'pos/scan_screen.dart';
import 'product_extras.dart';
import 'product_grid_screen.dart';
import 'product_options.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key, this.initialStock = ''});

  final String initialStock;

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  late String filter = widget.initialStock;
  String q = '';
  late final PagedController ctl;
  int _seen = 0;

  /// تحديد عدة منتجات (ضغطة مطوّلة): إظهار/إخفاء/حذف ← POST admin/products/bulk {action: show|hide|delete, ids}
  final Map<int, Map<String, dynamic>> sel = {};

  void _toggle(Map<String, dynamic> p) => setState(() {
    final id = (p['id'] as num).toInt();
    sel.containsKey(id) ? sel.remove(id) : sel[id] = p;
  });

  Future<void> _bulk(String action) async {
    final n = sel.length;
    final names = sel.values.take(3).map((p) => '«${p['name']}»').join('، ');
    final what = n == 1 ? 'منتج واحد' : (n == 2 ? 'منتجين' : '$n ${n <= 10 ? 'منتجات' : 'منتج'}');
    if (action == 'hide' && !await confirm(context, 'إخفاء $what من المتجر؟ العملاء ما يشوفونها، وتقدر ترجعها بأي وقت.', ok: 'إخفاء')) return;
    if (!mounted) return;
    if (action == 'delete') {
      final units = sel.values.where((p) => !isExternal(p)).fold<int>(0, (t, p) => t + ((p['stock'] as num?)?.toInt() ?? 0));
      final value = sel.values.where((p) => !isExternal(p)).fold<double>(0, (t, p) => t + ((p['cost'] as num?) ?? 0) * ((p['stock'] as num?) ?? 0));
      final ok = await confirm(
        context,
        'حذف $what نهائياً؟\n$names${n > 3 ? '…' : ''}\n\n'
        '${units > 0 ? '• كمياتها الظاهرة ($units قطعة${value > 0 ? '، تكلفتها ${Fmt.money(value)}' : ''}) تطلع من المخزون ورأس المال.\n' : ''}'
        '• الطلبات القديمة تحتفظ بالاسم والسعر.\n'
        '• ⚠️ ما تقدر ترجعها بعد الحذف.\n\n'
        'إذا تبي توقف بيعها بس، اختر «إخفاء».',
        ok: 'حذف $what',
        danger: true,
      );
      if (!ok) return;
    }
    if (!mounted) return;
    final r = await run(apiOf(context).post('admin/products/bulk', {'action': action, 'ids': sel.keys.toList()}));
    if (r == null || !mounted) return;
    setState(sel.clear);
    ctl.refresh();
  }

  Widget _bulkBar() => SafeArea(
    child: Padding(
      key: const Key('bulk_bar'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          for (final (a, label, icon, color) in const [
            ('show', 'إظهار', Icons.visibility_rounded, Brand.green),
            ('hide', 'إخفاء', Icons.visibility_off_rounded, Brand.slate),
            ('delete', 'حذف', Icons.delete_outline_rounded, Brand.red),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FilledButton.icon(
                  key: Key('bulk_$a'),
                  style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6)),
                  onPressed: () => _bulk(a),
                  icon: Icon(icon, size: 18),
                  label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  /// فلتر العلامة التجارية (brand= في admin/products)
  Map<String, dynamic>? brand;
  List<Map<String, dynamic>> brands = [];

  @override
  void initState() {
    super.initState();
    ctl = PagedController(
      (page) => apiOf(context).get('admin/products', {
        'page': page,
        'q': q,
        if (filter == 'low' || filter == 'out') 'stock': filter,
        if (filter == 'visible' || filter == 'hidden') 'status': filter,
        if (filter == 'has_cost' || filter == 'no_cost') 'filter': filter,
        if (filter == 'no_desc') 'seo': 'no_desc',
        'brand': ?brand?['id'],
      }),
      key: 'products',
    );
    _loadBrands();
    _showHidden();
  }

  /// المالك: لا يوجد منتج مخفي من قائمة اللوحة. المنتجات التي عليها in_dashboard=false (عدا الأجهزة المستعملة، لها صفحتها)
  /// تُعاد للقائمة تلقائياً ← POST systempos/products/{id}/flags {in_dashboard: true}. بدون صلاحية/نقطة بيع: لا شيء.
  Future<void> _showHidden() async {
    final api = apiOf(context);
    try {
      final rows = <Map<String, dynamic>>[];
      for (var page = 1, pages = 1; page <= pages && page <= 20; page++) {
        final r = await api.get('admin/products', {'filter': 'hidden_dash', 'page': page});
        pages = (r['pages'] as num? ?? 1).toInt();
        rows.addAll(((r['products'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).where((p) => p['in_dashboard'] == false));
      }
      if (rows.isEmpty) return;
      final used = await api.get('admin/systempos/used', {'status': 'all'});
      final usedIds = ((used['devices'] ?? []) as List).map((d) => (d as Map)['id']).toSet();
      var n = 0;
      for (final p in rows.where((p) => !usedIds.contains(p['id']))) {
        try {
          await api.post('admin/systempos/products/${p['id']}/flags', {'in_dashboard': true});
          n++;
        } on ApiException {
          //
        }
      }
      if (n > 0 && mounted) {
        ctl.refresh();
        _loadBrands();
      }
    } on ApiException {
      // لا صلاحية أو نقطة البيع غير مفعّلة
    }
  }

  Future<void> _loadBrands() async {
    try {
      final r = await apiOf(context).get('admin/brands');
      if (!mounted) return;
      setState(() {
        brands = ((r['brands'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).where((b) => (b['products'] as num? ?? 0) > 0).toList()
          ..sort((a, b) => (b['products'] as num? ?? 0).compareTo(a['products'] as num? ?? 0));
      });
    } on ApiException {
      // بدون صلاحية العلامات: لا يظهر الفلتر
    }
  }

  static String brandName(Map b) => (b['name_ar'] ?? '').toString().trim().isNotEmpty ? b['name_ar'].toString() : (b['name'] ?? '').toString();

  void _setBrand(Map<String, dynamic>? b) {
    setState(() => brand = b);
    ctl.refresh();
  }

  Future<void> _brandSheet() async {
    if (brands.isEmpty) await _loadBrands();
    if (!mounted) return;
    if (brands.isEmpty) {
      toast('تعذّر تحميل العلامات التجارية، حاول مرة ثانية.', error: true);
      return;
    }
    var search = '';
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final n = NumInput.norm(search).toLowerCase();
          final list = brands.where((b) => n.isEmpty || '${b['name']} ${b['name_ar']}'.toLowerCase().contains(n)).toList();
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: .7,
            maxChildSize: .92,
            builder: (c, scroll) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    key: const Key('brand_search'),
                    decoration: const InputDecoration(hintText: 'ابحث عن علامة تجارية', prefixIcon: Icon(Icons.search_rounded), isDense: true),
                    onChanged: (v) => set(() => search = v),
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scroll,
                    children: [
                      ListTile(
                        key: const Key('brand_all'),
                        leading: const Icon(Icons.apps_rounded),
                        title: const Text('كل العلامات'),
                        trailing: brand == null ? const Icon(Icons.check_circle_rounded, color: Brand.green) : null,
                        onTap: () => Navigator.pop(c, <String, dynamic>{}),
                      ),
                      for (final b in list)
                        ListTile(
                          key: Key('brand_pick_${b['id']}'),
                          leading: NetImage(b['logo']?.toString(), size: 40, radius: 8),
                          title: Text(brandName(b), style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${b['products'] ?? 0} منتج'),
                          trailing: brand?['id'] == b['id'] ? const Icon(Icons.check_circle_rounded, color: Brand.green) : null,
                          onTap: () => Navigator.pop(c, b),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    _setBrand(picked.isEmpty ? null : picked);
  }

  /// صف العلامات: زر يفتح القائمة كاملة مع البحث + أكثر العلامات منتجات للاختيار السريع
  Widget _brandBar() {
    final cs = Theme.of(context).colorScheme;
    final sel = brand;
    final quick = [?sel, ...brands.where((b) => b['id'] != sel?['id']).take(12)];
    return SizedBox(
      height: 44,
      child: ListView(
        key: const Key('brand_bar'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        children: [
          ActionChip(key: const Key('brand_filter'), avatar: const Icon(Icons.sell_rounded, size: 18), label: Text(sel == null ? 'كل العلامات ▾' : 'العلامة ▾'), onPressed: _brandSheet),
          const SizedBox(width: 6),
          for (final b in quick) ...[
            FilterChip(
              key: Key('brand_${b['id']}'),
              selected: sel?['id'] == b['id'],
              showCheckmark: false,
              avatar: (b['logo'] ?? '').toString().isEmpty ? null : NetImage(b['logo'].toString(), size: 22, radius: 4),
              label: Text(sel?['id'] == b['id'] ? '${brandName(b)}  ✕' : brandName(b)),
              selectedColor: cs.secondaryContainer,
              onSelected: (_) => _setBrand(sel?['id'] == b['id'] ? null : b),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = context.watch<SyncState>().version;
    if (v != _seen) {
      _seen = v;
      if (ctl.page > 0) ctl.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final seesCost = ctl.meta['sees_cost'] == true || s.role == 'owner' || s.role == 'manager';
    return Scaffold(
      appBar: sel.isEmpty
          ? AppBar(
              title: Text(context.tr('products')),
              actions: [
                if (s.can('products_edit'))
                  ListenableBuilder(
                    listenable: ctl,
                    builder: (_, _) => ctl.items.isEmpty
                        ? const SizedBox.shrink()
                        : IconButton(key: const Key('bulk_start'), tooltip: 'تحديد عدة منتجات', icon: const Icon(Icons.checklist_rounded), onPressed: () => _toggle(ctl.items.first)),
                  ),
              ],
            )
          : AppBar(
              leading: IconButton(key: const Key('bulk_cancel'), icon: const Icon(Icons.close_rounded), onPressed: () => setState(sel.clear)),
              title: Text('محدد: ${sel.length}'),
              actions: [
                TextButton(
                  key: const Key('bulk_all'),
                  onPressed: () => setState(() {
                    for (final p in ctl.items) {
                      sel[(p['id'] as num).toInt()] = p;
                    }
                  }),
                  child: const Text('تحديد الظاهر'),
                ),
              ],
            ),
      bottomNavigationBar: sel.isEmpty ? null : _bulkBar(),
      floatingActionButton: s.can('products_edit') && sel.isEmpty
          ? FloatingActionButton(
              heroTag: 'new-product',
              onPressed: () async {
                await push(context, const ProductEditScreen());
                ctl.refresh();
              },
              child: const Icon(Icons.add_rounded),
            )
          : null,
      body: Column(
        children: [
          SearchField(
            hint: context.l.isAr ? 'ابحث بالاسم أو SKU أو الباركود' : context.tr('search_products'),
            onScan: () => (productSkuScanner ?? (ctx) => scanCode(ctx, title: 'امسح باركود المنتج'))(context),
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
          FilterChips(
            key: const Key('product_filter'),
            value: filter,
            options: [
              ('', context.tr('all'), null),
              ('low', context.tr('low_stock'), null),
              ('out', context.tr('out_of_stock'), null),
              ('visible', context.tr('visible'), null),
              ('hidden', context.tr('hidden'), null),
              if (seesCost) ('has_cost', context.l.isAr ? 'فيها تكلفة' : 'Has cost', null),
              if (seesCost) ('no_cost', context.l.isAr ? 'بدون تكلفة' : 'No cost', null),
              ('no_desc', context.l.isAr ? 'بدون وصف بحث' : 'No SEO description', null),
            ],
            onChanged: (v) {
              setState(() => filter = v);
              ctl.refresh();
            },
          ),
          _brandBar(),
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              if (ctl.meta['total'] == null) return const SizedBox.shrink();
              final cs = ctl.meta['cost_summary'];
              final cap = ctl.meta['capital'];
              final ar = context.l.isAr;
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${ctl.meta['total']} ${context.tr('products')}', style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5)),
                    // رأس المال: الكمية المتوفرة × التكلفة لكل المنتجات المطابقة للبحث/الفلتر (كل الصفحات) — للمالك والمدير
                    if (cap is Map)
                      Container(
                        key: const Key('products_capital'),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Brand.orange.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                        child: Row(
                          children: [
                            const Icon(Icons.account_balance_wallet_rounded, size: 18, color: Brand.amber),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${ar ? 'رأس المال' : 'Capital'} ${Fmt.money(cap['value'] as num?, ar: ar)}',
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Brand.amber),
                                  ),
                                  Text(
                                    '${cap['units'] ?? 0} ${ar ? 'قطعة متوفرة × سعر التكلفة' : 'units in stock × cost'}',
                                    style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.outline),
                                  ),
                                ],
                              ),
                            ),
                            if ((cap['missing_cost'] as num? ?? 0) > 0 && filter != 'no_cost')
                              TextButton(
                                key: const Key('capital_missing'),
                                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: Brand.red),
                                onPressed: () {
                                  setState(() => filter = 'no_cost');
                                  ctl.refresh();
                                },
                                child: Text('⚠️ ${cap['missing_cost']} ${ar ? 'بدون تكلفة' : 'no cost'}', style: const TextStyle(fontSize: 12)),
                              ),
                          ],
                        ),
                      ),
                    // ملخص «فيها تكلفة»: القطع وقيمتها بالتكلفة وبسعر البيع
                    if (cs is Map)
                      Container(
                        key: const Key('cost_summary'),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          '${cs['units']} ${ar ? 'قطعة' : 'units'} · ${ar ? 'بالتكلفة' : 'at cost'} ${Fmt.money(cs['cost_value'] as num?, ar: ar)} · ${ar ? 'بسعر البيع' : 'at price'} ${Fmt.money(cs['retail_value'] as num?, ar: ar)}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.inventory_2_outlined,
              itemBuilder: (context, p) => _ProductTile(
                product: p,
                onChanged: ctl.refresh,
                canEdit: s.can('stock_edit'),
                selected: sel.isEmpty ? null : sel.containsKey((p['id'] as num).toInt()),
                onSelect: s.can('products_edit') ? () => _toggle(p) : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product, required this.onChanged, required this.canEdit, this.selected, this.onSelect});

  /// null = خارج وضع التحديد
  final bool? selected;
  final VoidCallback? onSelect;

  final Map<String, dynamic> product;
  final VoidCallback onChanged;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final stock = (p['stock'] as num?)?.toInt() ?? 0;
    final low = (p['low_stock'] as num?)?.toInt() ?? 0;
    final ext = isExternal(p);
    final stockStatus = stock == 0 ? 'cancelled' : (stock <= low && !ext ? 'pending' : 'completed');
    final ar = context.l.isAr;
    return Card(
      key: Key('pt_${p['id']}'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      color: selected == true ? Brand.teal.withValues(alpha: .14) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onLongPress: onSelect,
        onTap: () async {
          if (selected != null) return onSelect?.call();
          await push(context, ProductDetailScreen(productId: (p['id'] as num).toInt()));
          onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (selected != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 10),
                  child: Icon(selected! ? Icons.check_circle_rounded : Icons.circle_outlined, color: selected! ? Brand.teal : Theme.of(context).colorScheme.outline),
                ),
              Opacity(opacity: p['is_visible'] == true ? 1 : .45, child: NetImage(p['image']?.toString(), size: 60)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p['name'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          Fmt.money(p['price'] as num?, ar: ar),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        if (p['compare_at_price'] != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            Fmt.money(p['compare_at_price'] as num?, ar: ar),
                            style: TextStyle(decoration: TextDecoration.lineThrough, fontSize: 12, color: Theme.of(context).colorScheme.outline),
                          ),
                        ],
                      ],
                    ),
                    // بدون وصف مختصر ولا وصف جوجل (no_desc من الخادم)
                    if (p['no_desc'] == true)
                      Padding(
                        key: Key('no_desc_${p['id']}'),
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          ar ? '⚠️ بدون وصف بحث' : '⚠️ No SEO description',
                          style: const TextStyle(fontSize: 11.5, color: Brand.amber, fontWeight: FontWeight.w700),
                        ),
                      ),
                    // التكلفة تحت السعر (لمن يرى التكلفة)
                    if (p['cost'] != null && !ext)
                      Text(
                        '${ar ? 'التكلفة' : 'Cost'} ${Fmt.money(p['cost'] as num?, ar: ar)}',
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (ext) ExternalChip(key: Key('ext_${p['id']}')),
                        StatusChip(stockStatus, label: ext ? availableLabel(stock > 0, ar) : '${context.tr('stock')}: $stock', dense: true),
                        if (p['has_options'] == true)
                          StatusChip(
                            (p['option_out'] as num? ?? 0) > 0 ? 'pending' : 'processing',
                            key: Key('opts_${p['id']}'),
                            label: '${p['option_count']} ${ar ? 'خيارات' : 'options'}${(p['option_out'] as num? ?? 0) > 0 ? ' · ${p['option_out']} ${ar ? 'نافد' : 'out'}' : ''}',
                            dense: true,
                          ),
                        if (p['is_visible'] != true) StatusChip('refunded', label: context.tr('hidden'), dense: true),
                        if ((p['sku'] ?? '').toString().isNotEmpty) Text(p['sku'].toString(), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.outline)),
                      ],
                    ),
                  ],
                ),
              ),
              if (canEdit && selected == null)
                IconButton(
                  key: Key('quick_${p['id']}'),
                  tooltip: context.l.isAr ? 'تحرير سريع' : 'Quick edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    // له خيارات: السعر والكمية لكل خيار من المحرر الكامل
                    if (p['has_options'] == true) {
                      if (await openProductEditor(context, p['id']) != null) onChanged();
                      return;
                    }
                    if (await showQuickEdit(context, p)) onChanged();
                  },
                ),
              if (canEdit && !ext && selected == null && p['has_options'] != true)
                IconButton(
                  tooltip: context.tr('add_stock'),
                  icon: const Icon(Icons.add_box_outlined),
                  onPressed: () async {
                    final r = await showStockSheet(context, (p['id'] as num).toInt(), stock, low);
                    if (r != null) onChanged();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// للاختبارات: بديل ماسح الكاميرا لخانة SKU
@visibleForTesting
Future<String?> Function(BuildContext context)? productSkuScanner;

/// التحرير السريع: السعر، سعر الخصم، التكلفة، الكمية، SKU ← PATCH admin/products/{id}/quick (السعر نفسه للمتجر والمحل)
Future<bool> showQuickEdit(BuildContext context, Map<String, dynamic> p) async {
  final ar = context.l.isAr;
  String s(dynamic v) => v == null ? '' : (v is num ? v.toString() : v.toString());
  final onSale = p['compare_at_price'] != null;
  final price = TextEditingController(text: s(onSale ? p['compare_at_price'] : p['price']));
  final sale = TextEditingController(text: onSale ? s(p['price']) : '');
  final cost = TextEditingController(text: s(p['cost']));
  final stock = TextEditingController(text: s(p['stock'] ?? 0));
  final sku = TextEditingController(text: s(p['sku']));
  // الكمية اللي ظهرت عند الفتح: لو ما تغيّرت ما يلمس الخادم المخزون، ولو تغيّر المخزون (بيع) بعد الفتح يرجع 409 stock_changed
  int? stockSeen = int.tryParse(stock.text.trim());
  // منتج خارجي: «متوفر للبيع» بدل الكمية، وبدون تكلفة
  var extOn = (stockSeen ?? 0) > 0;
  while (true) {
    if (!context.mounted) return false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (c) {
        Widget f(TextEditingController ctl, String label, {bool decimal = true, bool text = false, Key? key, Widget? suffix}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: key,
            controller: ctl,
            keyboardType: text ? TextInputType.text : TextInputType.numberWithOptions(decimal: decimal),
            inputFormatters: numFmt(text ? TextInputType.text : TextInputType.numberWithOptions(decimal: decimal)),
            decoration: InputDecoration(labelText: label, suffixIcon: suffix),
          ),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(p['name'].toString(), style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              f(price, ar ? 'سعر البيع (المتجر والمحل)' : 'Price (store & shop)', key: const Key('quick_price')),
              f(sale, ar ? 'سعر الخصم (اختياري)' : 'Sale price (optional)'),
              if (!isExternal(p)) ...[f(cost, ar ? 'التكلفة (اختياري)' : 'Cost (optional)'), f(stock, ar ? 'الكمية' : 'Quantity', decimal: false, key: const Key('quick_stock'))],
              f(
                sku,
                'SKU',
                text: true,
                key: const Key('quick_sku'),
                suffix: IconButton(
                  key: const Key('quick_sku_scan'),
                  tooltip: ar ? 'مسح بالكاميرا' : 'Scan',
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () async {
                    final v = await (productSkuScanner ?? (ctx) => scanCode(ctx, title: 'امسح باركود المنتج'))(c);
                    if (v != null && v.isNotEmpty) sku.text = v;
                  },
                ),
              ),
              if (isExternal(p))
                StatefulBuilder(
                  builder: (_, set) => ExternalSwitch(key: const Key('quick_ext_on'), value: extOn, onChanged: (v) => set(() => extOn = v)),
                ),
              FilledButton(key: const Key('quick_save'), onPressed: () => Navigator.pop(c, true), child: Text(c.tr('save'))),
            ],
          ),
        );
      },
    );
    if (ok != true || !context.mounted) return false;
    if (sku.text.trim().isEmpty && s(p['sku']).isNotEmpty) {
      toast(ar ? 'لا يمكن مسح SKU — اكتب رمزاً جديداً بدلاً منه.' : 'SKU can\'t be cleared — enter a new one instead.', error: true);
      return false;
    }
    double? d(TextEditingController c) => double.tryParse(NumInput.norm(c.text.trim()));
    final api = apiOf(context);
    try {
      final r = await api.patch('admin/products/${p['id']}/quick', {
        'price': d(price),
        'sale_price': sale.text.trim().isEmpty ? '' : d(sale),
        // فارغ = مسح التكلفة (الخادم يحوّل '' إلى null)
        if (!isExternal(p)) 'cost': cost.text.trim().isEmpty ? '' : d(cost),
        'stock_qty': isExternal(p) ? externalQty(extOn, stockSeen) : int.tryParse(NumInput.norm(stock.text.trim())),
        'stock_seen': stockSeen,
        'sku': sku.text.trim(),
      });
      toast(r['message']?.toString() ?? '');
      return true;
    } on ApiException catch (e) {
      toast(e.message, error: true);
      if (e.code != 'stock_changed' || !context.mounted) return false;
      // المخزون تغيّر بعد فتح النافذة: نجيب الكمية الحالية ونفتح النافذة مرة ثانية بنفس القيم
      final now = await currentStock(api, p['id']) ?? stockFromMessage(e.message);
      if (now == null || !context.mounted) return false;
      stockSeen = now;
      stock.text = '$now';
      p['stock'] = now;
      p['is_external'] = false; // هذا الرد للمنتج العادي فقط: لو كان خارجياً فقد رجع عادياً من اللوحة
    }
  }
}

/// الكمية المرسلة لمنتج خارجي: نفس الرقم إذا لم يتغير التوفر، وإلا 1 (متوفر) أو 0 (متوقف) — الخادم يثبّتها
int externalQty(bool on, int? seen) => on == ((seen ?? 0) > 0) ? (seen ?? 0) : (on ? 1 : 0);

/// الكمية الحالية للمنتج من الخادم (بعد رد 409 stock_changed)
Future<int?> currentStock(ApiClient api, dynamic id) async {
  try {
    final r = await api.get('admin/products/$id');
    return ((r['product'] as Map?)?['stock_qty'] as num?)?.toInt();
  } on ApiException {
    return null;
  }
}

/// «الكمية تغيّرت إلى 7 …» ← 7
int? stockFromMessage(String m) => int.tryParse(RegExp(r'(\d+)').firstMatch(NumInput.norm(m))?.group(1) ?? '');

/// الربح المتوقع للقطعة من السعر والتكلفة
class _ProfitHint extends StatelessWidget {
  const _ProfitHint({required this.price, required this.cost});

  final String price;
  final String cost;

  @override
  Widget build(BuildContext context) {
    final p = double.tryParse(price.trim().replaceAll(',', '.'));
    final c = double.tryParse(cost.trim().replaceAll(',', '.'));
    if (p == null || c == null || p <= 0) return const SizedBox.shrink();
    final ar = context.l.isAr;
    final profit = p - c;
    final color = profit < 0 ? Colors.red.shade700 : Colors.green.shade700;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        key: const Key('profit_hint'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
        child: Text(
          '${ar ? 'الربح للقطعة' : 'Profit / unit'}: ${Fmt.money(profit, ar: ar)}  ·  ${(profit / p * 100).toStringAsFixed(1)}%',
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// نافذة المخزون: إضافة كمية / خصم / تحديد الكمية + حد التنبيه
Future<Map<String, dynamic>?> showStockSheet(BuildContext context, int productId, int current, int threshold) => showModalBottomSheet<Map<String, dynamic>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _StockSheet(productId: productId, current: current, threshold: threshold),
);

class _StockSheet extends StatefulWidget {
  const _StockSheet({required this.productId, required this.current, required this.threshold});

  final int productId;
  final int current;
  final int threshold;

  @override
  State<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends State<_StockSheet> {
  String mode = 'add';
  final qty = TextEditingController();
  late final TextEditingController low = TextEditingController(text: '${widget.threshold}');

  int get n => int.tryParse(qty.text) ?? 0;
  int get result => switch (mode) {
    'add' => widget.current + n,
    'subtract' => widget.current - n,
    _ => n,
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr('update_stock'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'add', icon: const Icon(Icons.add), label: Text(context.tr('add_stock'))),
            ButtonSegment(value: 'subtract', icon: const Icon(Icons.remove), label: Text(context.tr('subtract_stock'))),
            ButtonSegment(value: 'set', icon: const Icon(Icons.edit), label: Text(context.tr('set_stock'))),
          ],
          selected: {mode},
          onSelectionChanged: (v) => setState(() => mode = v.first),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('stock_qty'),
                controller: qty,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: numInput,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                decoration: InputDecoration(labelText: context.tr('quantity')),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 110,
              child: TextField(
                controller: low,
                keyboardType: TextInputType.number,
                inputFormatters: numInput,
                textAlign: TextAlign.center,
                decoration: InputDecoration(labelText: context.tr('low_threshold')),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final q in [1, 5, 10, 25, 50]) ActionChip(label: Text('+$q'), onPressed: () => setState(() => qty.text = '${n + q}')),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          '${widget.current}  →  $result',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: result < 0 ? Colors.red : Theme.of(context).colorScheme.primary),
        ),
        const SizedBox(height: 14),
        BusyButton(
          key: const Key('save_stock'),
          label: context.tr('save'),
          icon: Icons.check_rounded,
          onPressed: result < 0 || (qty.text.isEmpty && mode != 'set')
              ? null
              : () async {
                  final r = await run(
                    apiOf(context).post('products/${widget.productId}/stock', {'mode': mode, 'qty': n, if (int.tryParse(low.text) != null) 'low_stock_threshold': int.parse(low.text)}),
                  );
                  if (r != null && context.mounted) Navigator.pop(context, r);
                },
        ),
      ],
    ),
  );
}

class ProductDetailScreen extends StatefulWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final int productId;

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() async => Map<String, dynamic>.from((await apiOf(context).get('admin/products/${widget.productId}'))['product'] as Map);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('product_details')),
        actions: [
          // مبيعات المنتج (المحل + الأونلاين) والربح — للمالك والمدير
          if (data != null && (s.role == 'owner' || s.role == 'manager'))
            IconButton(
              key: const Key('product_sales'),
              tooltip: ar ? 'مبيعات المنتج' : 'Product sales',
              icon: const Icon(Icons.insights_rounded),
              onPressed: () => push(context, ProductSalesScreen(productId: widget.productId)),
            ),
          if (data != null && s.can('products_edit'))
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final r = await openProductEditor(context, widget.productId);
                if (r != null && mounted) setState(() => data = r);
              },
            ),
          if (data != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                final api = apiOf(context);
                switch (v) {
                  case 'open':
                    launchUrl(Uri.parse('${api.baseUrl}/p/${Uri.encodeComponent(data!['slug'].toString())}'), mode: LaunchMode.externalApplication);
                  case 'dup':
                    final r = await run(api.post('admin/products/${widget.productId}/duplicate'));
                    if (r?['product'] is Map && context.mounted) {
                      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: (r!['product']['id'] as num).toInt())));
                    }
                  case 'delete':
                    if (await confirm(context, context.tr('delete_product_q'), ok: context.tr('delete'), danger: true)) {
                      final r = await run(api.delete('admin/products/${widget.productId}'));
                      if (r != null && context.mounted) Navigator.pop(context);
                    }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'open',
                  child: ListTile(leading: const Icon(Icons.open_in_new), title: Text(context.tr('open_in_store'))),
                ),
                if (s.can('products_edit'))
                  PopupMenuItem(
                    value: 'dup',
                    child: ListTile(leading: const Icon(Icons.copy_all_outlined), title: Text(context.tr('duplicate'))),
                  ),
                if (s.can('products_edit'))
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: const Icon(Icons.delete_outline, color: Colors.red),
                      title: Text(context.tr('delete')),
                    ),
                  ),
              ],
            ),
        ],
      ),
      body: body((p) {
        final images = ((p['images'] ?? []) as List).cast<Map>();
        final stock = (p['stock_qty'] as num?)?.toInt() ?? 0;
        final low = (p['low_stock_threshold'] as num?)?.toInt() ?? 0;
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            if (images.isNotEmpty)
              SizedBox(
                height: 220,
                child: PageView(
                  children: [for (final i in images) Padding(padding: const EdgeInsets.all(12), child: NetImage(i['url']?.toString(), size: 400, radius: 18))],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p['name_ar'].toString(), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  if ((p['name_en'] ?? '').toString().isNotEmpty) Text(p['name_en'].toString(), style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        Fmt.money((p['sale_price'] ?? p['price']) as num?, ar: ar),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      if (p['sale_price'] != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          Fmt.money(p['price'] as num?, ar: ar),
                          style: TextStyle(decoration: TextDecoration.lineThrough, color: Theme.of(context).colorScheme.outline),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (p['option_set'] is Map) ProductOptionsSummary(product: p),
            // له خيارات: التوفر والكمية لكل خيار من التعديل
            if (isExternal(p) && p['option_set'] is Map)
              const SizedBox.shrink()
            else if (isExternal(p))
              SectionCard(
                title: ar ? 'منتج خارجي' : 'External product',
                icon: Icons.storefront_rounded,
                child: ExternalSwitch(
                  key: const Key('ext_available'),
                  value: stock > 0,
                  onChanged: !s.can('stock_edit')
                      ? null
                      : (v) async {
                          final r = await run(apiOf(context).post('products/${widget.productId}/stock', {'mode': 'set', 'qty': v ? 1 : 0}));
                          if (r == null || !mounted) return;
                          toast(r['message']?.toString() ?? '');
                          setState(() => data!['stock_qty'] = r['stock'] ?? (v ? 1 : 0));
                        },
                ),
              )
            else
              SectionCard(
                title: context.tr('stock'),
                icon: Icons.inventory_rounded,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$stock',
                            key: const Key('stock_value'),
                            style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: Fmt.statusColor(stock == 0 ? 'cancelled' : (stock <= low ? 'pending' : 'completed'))),
                          ),
                          Text('${context.tr('low_threshold')}: $low', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                        ],
                      ),
                    ),
                    if (s.can('stock_edit') && p['option_set'] is! Map)
                      FilledButton.icon(
                        key: const Key('open_stock'),
                        onPressed: () async {
                          final r = await showStockSheet(context, widget.productId, stock, low);
                          if (r != null) reload();
                        },
                        icon: const Icon(Icons.add_box_outlined),
                        label: Text(context.tr('update_stock')),
                      ),
                  ],
                ),
              ),
            SectionCard(
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('show_in_store')),
                    value: p['is_visible'] == true,
                    onChanged: !s.can('products_edit')
                        ? null
                        : (v) async {
                            final r = await run(apiOf(context).patch('admin/products/${widget.productId}/visible', {'is_visible': v}));
                            if (r != null) setState(() => data!['is_visible'] = v);
                          },
                  ),
                  KV(context.tr('sku'), (p['sku'] ?? '—').toString()),
                  if ((p['barcode'] ?? '').toString().isNotEmpty) KV(ar ? 'الباركود' : 'Barcode', p['barcode'].toString()),
                  KV(context.tr('weight'), (p['weight_kg'] ?? '—').toString()),
                  if (p['preorder'] == true) KV(ar ? 'حجز مسبق' : 'Pre-order', (p['preorder_note'] ?? '').toString().isEmpty ? '✓' : p['preorder_note'].toString()),
                  KV(context.tr('featured'), p['is_featured'] == true ? '✓' : '—'),
                  KV(ar ? 'آخر تحديث' : 'Updated', Fmt.date(p['updated_at'], ar: ar)),
                ],
              ),
            ),
            // options يرجع فقط إذا نقطة البيع مفعّلة
            if (p['options'] != null && p['option_set'] is! Map && s.can('products_edit')) ProductOptionsCard(product: p, onReturn: reload),
            if ((p['short_description'] ?? '').toString().isNotEmpty) SectionCard(title: context.tr('short_desc'), child: Text(p['short_description'].toString())),
            if (((p['highlights'] ?? []) as List).isNotEmpty)
              SectionCard(
                title: ar ? 'المميزات' : 'Highlights',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final h in (p['highlights'] as List)) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text('• $h'))],
                ),
              ),
            if (((p['specs'] ?? []) as List).isNotEmpty)
              SectionCard(
                title: ar ? 'المواصفات' : 'Specs',
                child: Column(children: [for (final sp in (p['specs'] as List).cast<Map>()) KV(sp['k'].toString(), sp['v'].toString())]),
              ),
            if (plainDescription(p['description']?.toString()).isNotEmpty)
              SectionCard(
                title: ar ? 'وصف المنتج' : 'Description',
                child: Text(plainDescription(p['description']?.toString()), style: const TextStyle(height: 1.6)),
              ),
          ],
        );
      }),
    );
  }
}

/// المحرر الكامل ببيانات المنتج الحالية من الخادم (لا نسخة قديمة من الشاشة: قد تمسح خيارات أُضيفت من الويب). null = لم يُحفظ
Future<Map<String, dynamic>?> openProductEditor(BuildContext context, dynamic id) async {
  final nav = Navigator.of(context, rootNavigator: true);
  // يمنع ضغطة ثانية أثناء التحميل
  final wait = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
  );
  nav.push(wait);
  final r = await run(apiOf(context).get('admin/products/$id'), toastOk: false);
  // إشعار فتح صفحة ثانية أثناء التحميل: نشيل التحميل فقط ولا نفتح المحرر فوقها
  final top = wait.isCurrent;
  if (wait.isActive) nav.removeRoute(wait);
  if (r?['product'] is! Map || !top || !context.mounted) return null;
  return push<Map<String, dynamic>>(context, ProductEditScreen(product: Map<String, dynamic>.from(r!['product'] as Map)));
}

/// إضافة وتعديل المنتج: يرسل كل بيانات المنتج كما يطلبها الخادم (الحقول غير المعروضة تبقى كما هي)
class ProductEditScreen extends StatefulWidget {
  const ProductEditScreen({super.key, this.product});

  final Map<String, dynamic>? product;

  @override
  State<ProductEditScreen> createState() => _ProductEditScreenState();
}

class _ProductEditScreenState extends State<ProductEditScreen> {
  final _form = GlobalKey<FormState>();
  late final Map<String, dynamic> p = Map<String, dynamic>.from(widget.product ?? {'is_visible': true, 'is_featured': false, 'stock_qty': 0, 'low_stock_threshold': 5});
  final f = <String, TextEditingController>{};
  List<Map<String, dynamic>> categories = [];
  List<Map<String, dynamic>> brands = [];

  /// «يناسب أي جهاز؟»: تبقى فارغة (والحقل مخفي) إذا لم تُحمّل أو الخادم لا يدعمها
  List<Map<String, dynamic>> devices = [];
  late final Set<int> savedDevices = _ids(p['device_ids']);
  late final Set<int> pickedDevices = {...savedDevices};

  static Set<int> _ids(dynamic v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toSet() : {};

  /// منتج محفوظ بدون device_ids = خادم أقدم: لا نعرف أجهزته فلا نعرض الحقل ولا نرسله
  bool get showDevices => devices.isNotEmpty && (widget.product == null || p['device_ids'] is List);

  String? error;
  bool seesCost = false;

  /// الكمية اللي ظهرت عند فتح المنتج (stock_seen): تحمي المخزون من الرجوع لرقم قديم لو انباع شي وقت التعديل
  int? stockSeen;

  /// منتج خارجي: «متوفر للبيع» بدل الكمية والتكلفة
  bool extOn = true;

  /// حالة المنتج المحفوظة: is_external يُرسل فقط إذا غيّرها المستخدم
  bool wasExt = false;

  /// حقول نقطة البيع (الباركود، IMEI، خدمة) متاحة في الخادم
  bool posReady = false;

  /// هل يدعم الخادم «منتج خارجي»؟ (منتج محفوظ: الحقل موجود، منتج جديد: external من قائمة المنتجات)
  bool extReady = false;

  /// «خيارات المنتج» (اللون، الرام…): لكل خيار سعره وكميته
  final options = ProductOptions();

  TextEditingController c(String k) => f.putIfAbsent(k, () => TextEditingController(text: p[k] == null ? '' : '${p[k]}'));

  @override
  void initState() {
    super.initState();
    if (widget.product != null) stockSeen = (p['stock_qty'] as num?)?.toInt();
    // تُقرأ هنا قبل أي تغيير على p
    wasExt = isExternal(p);
    extReady = p.containsKey('is_external');
    extOn = !wasExt || (stockSeen ?? 0) > 0;
    for (final k in [
      'name_ar',
      'name_en',
      'price',
      'sale_price',
      'sku',
      'stock_qty',
      'low_stock_threshold',
      'weight_kg',
      'short_description',
      'meta_title',
      'meta_description',
      'warranty_months',
      'preorder_note',
    ]) {
      c(k);
    }
    posReady = p.containsKey('barcode');
    if (posReady) c('barcode');
    // تكلفة الشراء: للمالك والمدير فقط (الخادم يخفيها عن الموظف)
    final role = context.read<Session>().role;
    seesCost = p['sees_cost'] == true || role == 'owner' || role == 'manager';
    options
      ..load(widget.product, external: wasExt, cost: seesCost)
      ..onAvailable = (() => extOn = true)
      ..addListener(_optionsChanged);
    if (seesCost) c('cost').addListener(() => setState(() {}));
    c('price').addListener(() => setState(() {}));
    c('sale_price').addListener(() => setState(() {}));
    _loadLists();
    _loadDevices();
    if (widget.product == null) _checkServer();
  }

  void _optionsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    options.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _images => ((p['images'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _loadLists() async {
    try {
      final api = apiOf(context);
      final r = await Future.wait([api.get('admin/categories'), api.get('admin/brands')]);
      if (!mounted) return;
      setState(() {
        categories = ((r[0]['categories'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        brands = ((r[1]['brands'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      });
    } on ApiException {
      //
    }
  }

  /// طلب مستقل: خادم أقدم (404) أو أي خطأ هنا لا يؤثر على الأقسام والعلامات
  Future<void> _loadDevices() async {
    try {
      final r = await apiOf(context).get('admin/fit-devices');
      final list = ((r['devices'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).where((d) => d['id'] is int).toList();
      if (mounted) setState(() => devices = list);
    } catch (_) {
      // بدون الحقل
    }
  }

  /// منتج جديد: ما الذي يدعمه الخادم (منتج خارجي، نقطة البيع)
  Future<void> _checkServer() async {
    try {
      final r = await apiOf(context).get('admin/products', {'per': 1});
      if (!mounted) return;
      setState(() {
        extReady = r['external'] == true;
        posReady = r['pos'] == true;
        options.ready = r['option_sets'] == true;
        if (posReady) c('barcode');
      });
    } on ApiException {
      // بدون الخيار
    }
  }

  Future<void> _newBarcode() async {
    if (f['barcode']!.text.trim().isNotEmpty && !await confirm(context, 'المنتج عنده باركود. تستبدله برقم جديد؟ الملصقات القديمة ما راح تشتغل.', ok: 'رقم جديد')) return;
    if (!mounted) return;
    final r = await Pos.run(context, Pos.get(context, 'barcode/new'));
    if (r?['barcode'] != null && mounted) setState(() => f['barcode']!.text = r!['barcode'].toString());
  }

  /// خدمة بدون مخزون: البيع لا ينقص الكمية ← تنبيه إذا كان للمنتج كمية
  Future<void> _setService(bool on) async {
    final q = int.tryParse(f['stock_qty']!.text.trim()) ?? 0;
    if (on && q > 0) {
      final ok = await confirm(context, 'تحويله إلى خدمة؟\n\n• كميته ($q) ما تنقص لما ينباع.\n• ما يطلع في ورقة جرد المخزون.\n\nاستخدمها للتركيب والصيانة فقط، مو للبضاعة.', ok: 'خدمة');
      if (!ok || !mounted) return;
    }
    setState(() => p['is_service'] = on);
  }

  Widget _salesSection() {
    final ext = isExternal(p);
    return SectionCard(
      title: 'البيع في المحل والحجز',
      icon: Icons.point_of_sale_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (posReady)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextFormField(
                key: const Key('pe_barcode'),
                controller: f['barcode'],
                textDirection: TextDirection.ltr,
                maxLength: 64,
                decoration: InputDecoration(
                  labelText: 'الباركود',
                  counterText: '',
                  prefixIcon: IconButton(key: const Key('pe_barcode_new'), tooltip: 'رقم جديد', icon: const Icon(Icons.auto_awesome_rounded), onPressed: _newBarcode),
                  suffixIcon: IconButton(
                    key: const Key('pe_barcode_scan'),
                    tooltip: 'مسح بالكاميرا',
                    icon: const Icon(Icons.qr_code_scanner_rounded, color: Brand.teal),
                    onPressed: () async {
                      final v = await (productSkuScanner ?? (ctx) => scanCode(ctx, title: 'امسح باركود المنتج'))(context);
                      if (v != null && v.isNotEmpty && mounted) setState(() => f['barcode']!.text = v);
                    },
                  ),
                ),
                validator: (v) => (v ?? '').trim().isEmpty || RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(v!.trim()) ? null : 'أحرف إنجليزية وأرقام فقط',
              ),
            ),
          if (posReady)
            SwitchListTile.adaptive(
              key: const Key('pe_serial'),
              contentPadding: EdgeInsets.zero,
              title: const Text('يتطلب رقم تسلسلي (IMEI)'),
              subtitle: const Text('للجوالات والأجهزة: يطلب رقم كل قطعة عند البيع في المحل'),
              value: p['track_serial'] == true,
              onChanged: (v) => setState(() => p['track_serial'] = v),
            ),
          if (posReady && !ext)
            SwitchListTile.adaptive(
              key: const Key('pe_service'),
              contentPadding: EdgeInsets.zero,
              title: const Text('خدمة بدون مخزون'),
              subtitle: const Text('مثل التركيب: تنباع بدون كمية'),
              value: p['is_service'] == true,
              onChanged: _setService,
            ),
          if (!ext)
            SwitchListTile.adaptive(
              key: const Key('pe_preorder'),
              contentPadding: EdgeInsets.zero,
              title: const Text('حجز مسبق'),
              subtitle: const Text('إذا نفد، العميل يقدر يطلبه وتشحنه لما يوصل'),
              value: p['preorder'] == true,
              onChanged: (v) => setState(() => p['preorder'] = v),
            ),
          if (!ext && p['preorder'] == true)
            TextFormField(
              key: const Key('pe_preorder_note'),
              controller: f['preorder_note'],
              maxLength: 150,
              decoration: const InputDecoration(labelText: 'ملاحظة الحجز (تظهر للعميل)', hintText: 'مثال: يوصل خلال أسبوعين'),
            ),
          if (widget.product == null && !options.ready) const Text('المقاسات والألوان: احفظ المنتج أول، وبعدها تلقاها في صفحته.', style: TextStyle(fontSize: 12.5)),
        ],
      ),
    );
  }

  void _setExternal(bool on) => setState(() {
    p['is_external'] = on;
    // رجع عادياً: 9999 ليست كمية حقيقية ← الخانة فارغة حتى يكتب الكمية
    f['stock_qty']!.text = on || wasExt ? '' : '${p['stock_qty'] ?? 0}';
    options.setExternal(on);
  });

  /// تحويل منتج محفوظ بين عادي وخارجي يغيّر رأس المال والمخزون والأرباح ← تأكيد قبل الحفظ
  Future<bool> _confirmExternal(ApiClient api) async {
    final ext = isExternal(p);
    if (widget.product == null || ext == wasExt) return true;
    final opt = options.active;
    final many = !opt && ((p['options'] as num?) ?? 0) > 0;
    if (!ext) {
      return confirm(
        context,
        'تحويل «${p['name_ar']}» إلى منتج عادي؟\n\n'
        '• كميته تصير ${opt ? options.total : f['stock_qty']!.text.trim()} وتدخل المخزون ورأس المال.\n'
        '${many ? '• باقي خياراته (المقاسات/الألوان) تبدأ من صفر.\n' : ''}'
        '• مبيعاته الجديدة تنحسب في المبيعات والأرباح، والقديمة ما تتغير.',
        ok: 'تحويل وحفظ',
      );
    }
    final now = await currentStock(api, p['id']) ?? stockSeen ?? 0;
    if (!mounted) return false;
    return confirm(
      context,
      'تحويل «${p['name_ar']}» إلى منتج خارجي؟\n\n'
      '• كميته الحالية ($now)${many || opt ? ' وكميات كل خياراته' : ''} تطلع من المخزون ورأس المال.\n'
      '• مبيعاته الجديدة ما تنحسب في المبيعات والأرباح، والقديمة ما تتغير.\n'
      '• لو رجّعته عادي بعدين، لازم تكتب كميته من جديد.',
      ok: 'تحويل وحفظ',
      danger: true,
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final bad = options.check();
    if (bad != null) {
      options.fail(bad);
      return toast(bad, error: true);
    }
    final api = apiOf(context);
    if (!await _confirmExternal(api) || !mounted) return;
    final body = Map<String, dynamic>.from(p)
      ..remove('updated_at')
      ..remove('option_set')
      ..remove('option_grid')
      ..remove('option_left');
    for (final e in f.entries) {
      body[e.key] = e.value.text.trim();
    }
    if (!seesCost) body.remove('cost');
    // الخادم يُبقي المنتج على حالته (عادي/خارجي) إذا لم يصله is_external: لا نرجّع حالة قديمة لو تغيّرت من اللوحة
    if (isExternal(p) == wasExt) body.remove('is_external');
    if (isExternal(p)) {
      body.remove('cost');
      body['stock_qty'] = externalQty(extOn, stockSeen);
    } else if (options.active) {
      body['stock_qty'] = options.total;
    }
    // منتج عادي بقي عادياً (أو خادم بدون الخيارات): لا يُرسل option_set ← الخادم يُبقي ما عنده
    final sendOpts = options.active || (options.ready && options.wasOn);
    if (sendOpts) body['option_set'] = options.body();
    body['images'] = [
      for (final i in _images) {'url': i['url'], 'media_id': i['media_id'], 'alt': i['alt'], if (sendOpts) 'v': options.active ? i['v'] : null},
    ];
    if (stockSeen != null) body['stock_seen'] = stockSeen;
    // الأجهزة: تُرسل فقط إذا الحقل ظاهر وغيّرها المستخدم (بدونها الخادم يُبقي المحفوظ، و[] تمسحها). جهاز انحذف من المتجر لا يُرسل
    body.remove('device_ids');
    if (showDevices && !setEquals(pickedDevices, savedDevices)) {
      body['device_ids'] = [
        for (final d in devices)
          if (pickedDevices.contains(d['id'])) d['id'],
      ];
    }
    try {
      final r = widget.product == null ? await api.post('admin/products', body) : await api.post('admin/products/${p['id']}', body);
      toast(r['message']?.toString() ?? '');
      if (mounted) Navigator.pop(context, Map<String, dynamic>.from(r['product'] as Map));
    } on ApiException catch (e) {
      // كمية خيار تغيّرت بعد فتح المنتج: الرقم الحالي في خانته
      if (e.code == 'option_stock_changed') {
        options.stockChanged('${e.data['key']}', (e.data['stock'] as num?)?.toInt() ?? 0);
        options.fail(e.message);
      }
      // المخزون تغيّر (بيع/طلب) بعد فتح المنتج: نحدّث خانة الكمية بالرقم الحالي، ويراجعها ثم يحفظ
      if (e.code == 'stock_changed') {
        final now = await currentStock(api, p['id']) ?? stockFromMessage(e.message);
        if (now != null) {
          stockSeen = now;
          p['is_external'] = wasExt = false; // هذا الرد للمنتج العادي فقط
          p['stock_qty'] = now;
          f['stock_qty']?.text = '$now';
        }
      }
      if (mounted) setState(() => error = e.message);
    }
  }

  Widget _deviceChip(Map<String, dynamic> d, bool ar) {
    final id = d['id'] as int;
    final image = (d['image_thumb'] ?? d['image'] ?? '').toString();
    final en = (d['name_en'] ?? '').toString();
    return FilterChip(
      key: Key('pe_device_$id'),
      avatar: image.isEmpty ? const Icon(Icons.phone_iphone_rounded, size: 18) : NetImage(image, size: 24, radius: 6),
      label: Text('${!ar && en.isNotEmpty ? en : d['name']}${d['is_active'] == false ? (ar ? ' · مخفي' : ' · hidden') : ''}'),
      selected: pickedDevices.contains(id),
      onSelected: (v) => setState(() => v ? pickedDevices.add(id) : pickedDevices.remove(id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    Widget field(String k, String label, {bool req = false, TextInputType? kb, int lines = 1, TextDirection? dir, Widget? suffix}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: f[k],
        keyboardType: kb,
        inputFormatters: numFmt(kb),
        maxLines: lines,
        textDirection: dir,
        decoration: InputDecoration(labelText: label + (req ? ' *' : ''), suffixIcon: suffix),
        validator: req
            ? (v) => (v ?? '').trim().isEmpty ? label : null
            // الخادم لا يمسح SKU المحفوظ إذا أُرسل فارغاً
            : k == 'sku' && (p['sku'] ?? '').toString().isNotEmpty
            ? (v) => (v ?? '').trim().isEmpty ? (ar ? 'لا يمكن مسح SKU — اكتب رمزاً جديداً' : 'SKU can\'t be cleared') : null
            : null,
      ),
    );
    final selectedCats = ((p['category_ids'] ?? []) as List).map((e) => (e as num).toInt()).toSet();
    return Scaffold(
      appBar: AppBar(title: Text(widget.product == null ? (ar ? 'منتج جديد' : 'New product') : context.tr('edit'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: _save),
        ),
      ),
      body: Form(
        key: _form,
        // ليست ListView: الخانات تبقى حيّة عند التمرير (المميزات والمواصفات لا تضيع كتابتها) والتحقق يشمل كل الخانات
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
                  ),
                ),
              ProductImagesEditor(
                images: _images,
                max: productImagesMax(options: options.ready),
                tagOf: options.labelOf,
                altOf: () => c('name_ar').text.trim(),
                onChanged: (l) => setState(() => p['images'] = l),
              ),
              SectionCard(
                title: context.tr('product_details'),
                child: Column(
                  children: [
                    field('name_ar', context.tr('name_ar'), req: true),
                    field('name_en', context.tr('name_en'), dir: TextDirection.ltr),
                    field('short_description', context.tr('short_desc'), lines: 3),
                    ListTile(
                      key: const Key('pe_description'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.article_outlined, color: Brand.teal),
                      title: Text(ar ? 'وصف المنتج الكامل' : 'Full description'),
                      subtitle: Text(
                        plainDescription(p['description']?.toString()).isEmpty ? (ar ? 'اضغط لكتابة الوصف' : 'Tap to write') : plainDescription(p['description']?.toString()).replaceAll('\n', ' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        final h = await push<String>(context, DescriptionScreen(html: p['description']?.toString()));
                        if (h != null && mounted) setState(() => p['description'] = h);
                      },
                    ),
                  ],
                ),
              ),
              HighlightsEditor(initial: (p['highlights'] ?? []) as List, onChanged: (l) => p['highlights'] = l),
              SpecsEditor(initial: (p['specs'] ?? []) as List, onChanged: (l) => p['specs'] = l),
              SectionCard(
                title: context.tr('price'),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: field('price', context.tr('price'), req: true, kb: const TextInputType.numberWithOptions(decimal: true))),
                        const SizedBox(width: 10),
                        Expanded(child: field('sale_price', context.tr('sale_price'), kb: const TextInputType.numberWithOptions(decimal: true))),
                      ],
                    ),
                    if (seesCost && !isExternal(p)) ...[
                      TextFormField(
                        key: const Key('edit_cost'),
                        controller: f['cost'],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: numInput,
                        decoration: InputDecoration(
                          labelText: ar ? 'تكلفة الشراء (سعر الشراء من المورد)' : 'Purchase cost',
                          prefixIcon: const Icon(Icons.shopping_cart_checkout_rounded),
                          helperText: ar ? 'لا تظهر للعملاء — لحساب الأرباح فقط' : 'Hidden from customers — used for profit',
                        ),
                        validator: (v) => (v ?? '').trim().isNotEmpty && double.tryParse(v!.trim().replaceAll(',', '.')) == null ? (ar ? 'اكتب رقماً' : 'Number') : null,
                      ),
                      _ProfitHint(price: f['sale_price']!.text.trim().isNotEmpty ? f['sale_price']!.text : f['price']!.text, cost: f['cost']!.text),
                      const SizedBox(height: 12),
                    ],
                    // مدة الضمان: تظهر للعميل في صفحة المنتج، والطلب الجديد يأخذها (فارغ = بدون ضمان)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        key: const Key('pe_warranty'),
                        controller: f['warranty_months'],
                        keyboardType: TextInputType.number,
                        inputFormatters: numFmt(TextInputType.number),
                        decoration: InputDecoration(
                          labelText: ar ? 'مدة الضمان بالأشهر' : 'Warranty (months)',
                          prefixIcon: const Icon(Icons.verified_user_rounded),
                          suffixText: ar ? 'شهر' : 'mo',
                          helperText: ar ? 'فارغ = بدون ضمان. يظهر للعميل في صفحة المنتج والفاتورة' : 'Empty = no warranty',
                        ),
                        validator: (v) {
                          final t = NumInput.norm((v ?? '').trim());
                          if (t.isEmpty) return null;
                          final m = int.tryParse(t);
                          return m == null || m < 0 || m > 240 ? (ar ? 'من 0 إلى 240 شهر' : '0–240') : null;
                        },
                      ),
                    ),
                    if (extReady)
                      SwitchListTile.adaptive(
                        key: const Key('pe_external'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(ar ? 'منتج خارجي' : 'External product', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(ar ? 'للبيع فقط: ما يدخل رأس المال ولا المبيعات ولا الأرباح ولا الجرد.' : 'Sell only: not counted in capital, sales, profit or stock.'),
                        value: isExternal(p),
                        onChanged: _setExternal,
                      ),
                    if (isExternal(p))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ExternalSwitch(
                          key: const Key('pe_ext_on'),
                          value: extOn,
                          onChanged: (v) => setState(() {
                            extOn = v;
                            if (v) options.allOn();
                          }),
                        ),
                      )
                    else
                      Row(
                        children: [
                          // له خيارات: الكمية لكل خيار من بطاقة «خيارات المنتج»
                          if (!options.active) ...[Expanded(child: field('stock_qty', context.tr('stock'), req: true, kb: TextInputType.number)), const SizedBox(width: 10)],
                          Expanded(child: field('low_stock_threshold', context.tr('low_threshold'), kb: TextInputType.number)),
                        ],
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: field(
                            'sku',
                            context.tr('sku'),
                            dir: TextDirection.ltr,
                            suffix: IconButton(
                              key: const Key('pe_sku_scan'),
                              tooltip: ar ? 'مسح بالكاميرا' : 'Scan',
                              icon: const Icon(Icons.qr_code_scanner_rounded, color: Brand.teal),
                              onPressed: () async {
                                final v = await (productSkuScanner ?? (ctx) => scanCode(ctx, title: 'امسح باركود المنتج'))(context);
                                if (v != null && v.isNotEmpty) setState(() => f['sku']!.text = v);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: field('weight_kg', context.tr('weight'), kb: const TextInputType.numberWithOptions(decimal: true))),
                      ],
                    ),
                  ],
                ),
              ),
              ProductOptionsEditor(
                options: options,
                images: () => _images,
                onImages: (l) {
                  if (mounted) setState(() => p['images'] = l);
                },
                basePrice: () => f['sale_price']!.text.trim().isNotEmpty ? f['sale_price']!.text.trim() : f['price']!.text.trim(),
                baseCost: () => f['cost']?.text.trim() ?? '',
                altOf: () => c('name_ar').text.trim(),
              ),
              _salesSection(),
              SectionCard(
                title: ar ? 'التصنيف' : 'Organization',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: brands.any((b) => b['id'] == p['brand_id']) ? p['brand_id'] as int? : null,
                      decoration: InputDecoration(labelText: ar ? 'العلامة التجارية' : 'Brand'),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('—')),
                        for (final b in brands) DropdownMenuItem<int?>(value: b['id'] as int, child: Text((ar ? b['name_ar'] ?? b['name'] : b['name']).toString())),
                      ],
                      onChanged: (v) => setState(() => p['brand_id'] = v),
                    ),
                    const SizedBox(height: 12),
                    Text(ar ? 'الأقسام' : 'Categories', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final cat in categories)
                          FilterChip(
                            label: Text((ar ? cat['name_ar'] : (cat['name_en'] ?? cat['name_ar'])).toString()),
                            selected: selectedCats.contains(cat['id']),
                            onSelected: (v) => setState(() {
                              final s = selectedCats.toSet();
                              v ? s.add(cat['id'] as int) : s.remove(cat['id']);
                              p['category_ids'] = s.toList();
                            }),
                          ),
                      ],
                    ),
                    if (showDevices) ...[
                      const SizedBox(height: 14),
                      Text(ar ? 'يناسب أي جهاز؟' : 'Fits which devices?', style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 6, children: [for (final d in devices) _deviceChip(d, ar)]),
                    ],
                  ],
                ),
              ),
              SectionCard(
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('show_in_store')),
                      value: p['is_visible'] != false,
                      onChanged: (v) => setState(() => p['is_visible'] = v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr('featured')),
                      value: p['is_featured'] == true,
                      onChanged: (v) => setState(() => p['is_featured'] = v),
                    ),
                  ],
                ),
              ),
              SectionCard(
                title: 'SEO',
                child: Column(children: [field('meta_title', ar ? 'عنوان SEO' : 'Meta title'), field('meta_description', ar ? 'وصف SEO' : 'Meta description', lines: 2)]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
