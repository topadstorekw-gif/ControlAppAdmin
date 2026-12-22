import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'pos/pos_core.dart';
import 'pos/scan_screen.dart';

/// المقاسات والألوان وكمية كل واحد (مثل لوحة الويب):
/// GET systempos/products/{id}/grid ← {grid: {product, sizes, colors, variants[{id, size, color, stock, price, barcode, is_active, is_main}], total}}
/// POST …/grid {sizes, colors} يضيف الخيارات الناقصة (كل مقاس × كل لون)، POST …/grid/cells {cells[{id, stock?, price?, barcode?, is_active?}]}
/// الخادم لا يحمي الكمية هنا (stock_seen) ← نقرأ الشبكة قبل الحفظ ونوقف إذا انباع شي بعد الفتح.
class ProductGridScreen extends StatefulWidget {
  const ProductGridScreen({super.key, required this.productId});

  final int productId;

  @override
  State<ProductGridScreen> createState() => _ProductGridScreenState();
}

class _Cell {
  _Cell(this.v)
    : stock = TextEditingController(text: '${v['stock'] ?? 0}'),
      price = TextEditingController(text: '${v['price'] ?? ''}'),
      barcode = TextEditingController(text: '${v['barcode'] ?? ''}'),
      active = v['is_active'] != false,
      seen = (v['stock'] as num?)?.toInt() ?? 0;

  final Map<String, dynamic> v;
  final TextEditingController stock, price, barcode;
  bool active;
  int seen;

  int get id => (v['id'] as num).toInt();
  bool get main => v['is_main'] == true;
  String get name => (v['name'] ?? '').toString().isEmpty ? 'المنتج الأساسي' : v['name'].toString();

  void dispose() {
    stock.dispose();
    price.dispose();
    barcode.dispose();
  }

  /// التغييرات فقط
  Map<String, dynamic> changes(bool ext) {
    final q = int.tryParse(stock.text.trim());
    final p = double.tryParse(price.text.trim());
    final b = barcode.text.trim();
    return {
      if (!ext && q != null && q != seen) 'stock': q,
      if (p != null && p != (v['price'] as num?)?.toDouble()) 'price': p,
      if (b != (v['barcode'] ?? '')) 'barcode': b.isEmpty ? null : b,
      if (!main && active != (v['is_active'] != false)) 'is_active': active,
    };
  }
}

class _ProductGridScreenState extends State<ProductGridScreen> with Loader {
  List<_Cell> cells = [];

  String get _path => 'products/${widget.productId}/grid';

  @override
  Future<Map<String, dynamic>> fetch() async {
    final g = Map<String, dynamic>.from((await Pos.get(context, _path))['grid'] as Map);
    _set(g);
    return g;
  }

  void _set(Map<String, dynamic> g) {
    for (final c in cells) {
      c.dispose();
    }
    cells = [for (final v in (g['variants'] as List)) _Cell(Map<String, dynamic>.from(v as Map))];
  }

  @override
  void dispose() {
    for (final c in cells) {
      c.dispose();
    }
    super.dispose();
  }

  bool get ext => (data?['product'] as Map?)?['is_external'] == true;
  List<Map<String, dynamic>> get changed => [
    for (final c in cells)
      if (c.changes(ext).isNotEmpty) {'id': c.id, ...c.changes(ext)},
  ];

  Future<void> _save() async {
    for (final c in cells) {
      final q = int.tryParse(c.stock.text.trim());
      if (!ext && (q == null || q < 0)) return toast('اكتب كمية «${c.name}» رقم صحيح.', error: true);
      final p = double.tryParse(c.price.text.trim());
      if (p == null || p < 0) return toast('اكتب سعر «${c.name}».', error: true);
    }
    final list = changed;
    if (list.isEmpty) return toast('ما فيه تغيير.');
    try {
      if (list.any((c) => c.containsKey('stock'))) {
        final now = {for (final v in ((await Pos.get(context, _path))['grid']['variants'] as List).cast<Map>()) (v['id'] as num).toInt(): (v['stock'] as num?)?.toInt() ?? 0};
        if (!mounted) return;
        final moved = [
          for (final c in cells)
            if (list.any((x) => x['id'] == c.id && x.containsKey('stock')) && now[c.id] != null && now[c.id] != c.seen) c,
        ];
        if (moved.isNotEmpty) {
          setState(() {
            for (final c in moved) {
              c.seen = now[c.id]!;
              c.stock.text = '${c.seen}';
            }
          });
          return toast('كمية ${moved.map((c) => '«${c.name}»').join(' و')} تغيّرت (بيع أو طلب) وأنت تعدّل. حطينا الرقم الحالي، راجعه واحفظ.', error: true);
        }
      }
      if (!mounted) return;
      final r = await Pos.post(context, '$_path/cells', {'cells': list});
      if (!mounted) return;
      final g = Map<String, dynamic>.from(r['grid'] as Map);
      // منتج عليه خصم: الخادم لا يغيّر سعره من هنا
      final price = {for (final v in (g['variants'] as List).cast<Map>()) (v['id'] as num).toInt(): (v['price'] as num?)?.toDouble()};
      final kept = list.any((c) => c['price'] != null && (price[c['id']] ?? 0) != (((c['price'] as double) * 1000).round() / 1000));
      setState(() {
        data = g;
        _set(g);
      });
      kept ? toast('انحفظ، لكن السعر ما تغيّر لأن المنتج عليه خصم. عدّل السعر من تحرير المنتج.', error: true) : toast(r['message']?.toString() ?? '');
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  Future<void> _add() async {
    if (changed.isNotEmpty) return toast('احفظ تعديلاتك أول، وبعدها أضف خيارات.', error: true);
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddSheet(grid: data!),
    );
    if (r == null || !mounted) return;
    final g = await Pos.run(context, Pos.post(context, _path, r));
    if (g == null || !mounted) return;
    setState(() {
      data = Map<String, dynamic>.from(g['grid'] as Map);
      _set(data!);
    });
  }

  Widget _card(_Cell c) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      key: Key('gr_${c.id}'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                if (c.main)
                  const StatusChip('active', label: 'الأساسي', color: Brand.teal, dense: true)
                else ...[
                  Text(c.active ? 'مفعّل' : 'موقّف', style: TextStyle(fontSize: 12, color: cs.outline)),
                  Switch.adaptive(key: Key('gr_on_${c.id}'), value: c.active, onChanged: (v) => setState(() => c.active = v)),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (!ext) ...[
                  Expanded(
                    child: TextField(
                      key: Key('gr_qty_${c.id}'),
                      controller: c.stock,
                      keyboardType: TextInputType.number,
                      inputFormatters: numInput,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'الكمية', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: TextField(
                    key: Key('gr_price_${c.id}'),
                    controller: c.price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numInput,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'السعر', isDense: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: Key('gr_bc_${c.id}'),
              controller: c.barcode,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'الباركود',
                isDense: true,
                suffixIcon: IconButton(
                  tooltip: 'مسح بالكاميرا',
                  icon: const Icon(Icons.qr_code_scanner_rounded, color: Brand.teal),
                  onPressed: () async {
                    final v = await scanCode(context, title: 'امسح باركود ${c.name}');
                    if (v != null && v.isNotEmpty && mounted) setState(() => c.barcode.text = v);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = data == null ? 0 : changed.length;
    return PopScope(
      canPop: n == 0,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        if (await confirm(context, 'تخرج بدون حفظ التعديلات؟', ok: 'خروج', danger: true) && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المقاسات والألوان'),
          actions: [if (data != null) TextButton.icon(key: const Key('gr_add'), onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('إضافة'))],
        ),
        bottomNavigationBar: data == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: BusyButton(key: const Key('gr_save'), label: n == 0 ? 'حفظ' : 'حفظ ($n)', icon: Icons.check_rounded, onPressed: n == 0 ? null : _save),
                ),
              ),
        body: body(
          (g) => ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text('${(g['product'] as Map)['name']}${ext ? '' : ' · المجموع ${g['total'] ?? 0} قطعة'}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
              ),
              for (final c in cells) _card(c),
            ],
          ),
        ),
      ),
    );
  }
}

/// الخيارات الجديدة اللي راح ينشئها الخادم: كل مقاس × كل لون غير موجود
List<String> newCombos(List<String> sizes, List<String> colors, List<dynamic> variants) => [
  for (final s in sizes.isEmpty ? <String?>[null] : sizes)
    for (final c in colors.isEmpty ? <String?>[null] : colors)
      if ((s != null || c != null) && !variants.any((v) => v['size'] == s && v['color'] == c)) [?s, ?c].join(' / '),
];

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.grid});

  final Map<String, dynamic> grid;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  List<String> _have(String k) => ((widget.grid[k] ?? []) as List).map((e) => '$e').toList();
  late final sizes = TextEditingController(text: _have('sizes').join('، '));
  late final colors = TextEditingController(text: _have('colors').join('، '));

  static List<String> _split(String s) => s.split(RegExp(r'[،,\n]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();

  @override
  void dispose() {
    sizes.dispose();
    colors.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vs = widget.grid['variants'] as List;
    final s = _split(sizes.text), c = _split(colors.text);
    final fresh = newCombos(s, c, vs);
    final plain = vs.length == 1 && vs.first['size'] == null && vs.first['color'] == null;
    final stock = plain ? (vs.first['stock'] as num?)?.toInt() ?? 0 : 0;
    final ext = (widget.grid['product'] as Map)['is_external'] == true;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('المقاسات والألوان', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          const Text('افصل بينها بفاصلة. اترك الخانة فاضية إذا ما تحتاجها.', style: TextStyle(fontSize: 12.5)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('gr_sizes'),
            controller: sizes,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'المقاسات', hintText: 'S، M، L أو 128GB، 256GB'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('gr_colors'),
            controller: colors,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'الألوان', hintText: 'أسود، أبيض'),
          ),
          const SizedBox(height: 12),
          if (fresh.isNotEmpty)
            Container(
              key: const Key('gr_new'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
              child: Text(
                'بينضاف ${fresh.length}: ${fresh.take(8).join('، ')}${fresh.length > 8 ? '…' : ''}\n'
                '${plain && !ext ? '• «${fresh.first}» ياخذ الكمية الحالية ($stock)، والباقي يبدأ من صفر.\n' : (ext ? '' : '• تبدأ كميتها من صفر.\n')}'
                '• بنفس سعر المنتج، وتقدر تغيّره.\n'
                '⚠️ الخيار بعد ما ينضاف ما ينحذف، بس تقدر توقفه.',
                style: const TextStyle(height: 1.5, fontSize: 13),
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('gr_create'),
            onPressed: fresh.isEmpty || s.length > 20 || c.length > 20 ? null : () => Navigator.pop(context, {'sizes': s, 'colors': c}),
            child: Text(fresh.isEmpty ? 'اكتب مقاس أو لون جديد' : 'إضافة ${fresh.length}'),
          ),
        ],
      ),
    );
  }
}

/// بطاقة في صفحة المنتج
class ProductOptionsCard extends StatelessWidget {
  const ProductOptionsCard({super.key, required this.product, required this.onReturn});

  final Map<String, dynamic> product;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final n = (product['options'] as num?)?.toInt() ?? 0;
    return SectionCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        key: const Key('pd_grid'),
        leading: const Icon(Icons.style_rounded, color: Brand.purple),
        title: const Text('المقاسات والألوان'),
        subtitle: Text(n > 0 ? '${n + 1} خيارات — الكمية فوق للخيار الأساسي فقط (${Fmt.compact(product['stock_qty'] as num?)})' : 'أضف مقاسات أو ألوان، وكمية لكل واحد'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          await push(context, ProductGridScreen(productId: (product['id'] as num).toInt()));
          onReturn();
        },
      ),
    );
  }
}
