import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'option_picker.dart';
import 'pos_core.dart';
import 'pos_customers_screen.dart';
import 'scan_screen.dart';
import 'sales_screen.dart';

/// سطر في فاتورة البيع
class CartLine {
  CartLine(this.product, {this.qty = 1, this.price, this.discount = 0, this.note = '', List<String>? serials}) : serials = serials ?? [];

  final Map<String, dynamic> product;
  int qty;
  double? price; // سعر مخصص (null = سعر المنتج)
  double discount; // خصم على السطر كاملاً
  String note;
  List<String> serials;

  int get variantId => n(product['variant_id']).toInt();
  String get name => [product['name'], product['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — ');
  double get listPrice => n(product['price']).toDouble();
  double get unit => price ?? listPrice;
  double get total => max(0, unit * qty - discount);
  bool get tracks => product['track_serial'] == true;
  bool get discounted => unit < listPrice - .0005 || discount > 0;

  /// أقصى كمية مسموحة (المخزون) — null للخدمات والمنتج الخارجي المتوفر
  int? get maxQty => product['is_service'] == true || (isExternal(product) && n(product['stock']) > 0) ? null : n(product['stock']).toInt();

  CartLine copy() => CartLine(product, qty: qty, price: price, discount: discount, note: note, serials: [...serials]);

  Map<String, dynamic> toJson() => {'variant_id': variantId, 'qty': qty, 'price': ?price, 'discount': discount, if (note.isNotEmpty) 'note': note, if (serials.isNotEmpty) 'serials': serials};
}

/// الفاتورة الحالية (مشتركة بين شاشة المنتجات والسلة)
/// تقريب المبلغ: step = none | 0.005 | 0.01 | 0.05 | 0.1 | 0.25 | 0.5 | 1، mode = nearest | down
double posRound(double amount, Map<String, dynamic> r) {
  final step = r['step'] == null || r['step'] == 'none' ? 0.0 : (double.tryParse('${r['step']}') ?? 0.0);
  if (step <= 0) return (amount * 1000).round() / 1000;
  final x = amount / step;
  final k = r['mode'] == 'down' ? (x + 1e-9).floorToDouble() : x.roundToDouble();
  return ((k * step) * 1000).round() / 1000;
}

class Cart extends ChangeNotifier {
  List<CartLine> lines = [];
  Map<String, dynamic>? customer; // {phone, name, address}
  double discount = 0;
  String reason = '';
  String note = '';
  int? heldId;
  String ref = _newRef();
  final List<(List<CartLine>, double)> _history = [];

  static String _newRef() {
    final r = Random.secure();
    return 'app-${DateTime.now().millisecondsSinceEpoch}-${List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join()}';
  }

  /// تقريب الإجمالي من إعدادات نقطة البيع (sell/boot settings.rounding {step, mode}) — نفس PosConfig::round في الخادم
  Map<String, dynamic> rounding = const {};

  int get count => lines.fold(0, (a, l) => a + l.qty);
  double get subtotal => lines.fold(0.0, (a, l) => a + l.total);
  double get preRound => max(0, subtotal - discount);
  double get total => posRound(preRound, rounding);
  double get roundingDiff => total - preRound;
  double get listTotal => lines.fold(0.0, (a, l) => a + l.listPrice * l.qty);
  bool get needsReason => discount > 0 || lines.any((l) => l.discounted);
  bool get canUndo => _history.isNotEmpty;

  void snapshot() {
    _history.add((lines.map((l) => l.copy()).toList(), discount));
    if (_history.length > 40) _history.removeAt(0);
  }

  void undo() {
    if (_history.isEmpty) return;
    final h = _history.removeLast();
    lines = h.$1;
    discount = h.$2;
    notifyListeners();
  }

  void add(Map<String, dynamic> p, {String? serial}) {
    snapshot();
    final ex = lines.where((l) => l.variantId == n(p['variant_id']).toInt() && l.price == null && l.note.isEmpty).firstOrNull;
    final stock = n(p['stock']).toInt();
    final have = (ex?.qty ?? 0) + 1;
    // لا بيع أكثر من المخزون (المنتج النافد لا يُضاف)
    if (p['is_service'] != true && (isExternal(p) ? stock <= 0 : stock < have)) {
      toast(
        isExternal(p)
            ? 'غير متوفر للبيع: ${p['name']}'
            : stock <= 0
            ? 'نفدت الكمية: ${p['name']}'
            : 'الكمية في المخزون $stock فقط: ${p['name']}',
        error: true,
      );
      HapticFeedback.heavyImpact();
      return;
    }
    if (ex != null) {
      if (serial != null && ex.serials.contains(serial)) {
        toast('هذا الرقم التسلسلي في الفاتورة: $serial', error: true);
        return;
      }
      ex.qty++;
      if (serial != null) ex.serials.add(serial);
      lines
        ..remove(ex)
        ..insert(0, ex);
    } else {
      lines.insert(0, CartLine(p, serials: serial == null ? null : [serial]));
    }
    HapticFeedback.selectionClick();
    notifyListeners();
  }

  void setQty(CartLine l, int q) {
    final max = l.maxQty;
    if (max != null && q > l.qty && q > max) {
      toast(max <= 0 ? 'نفدت الكمية: ${l.product['name']}' : 'الكمية في المخزون $max فقط: ${l.product['name']}', error: true);
      return;
    }
    snapshot();
    if (q <= 0) {
      lines.remove(l);
    } else {
      l.qty = q;
      if (l.serials.length > q) l.serials = l.serials.sublist(0, q);
    }
    notifyListeners();
  }

  void changed() => notifyListeners();

  void clear() {
    if (lines.isNotEmpty) snapshot();
    lines = [];
    customer = null;
    discount = 0;
    reason = '';
    note = '';
    heldId = null;
    ref = _newRef();
    notifyListeners();
  }

  void reset() {
    clear();
    _history.clear();
  }

  Map<String, dynamic> payload() => {
    'items': lines.map((l) => l.toJson()).toList(),
    'discount': discount,
    if (reason.isNotEmpty) 'discount_reason': reason,
    if (note.isNotEmpty) 'note': note,
    if (customer != null) 'customer': {'phone': customer!['phone'], 'name': ?customer!['name'], if ((customer!['address'] ?? '').toString().isNotEmpty) 'address': customer!['address']},
    'held_id': ?heldId,
  };
}

class SellScreen extends StatefulWidget {
  const SellScreen({super.key});

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final cart = Cart();
  Map<String, dynamic>? boot;
  String? bootError;
  final products = <Map<String, dynamic>>[];
  int page = 0, pages = 1;
  bool loading = false;
  String q = '';
  int? category, brand;
  Timer? _debounce;
  final search = TextEditingController();
  final searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    search.dispose();
    searchFocus.dispose();
    cart.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    setState(() => bootError = null);
    try {
      final b = await Pos.get(context, 'sell/boot');
      if (!mounted) return;
      setState(() => boot = b);
      cart.rounding = mapOf(mapOf(b['settings'])['rounding']);
      _load(reset: true);
    } on ApiException catch (e) {
      if (mounted) setState(() => bootError = e.message);
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (loading || (!reset && page >= pages)) return;
    setState(() => loading = true);
    try {
      final r = await Pos.get(context, 'sell/products', {'q': q, 'category': category, 'brand': brand, 'page': reset ? 1 : page + 1, 'per': 40, 'group': 1});
      if (!mounted) return;
      setState(() {
        if (reset) products.clear();
        products.addAll(listOf(r['products']));
        page = n(r['page']).toInt();
        pages = n(r['pages']).toInt();
      });
    } on ApiException catch (e) {
      toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      q = v.trim();
      _load(reset: true);
    });
  }

  /// قارئ الباركود (لوحة مفاتيح بلوتوث) أو كتابة الكود ثم «إدخال»
  Future<void> _scan(String code) async {
    code = code.trim();
    if (code.isEmpty) return;
    try {
      final r = await Pos.get(context, 'sell/lookup', {'code': code});
      final p = r['product'];
      if (p is Map) {
        // الخادم يرجع IMEI الممسوح ككائن {id, serial, status}
        final sn = p['serial'] is Map ? (p['serial'] as Map)['serial'] : p['serial'];
        cart.add(Map<String, dynamic>.from(p)..remove('serial'), serial: sn?.toString());
        search.clear();
        if (q.isNotEmpty) {
          q = '';
          _load(reset: true);
        }
      } else {
        toast('لا يوجد منتج بهذا الكود: $code', error: true);
      }
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  bool get showImages => mapOf(boot?['settings'])['show_images'] != false;

  @override
  Widget build(BuildContext context) {
    if (boot == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('بيع')),
        body: bootError != null ? ErrorView(message: bootError!, onRetry: _boot) : const Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    final cats = listOf(boot!['categories']);
    final brands = listOf(boot!['brands']);
    final topCats = cats.where((c) => c['parent_id'] == null).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(Pos.cashier == null ? 'بيع' : 'بيع · ${Pos.cashier}'),
        actions: [
          IconButton(
            key: const Key('held_btn'),
            tooltip: 'المعلّقة',
            onPressed: () => openHeld(context, cart),
            icon: Badge(isLabelVisible: n(boot!['held']) > 0, label: Text('${boot!['held']}'), child: const Icon(Icons.pause_circle_outline_rounded)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'pin') {
                await Pos.askPin(context);
                setState(() {});
              } else if (v == 'out') {
                await Pos.logout(context);
                setState(() {});
              } else if (v == 'sales') {
                push(context, const SalesScreen());
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'sales', child: Text('فواتير المحل')),
              const PopupMenuItem(value: 'pin', child: Text('دخول كاشير (PIN)')),
              if (Pos.cashier != null) const PopupMenuItem(value: 'out', child: Text('خروج الكاشير')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              key: const Key('sell_search'),
              controller: search,
              focusNode: searchFocus,
              onChanged: _search,
              onSubmitted: _scan,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'ابحث بالاسم أو اكتب الباركود ثم إدخال',
                suffixIcon: IconButton(
                  key: const Key('sell_scan'),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  tooltip: 'مسح الباركود بالكاميرا',
                  onPressed: () async {
                    final code = await (sellScanner ?? (c) => scanCode(c))(context);
                    if (code != null && mounted) await _scan(code);
                  },
                ),
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              children: [
                _chip('الكل', category == null, () => setState(() => category = null)),
                for (final c in topCats) _chip(c['name'].toString(), category == c['id'], () => setState(() => category = n(c['id']).toInt())),
                if (brands.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ActionChip(
                      key: const Key('brand_filter'),
                      avatar: const Icon(Icons.sell_outlined, size: 18),
                      label: Text(brand == null ? 'العلامة التجارية' : (brands.firstWhere((b) => b['id'] == brand, orElse: () => {'name': ''})['name'].toString())),
                      onPressed: () async {
                        final v = await showModalBottomSheet<int>(
                          context: context,
                          showDragHandle: true,
                          builder: (c) => ListView(
                            children: [
                              ListTile(title: const Text('كل العلامات'), onTap: () => Navigator.pop(c, -1)),
                              for (final b in brands) ListTile(title: Text(b['name'].toString()), selected: b['id'] == brand, onTap: () => Navigator.pop(c, n(b['id']).toInt())),
                            ],
                          ),
                        );
                        if (v == null) return;
                        setState(() => brand = v == -1 ? null : v);
                        _load(reset: true);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _grid()),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(listenable: cart, builder: (context, _) => _bar()),
    );
  }

  Widget _chip(String label, bool on, VoidCallback tap) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: ChoiceChip(
      label: Text(label),
      selected: on,
      showCheckmark: false,
      onSelected: (_) {
        tap();
        _load(reset: true);
      },
    ),
  );

  Widget _grid() {
    if (products.isEmpty && loading) return const Center(child: CircularProgressIndicator.adaptive());
    if (products.isEmpty) return const EmptyView(icon: Icons.search_off_rounded, text: 'لا توجد منتجات');
    return NotificationListener<ScrollNotification>(
      onNotification: (s) {
        if (s.metrics.pixels > s.metrics.maxScrollExtent - 500) _load();
        return false;
      },
      child: RefreshIndicator.adaptive(
        onRefresh: () => _load(reset: true),
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 20),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: showImages ? .72 : 1.5),
          itemCount: products.length,
          itemBuilder: (context, i) => _ProductCard(products[i], showImage: showImages, onTap: () => _tapProduct(products[i])),
        ),
      ),
    );
  }

  /// منتج بخيارات ← يختار الخيار أولاً، والعادي يدخل الفاتورة بضغطة
  Future<void> _tapProduct(Map<String, dynamic> p) async {
    if (sellOptions(p) == null) return cart.add(p);
    // قارئ البلوتوث يكتب في خانة البحث: ترجع له بعد الاختيار (إذا لوحة المفاتيح ما كانت ظاهرة)
    final back = searchFocus.hasFocus && MediaQuery.viewInsetsOf(context).bottom == 0;
    searchFocus.unfocus();
    final v = await pickSellOption(context, p);
    if (!mounted) return;
    if (v != null) cart.add(v);
    if (back) searchFocus.requestFocus();
  }

  Widget _bar() {
    final empty = cart.lines.isEmpty;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 12, offset: const Offset(0, -2))],
        ),
        child: Row(
          children: [
            if (cart.canUndo)
              IconButton.filledTonal(
                key: const Key('bar_undo'),
                tooltip: 'تراجع',
                onPressed: cart.undo,
                icon: const Icon(Icons.undo_rounded, color: Brand.blue),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(empty ? 'الفاتورة فارغة' : '${cart.count} قطعة', style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12.5)),
                  Text(
                    money(cart.total),
                    key: const Key('bar_total'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              key: const Key('open_cart'),
              onPressed: empty ? null : () => push(context, CartScreen(cart: cart, boot: boot!, onDone: () => setState(() {}))),
              icon: const Icon(Icons.shopping_cart_checkout_rounded),
              label: const Text('الفاتورة والدفع'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard(this.p, {required this.onTap, this.showImage = true});

  final Map<String, dynamic> p;
  final VoidCallback onTap;
  final bool showImage;

  @override
  Widget build(BuildContext context) {
    final stock = n(p['stock']).toInt();
    final service = p['is_service'] == true;
    final out = !service && stock <= 0;
    final ext = isExternal(p);
    final low = !service && !ext && !out && stock <= n(p['low_stock']).toInt();
    final hasVariant = (p['variant'] ?? '').toString().isNotEmpty;
    final options = sellOptions(p);
    final cs = Theme.of(context).colorScheme;
    return Pressable(
      onTap: onTap,
      child: Card(
        key: Key(options != null ? 'sg_${p['product_id']}' : 'sp_${p['variant_id']}'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showImage)
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: Colors.white,
                      child: LayoutBuilder(builder: (_, c) => NetImage(p['image']?.toString(), size: c.maxWidth, radius: 0)),
                    ),
                    PositionedDirectional(
                      top: 6,
                      start: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: out ? Brand.red : (low ? Brand.amber : Brand.green), borderRadius: BorderRadius.circular(10)),
                        child: Text(
                          ext
                              ? availableLabel(!out, true)
                              : service
                              ? 'خدمة'
                              : (out ? 'نفد' : '$stock'),
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p['name']}',
                    maxLines: hasVariant || (options != null && !showImage) ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, height: 1.25),
                  ),
                  // اللون/السعة: سطر وحده بدون قص حتى لا يُختار غيره
                  if (hasVariant)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${p['variant']}',
                        maxLines: 1,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, height: 1.25, color: Theme.of(context).colorScheme.primary),
                      ),
                    ),
                  if (options != null) Padding(padding: const EdgeInsets.only(top: 2), child: SellOptionDots(options)),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: options != null
                            ? FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  p['from'] == true ? 'من ${money(p['price'])}' : money(p['price']),
                                  style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.red, fontSize: 13.5),
                                ),
                              )
                            : Text(
                                money(p['price']),
                                style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.red, fontSize: 13.5),
                              ),
                      ),
                      if (!showImage)
                        Text(
                          ext
                              ? availableLabel(!out, true)
                              : service
                              ? 'خدمة'
                              : '$stock',
                          style: TextStyle(fontSize: 11, color: out ? Brand.red : cs.outline),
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

/// السلة: الأسطر، العميل، الخصم، تعليق، الدفع
class CartScreen extends StatelessWidget {
  const CartScreen({super.key, required this.cart, required this.boot, required this.onDone});

  final Cart cart;
  final Map<String, dynamic> boot;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cart,
    builder: (context, _) {
      final cs = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(title: Text(cart.heldId == null ? 'الفاتورة' : 'الفاتورة (معلّقة سابقاً)')),
        body: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 20),
          children: [
            _CustomerCard(cart: cart),
            if (cart.lines.isEmpty)
              const Padding(
                padding: EdgeInsets.all(40),
                child: EmptyView(icon: Icons.remove_shopping_cart_outlined, text: 'الفاتورة فارغة'),
              ),
            for (final l in cart.lines) _LineTile(cart: cart, line: l, sees: boot['sees_cost'] == true),
            if (cart.lines.isNotEmpty)
              SectionCard(
                child: Column(
                  children: [
                    KV('المجموع', money(cart.subtotal)),
                    if (cart.discount > 0) KV('خصم الفاتورة', '- ${money(cart.discount)}', valueColor: Brand.green),
                    if (cart.reason.isNotEmpty) KV('سبب الخصم', cart.reason),
                    if (cart.roundingDiff.abs() > .0005) KV('التقريب', '${cart.roundingDiff > 0 ? '+' : '-'} ${money(cart.roundingDiff.abs())}'),
                    if (cart.listTotal - cart.total > .0005) KV('وفّر العميل', money(cart.listTotal - cart.total), valueColor: Brand.green),
                    const Divider(),
                    KV('الإجمالي', money(cart.total), bold: true),
                  ],
                ),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: cs.surface,
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    key: const Key('pay_btn'),
                    style: FilledButton.styleFrom(backgroundColor: Brand.green, foregroundColor: Colors.white),
                    onPressed: cart.lines.isEmpty ? null : () => _pay(context),
                    icon: const Icon(Icons.point_of_sale_rounded),
                    label: Text('الدفع  ${money(cart.total)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _act(context, 'act_undo', 'تراجع', Icons.undo_rounded, Brand.blue, cart.canUndo ? cart.undo : null),
                    _act(context, 'act_discount', 'خصم', Icons.percent_rounded, Brand.green, cart.lines.isEmpty ? null : () => discountSheet(context, cart)),
                    _act(context, 'act_hold', 'تعليق', Icons.pause_rounded, const Color(0xFFC9A000), cart.lines.isEmpty ? null : () => _hold(context)),
                    _act(context, 'act_held', 'المعلّقة', Icons.list_alt_rounded, Brand.orange, () => openHeld(context, cart)),
                    _act(context, 'act_clear', 'مسح', Icons.delete_sweep_rounded, Brand.red, cart.lines.isEmpty ? null : () => _clear(context)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _act(BuildContext context, String key, String label, IconData icon, Color c, VoidCallback? onTap) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: OutlinedButton(
        key: Key(key),
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: c,
          side: BorderSide(color: onTap == null ? Theme.of(context).colorScheme.outlineVariant : c.withValues(alpha: .6)),
          padding: const EdgeInsets.symmetric(vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20),
            Text(label, maxLines: 1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    ),
  );

  Future<void> _clear(BuildContext context) async {
    if (await confirm(context, 'مسح الفاتورة الحالية؟', ok: 'مسح', danger: true)) cart.clear();
  }

  Future<void> _hold(BuildContext context) async {
    final label = await promptText(context, 'تعليق الفاتورة', initial: cart.customer?['name']?.toString() ?? '', hint: 'اسم للفاتورة (اختياري)');
    if (label == null || !context.mounted) return;
    final body = {...cart.payload(), 'label': label, if (cart.heldId != null) 'id': cart.heldId}..remove('held_id');
    final r = await Pos.run(context, Pos.post(context, 'sales/hold', body), toastOk: false);
    if (r == null) return;
    toast(r['message']?.toString() ?? 'تم تعليق الفاتورة.');
    cart.reset();
    onDone();
    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _pay(BuildContext context) async {
    final miss = cart.lines.where((l) => l.tracks && l.serials.length != l.qty).firstOrNull;
    if (miss != null) {
      toast('اكتب الأرقام التسلسلية: ${miss.name}', error: true);
      await lineSheet(context, cart, miss);
      return;
    }
    if (cart.needsReason && cart.reason.isEmpty) {
      toast('اكتب سبب الخصم أو تخفيض السعر.', error: true);
      final ok = await discountSheet(context, cart, reasonOnly: true);
      if (ok != true || !context.mounted) return;
    }
    final sale = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CheckoutSheet(cart: cart, boot: boot),
    );
    if (sale == null || !context.mounted) return;
    cart.reset();
    onDone();
    Navigator.pop(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => DoneSheet(sale: sale),
    );
  }
}

/// للاختبارات: بديل ماسح الكاميرا في شاشة البيع
@visibleForTesting
Future<String?> Function(BuildContext context)? sellScanner;

/// تعديل بيانات عميل الفاتورة (الاسم، البريد، العنوان للتوصيل، ملاحظات) ← POST customers، ثم تحديث العميل في السلة
Future<bool> editCartCustomer(BuildContext context, Cart cart) async {
  final c = cart.customer;
  if (c == null) return false;
  var full = c;
  if (c['id'] != null) {
    try {
      full = {...c, ...mapOf((await Pos.get(context, 'customers/${c['id']}'))['customer'])};
    } on ApiException catch (_) {}
    if (!context.mounted) return false;
  }
  final r = await editPosCustomer(context, full);
  if (r == null || r.isEmpty) return false;
  cart.customer = {'id': r['id'] ?? c['id'], 'phone': r['phone'] ?? c['phone'], 'name': r['name'], 'address': r['address']};
  cart.changed();
  return true;
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final c = cart.customer;
    final color = c == null ? Brand.blue : Brand.green;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: color.withValues(alpha: .08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: color.withValues(alpha: .35)),
        ),
        child: InkWell(
          key: const Key('customer_card'),
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            final r = await customerSheet(context, cart.customer);
            if (r == null) return;
            cart.customer = r.isEmpty ? null : r;
            cart.changed();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(c == null ? Icons.person_add_alt_1_rounded : Icons.person_rounded, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: c == null
                      ? Text(
                          'إضافة عميل',
                          style: TextStyle(color: color, fontWeight: FontWeight.w800),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text((c['name'] ?? '').toString().isEmpty ? 'عميل' : c['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text(c['phone'].toString(), textDirection: TextDirection.ltr),
                            if ((c['address'] ?? '').toString().isNotEmpty) Text(c['address'].toString(), style: const TextStyle(fontSize: 12.5)),
                          ],
                        ),
                ),
                if (c != null)
                  IconButton(
                    key: const Key('cust_edit'),
                    tooltip: 'تعديل بيانات العميل',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => editCartCustomer(context, cart),
                    icon: Icon(Icons.edit_rounded, color: color, size: 20),
                  ),
                Text(
                  c == null ? '' : 'تغيير',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({required this.cart, required this.line, required this.sees});

  final Cart cart;
  final CartLine line;
  final bool sees;

  @override
  Widget build(BuildContext context) {
    final l = line;
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => lineSheet(context, cart, l),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              NetImage(l.product['image']?.toString(), size: 54),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.name,
                      maxLines: (l.product['variant'] ?? '').toString().isEmpty ? 2 : null,
                      overflow: (l.product['variant'] ?? '').toString().isEmpty ? TextOverflow.ellipsis : null,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${money(l.unit)}${l.unit < l.listPrice - .0005 ? '  (بدل ${moneyShort(l.listPrice)})' : ''}${l.discount > 0 ? '  · خصم ${moneyShort(l.discount)}' : ''}',
                      style: TextStyle(fontSize: 12.5, color: l.discounted ? Brand.green : cs.outline),
                    ),
                    if (l.tracks || l.serials.isNotEmpty)
                      Text(
                        'IMEI/سيريال: ${l.serials.length}/${l.qty}',
                        style: TextStyle(fontSize: 12, color: l.serials.length == l.qty ? Brand.green : Brand.red, fontWeight: FontWeight.w700),
                      ),
                    if (l.note.isNotEmpty) Text(l.note, style: TextStyle(fontSize: 12, color: cs.outline)),
                    Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              Column(
                children: [
                  IconButton.filledTonal(key: Key('plus_${l.variantId}'), visualDensity: VisualDensity.compact, onPressed: () => cart.setQty(l, l.qty + 1), icon: const Icon(Icons.add_rounded)),
                  Text(
                    '${l.qty}',
                    key: Key('qty_${l.variantId}'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  IconButton.filledTonal(
                    key: Key('minus_${l.variantId}'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => cart.setQty(l, l.qty - 1),
                    icon: Icon(l.qty == 1 ? Icons.delete_outline_rounded : Icons.remove_rounded),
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

/// تعديل السطر: الكمية، السعر، الخصم، ملاحظة، الأرقام التسلسلية
Future<void> lineSheet(BuildContext context, Cart cart, CartLine l) async {
  final qty = TextEditingController(text: '${l.qty}');
  final price = TextEditingController(text: moneyShort(l.unit).replaceAll(',', ''));
  final disc = TextEditingController(text: l.discount > 0 ? '${l.discount}' : '');
  final note = TextEditingController(text: l.note);
  final serials = TextEditingController(text: l.serials.join('\n'));
  final cost = l.product['cost'];
  final minPrice = l.product['min_price'];
  final ok = await sheet<bool>(
    context,
    title: l.name,
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('سعر المنتج: ${money(l.listPrice)}${cost != null ? ' · التكلفة: ${money(cost)}' : ''}${minPrice != null ? ' · أقل سعر: ${money(minPrice)}' : ''}'),
        const SizedBox(height: 12),
        Field(qty, 'الكمية', number: true),
        Field(price, 'سعر القطعة', number: true),
        Field(disc, 'خصم على السطر (مبلغ)', number: true),
        Field(note, 'ملاحظة'),
        if (l.tracks || l.serials.isNotEmpty) Field(serials, 'IMEI / الأرقام التسلسلية (رقم في كل سطر)', lines: 4, hint: l.tracks ? 'مطلوب رقم لكل قطعة' : null),
        FilledButton(key: const Key('line_save'), onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
      ],
    ),
  );
  if (ok != true) return;
  cart.snapshot();
  var q = int.tryParse(qty.text.trim()) ?? l.qty;
  final max = l.maxQty;
  if (max != null && q > l.qty && q > max) {
    toast('الكمية في المخزون $max فقط: ${l.product['name']}', error: true);
    q = l.qty < max ? max : l.qty;
  }
  final p = dbl(price.text) ?? l.unit;
  l.price = (p - l.listPrice).abs() < .0005 ? null : p;
  l.discount = dbl(disc.text) ?? 0;
  l.note = note.text.trim();
  l.serials = serials.text.split(RegExp(r'[\n,]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  if (q <= 0) {
    cart.lines.remove(l);
  } else {
    l.qty = q;
  }
  cart.changed();
}

/// خصم الفاتورة (مبلغ أو نسبة) + السبب
Future<bool?> discountSheet(BuildContext context, Cart cart, {bool reasonOnly = false}) async {
  final amount = TextEditingController(text: cart.discount > 0 ? '${cart.discount}' : '');
  final reason = TextEditingController(text: cart.reason);
  var pct = false;
  final ok = await sheet<bool>(
    context,
    title: reasonOnly ? 'سبب الخصم' : 'خصم الفاتورة',
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!reasonOnly) ...[
          Choice<bool>(options: const [(false, 'مبلغ د.ك', null), (true, 'نسبة %', null)], value: pct, onChanged: (v) => set(() => pct = v)),
          const SizedBox(height: 12),
          Field(amount, pct ? 'النسبة %' : 'المبلغ', number: true),
          Wrap(
            spacing: 8,
            children: [
              for (final p in [5, 10, 15, 20])
                ActionChip(
                  label: Text('$p%'),
                  onPressed: () => set(() {
                    pct = true;
                    amount.text = '$p';
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Field(reason, 'سبب الخصم (مطلوب)', autofocus: reasonOnly),
        Wrap(
          spacing: 8,
          children: [
            for (final r in ['عميل دائم', 'عرض', 'تالف بسيط', 'موظف']) ActionChip(label: Text(r), onPressed: () => set(() => reason.text = r)),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton(key: const Key('discount_save'), onPressed: () => Navigator.pop(c, true), child: const Text('تطبيق')),
        if (!reasonOnly && cart.discount > 0)
          TextButton(
            onPressed: () {
              amount.text = '';
              Navigator.pop(c, true);
            },
            child: const Text('إزالة الخصم'),
          ),
      ],
    ),
  );
  if (ok != true) return false;
  if (!reasonOnly) {
    cart.snapshot();
    final v = dbl(amount.text) ?? 0;
    cart.discount = pct ? (cart.subtotal * v / 100 * 1000).roundToDouble() / 1000 : v;
  }
  cart.reason = reason.text.trim();
  cart.changed();
  if (cart.needsReason && cart.reason.isEmpty) {
    toast('اكتب سبب الخصم.', error: true);
    return false;
  }
  return true;
}

/// اختيار العميل: بحث مباشر بالجوال، أو إضافة عميل جديد (الاسم والعنوان)
/// يرجع {} لإزالة العميل
Future<Map<String, dynamic>?> customerSheet(BuildContext context, Map<String, dynamic>? current) => showModalBottomSheet<Map<String, dynamic>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _CustomerPicker(current: current),
);

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker({this.current});

  final Map<String, dynamic>? current;

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final name = TextEditingController();
  final address = TextEditingController();
  String full = '', digits = '';
  List<Map<String, dynamic>> results = [];
  bool adding = false, busy = false, searched = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _changed() {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 300), () async {
      if (digits.length < 3) {
        setState(() {
          results = [];
          searched = false;
        });
        return;
      }
      try {
        final r = await Pos.get(context, 'customers', {'q': digits});
        if (mounted) {
          setState(() {
            results = listOf(r['customers']);
            searched = true;
          });
        }
      } on ApiException catch (_) {}
    });
  }

  Future<void> _add() async {
    if (name.text.trim().isEmpty) {
      toast('اكتب اسم العميل.', error: true);
      return;
    }
    setState(() => busy = true);
    try {
      final r = await Pos.post(context, 'customers', {'phone': full, 'name': name.text.trim(), 'address': address.text.trim()});
      toast(r['message']?.toString() ?? '');
      final c = mapOf(r['customer']);
      if (mounted) Navigator.pop(context, {'id': c['id'], 'phone': c['phone'] ?? full, 'name': c['name'] ?? name.text.trim(), 'address': c['address'] ?? address.text.trim()});
    } on ApiException catch (e) {
      toast(firstError(e), error: true);
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _input(TextEditingController c, String label, IconData icon, {Key? key, int lines = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: c,
      maxLines: lines,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canAdd = digits.length >= 7 && searched && results.isEmpty;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Brand.teal.withValues(alpha: .14),
                  child: const Icon(Icons.person_search_rounded, color: Brand.teal),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('العميل', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      Text('ابحث برقم الجوال أو أضف عميلاً جديداً', style: TextStyle(fontSize: 12.5, color: cs.outline)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PhoneInput(
              fieldKey: const Key('cust_phone'),
              autofocus: true,
              onChanged: (v) => full = v,
              onLocal: (v) {
                setState(() {
                  digits = v;
                  adding = adding && v.length >= 7;
                });
                _changed();
              },
            ),
            if (results.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final c in results)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          key: Key('cust_${c['id']}'),
                          leading: CircleAvatar(
                            backgroundColor: Brand.yellow.withValues(alpha: .3),
                            child: Text(
                              (c['name'] ?? '').toString().trim().isEmpty ? '#' : c['name'].toString().trim().characters.first,
                              style: const TextStyle(color: Brand.navy, fontWeight: FontWeight.w800),
                            ),
                          ),
                          title: Text((c['name'] ?? '').toString().isEmpty ? c['phone'].toString() : c['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([c['phone'], c['address']].where((e) => e != null && e.toString().isNotEmpty).join(' · ')),
                          trailing: n(c['due']) > 0 ? Text('عليه ${money(c['due'])}', style: const TextStyle(color: Brand.red, fontSize: 12)) : const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.pop(context, {'id': c['id'], 'phone': c['phone'], 'name': c['name'], 'address': c['address']}),
                        ),
                      ),
                  ],
                ),
              ),
            if (canAdd && !adding)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: .5), borderRadius: BorderRadius.circular(16)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'لا يوجد عميل بهذا الرقم',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.outline),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      key: const Key('cust_add_open'),
                      onPressed: () => setState(() => adding = true),
                      icon: const Icon(Icons.person_add_rounded),
                      label: const Text('إضافة عميل جديد'),
                    ),
                  ],
                ),
              ),
            if (adding)
              Container(
                key: const Key('cust_add_form'),
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Brand.teal.withValues(alpha: .4)),
                  color: Brand.teal.withValues(alpha: .05),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_add_alt_1_rounded, color: Brand.teal),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('عميل جديد', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                        Text(
                          '+$full',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(color: cs.outline, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _input(name, 'اسم العميل', Icons.badge_outlined, key: const Key('cust_name')),
                    _input(address, 'العنوان (للتوصيل، اختياري)', Icons.location_on_outlined, lines: 2),
                    BusyButton(key: const Key('cust_add_save'), label: 'حفظ العميل', icon: Icons.check_rounded, onPressed: busy ? null : _add),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            if (widget.current != null) TextButton(onPressed: () => Navigator.pop(context, <String, dynamic>{}), child: const Text('إزالة العميل من الفاتورة')),
          ],
        ),
      ),
    );
  }
}

/// الدفع: المكان (المحل/عند الاستلام) + الحالة (مدفوع/غير مدفوع) + الطريقة
class CheckoutSheet extends StatefulWidget {
  const CheckoutSheet({super.key, required this.cart, required this.boot});

  final Cart cart;
  final Map<String, dynamic> boot;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  String where = 'shop', method = 'cash', lang = 'ar';
  bool paid = true, busy = false;
  final tendered = TextEditingController();
  final ref = TextEditingController();
  final advance = TextEditingController();
  final note = TextEditingController();
  final split = {'cash': TextEditingController(), 'knet': TextEditingController(), 'card': TextEditingController()};

  // التوصيل مع «عند الاستلام»: رسوم على العميل تنضاف للإجمالي + أجرة المندوب عليك (للأرباح فقط، لا تظهر للعميل)
  bool dlvOn = true;
  final dlvFee = TextEditingController();
  final dlvCost = TextEditingController();

  Cart get cart => widget.cart;
  bool get dlv => where == 'cod' && dlvOn;
  double get fee => dlv ? r3(dbl(dlvFee.text) ?? 0) : 0;
  double get total => r3(cart.total + fee);
  bool get credit => mapOf(widget.boot['settings'])['credit'] != false;

  @override
  void initState() {
    super.initState();
    note.text = cart.note;
    final d = mapOf(widget.boot['delivery'] ?? mapOf(widget.boot['settings'])['delivery']);
    String s3(dynamic v) => v == null ? '' : moneyShort(v).replaceAll(',', '');
    dlvFee.text = s3(d['fee'] ?? 0);
    dlvCost.text = s3(d['cost']);
  }

  double r3(double v) => (v * 1000).roundToDouble() / 1000;

  List<Map<String, dynamic>> _payments() {
    if (!paid) {
      final a = dbl(advance.text) ?? 0;
      return [
        if (a > 0) {'method': 'cash', 'amount': r3(a)},
        {'method': where == 'cod' ? 'cod' : 'credit'},
      ];
    }
    if (method == 'cash') {
      return [
        {'method': 'cash', 'amount': tendered.text.trim().isEmpty ? total : r3(dbl(tendered.text) ?? total)},
      ];
    }
    if (method == 'knet' || method == 'card') {
      return [
        {'method': method, 'amount': total, if (ref.text.trim().isNotEmpty) 'ref': ref.text.trim()},
      ];
    }
    final ps = [
      for (final e in split.entries)
        if ((dbl(e.value.text) ?? 0) > 0) {'method': e.key, 'amount': r3(dbl(e.value.text)!)},
    ];
    final sum = ps.fold<double>(0, (a, p) => a + (p['amount'] as double));
    if (credit && sum < total - .0005) ps.add({'method': 'credit'});
    return ps;
  }

  Future<void> _submit() async {
    // الفاتورة غير المدفوعة تُسجَّل على عميل، حتى يظهر المستحق في «عملاء المحل» ← عليهم آجل
    if (!paid && cart.customer == null) {
      toast('اختر العميل: الفاتورة غير المدفوعة تُسجَّل عليه حتى تظهر في «عليهم آجل».', error: true);
      final r = await customerSheet(context, null);
      if (r == null || r.isEmpty || !mounted) return;
      setState(() => cart.customer = r);
      cart.changed();
    }
    setState(() => busy = true);
    cart.note = note.text.trim();
    final body = {
      ...cart.payload(),
      'payments': _payments(),
      'client_ref': cart.ref,
      'lang': lang,
      if (!paid) 'unpaid': true,
      if (where == 'cod') 'cod': true,
      if (dlv) 'delivery': {'enabled': true, 'fee': fee, 'cost': r3(dbl(dlvCost.text) ?? 0)},
    };
    try {
      Map<String, dynamic> r;
      try {
        r = await Pos.post(context, 'sales', body);
      } on ApiException catch (e) {
        final below = e.fields?['below_cost'];
        if (below == null) rethrow;
        final msg = below is List ? below.first.toString() : below.toString();
        if (widget.boot['supervisor'] != true) throw ApiException(msg);
        if (!mounted) return;
        setState(() => busy = false);
        if (!await confirm(context, '$msg\n\nهل تريد التجاوز كمشرف؟', ok: 'بيع', danger: true)) return;
        if (!mounted) return;
        setState(() => busy = true);
        r = await Pos.post(context, 'sales', {...body, 'override': true});
      }
      final sale = mapOf(r['sale']);
      if (mounted) Navigator.pop(context, sale);
    } on ApiException catch (e) {
      toast(firstError(e), error: true);
      if (mounted) setState(() => busy = false);
    }
  }

  /// 🛵 توصيل مع مندوب: الرسوم على العميل + أجرة المندوب عليك + الصافي
  Widget _deliveryBox() {
    final net = r3(fee - (dbl(dlvCost.text) ?? 0));
    return Padding(
      key: const Key('dlv_box'),
      padding: const EdgeInsets.only(top: 10),
      child: Material(
        color: Brand.teal.withValues(alpha: .07),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Brand.teal.withValues(alpha: .25)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                key: const Key('dlv_on'),
                contentPadding: EdgeInsets.zero,
                value: dlvOn,
                onChanged: (v) => setState(() => dlvOn = v),
                title: const Text('🛵 توصيل مع مندوب', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('رسوم التوصيل تنضاف على الفاتورة'),
              ),
              if (dlvOn) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('dlv_fee'),
                        controller: dlvFee,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: numInput,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'رسوم التوصيل على العميل', helperText: 'تظهر في الفاتورة', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const Key('dlv_cost'),
                        controller: dlvCost,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: numInput,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(labelText: 'أجرة المندوب عليك', helperText: 'لا تظهر للعميل', isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Expanded(child: Text('صافي التوصيل لك')),
                    Text(
                      '${net < 0 ? '−' : ''}${money(net.abs())}',
                      key: const Key('dlv_net'),
                      style: TextStyle(fontWeight: FontWeight.w900, color: net < 0 ? Brand.red : Brand.green),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ten = tendered.text.trim().isEmpty ? total : (dbl(tendered.text) ?? 0);
    final change = ten - total;
    final splitSum = split.values.fold<double>(0, (a, c) => a + (dbl(c.text) ?? 0));
    final left = total - splitSum;
    final notes = {
      for (final s in [1, 5, 10, 20]) (total / s).ceil() * s,
    }.where((v) => v > total).take(4);
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: Brand.header, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  Text(fee > 0 ? 'المطلوب (منها توصيل ${money(fee)})' : 'المطلوب', style: const TextStyle(color: Brand.navy)),
                  Text(
                    money(total),
                    key: const Key('checkout_total'),
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: Brand.navy),
                  ),
                  if (cart.listTotal - total > .0005) Text('وفّر العميل ${money(cart.listTotal - total)}', style: const TextStyle(color: Brand.green)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text('مكان الدفع', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Choice<String>(
              options: const [('shop', 'في المحل', Icons.storefront_rounded), ('cod', 'عند الاستلام', Icons.local_shipping_rounded)],
              value: where,
              onChanged: (v) => setState(() => where = v),
            ),
            if (where == 'cod') _deliveryBox(),
            const SizedBox(height: 10),
            const Text('حالة الدفع', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Choice<bool>(options: const [(true, 'مدفوع', Icons.check_circle_rounded), (false, 'غير مدفوع', Icons.hourglass_bottom_rounded)], value: paid, onChanged: (v) => setState(() => paid = v)),
            const SizedBox(height: 14),
            if (paid) ...[
              Choice<String>(
                options: [
                  for (final m in ['cash', 'knet', 'card']) (m, Pos.method(m), Pos.methodIcon(m)),
                  ('split', 'مقسّم', Icons.call_split_rounded),
                ],
                value: method,
                onChanged: (v) => setState(() => method = v),
              ),
              const SizedBox(height: 12),
              if (method == 'cash') ...[
                TextField(
                  key: const Key('tendered'),
                  controller: tendered,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: numInput,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: 'المبلغ المستلم', hintText: moneyShort(total)),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(label: const Text('المبلغ بالضبط'), onPressed: () => setState(() => tendered.text = '')),
                    for (final v in notes) ActionChip(label: Text('$v'), onPressed: () => setState(() => tendered.text = '$v')),
                  ],
                ),
                const SizedBox(height: 8),
                change < -.0005
                    ? Text(
                        'ناقص ${money(-change)}',
                        style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w800),
                      )
                    : Text(
                        'الباقي للعميل: ${money(change)}',
                        key: const Key('change'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: Brand.green),
                      ),
              ],
              if (method == 'knet' || method == 'card') Field(ref, 'رقم العملية (اختياري)', number: true),
              if (method == 'split') ...[
                for (final e in split.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TextField(
                      key: Key('split_${e.key}'),
                      controller: e.value,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: numInput,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(labelText: Pos.method(e.key), prefixIcon: Icon(Pos.methodIcon(e.key))),
                    ),
                  ),
                Text(
                  left > .0005 ? 'المتبقي ${money(left)}${credit ? ' (يُسجّل آجل)' : ''}' : (left < -.0005 ? 'الباقي للعميل ${money(-left)}' : '✓ مكتمل'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: left > .0005 && !credit ? Brand.red : Brand.green),
                ),
              ],
            ] else ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Text(
                  where == 'cod'
                      ? 'تُحفظ الفاتورة مستحقة على العميل حتى الدفع عند الاستلام، ثم اضغط «تحصيل» في صفحة الفاتورة. اختيار العميل مطلوب.'
                      : 'تُحفظ الفاتورة مستحقة على العميل (آجل) وتُحصَّل لاحقاً. اختيار العميل مطلوب.',
                ),
              ),
              const SizedBox(height: 10),
              Field(advance, 'دفعة مقدمة كاش (اختياري)', number: true),
            ],
            const SizedBox(height: 6),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(cart.customer == null ? Icons.person_add_alt_1_rounded : Icons.person_rounded, color: cart.customer == null ? Brand.blue : Brand.green),
              title: Text(
                cart.customer == null ? (paid ? 'إضافة عميل (لإرسال الفاتورة على واتساب)' : 'اختيار العميل (مطلوب لغير المدفوعة)') : '${cart.customer!['name'] ?? ''} ${cart.customer!['phone']}',
              ),
              subtitle: (cart.customer?['address'] ?? '').toString().isEmpty ? null : Text('📍 ${cart.customer!['address']}', style: const TextStyle(fontSize: 12.5)),
              trailing: cart.customer == null
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: const Key('co_cust_edit'),
                          tooltip: 'تعديل بيانات العميل',
                          onPressed: () async {
                            if (await editCartCustomer(context, cart)) setState(() {});
                          },
                          icon: Icon(Icons.edit_rounded, color: cs.primary, size: 20),
                        ),
                        Text('تغيير', style: TextStyle(color: cs.primary)),
                      ],
                    ),
              onTap: () async {
                final r = await customerSheet(context, cart.customer);
                if (r == null) return;
                setState(() {
                  cart.customer = r.isEmpty ? null : r;
                });
                cart.changed();
              },
            ),
            Field(note, 'ملاحظة على الفاتورة'),
            Choice<String>(options: const [('ar', 'إيصال عربي', null), ('en', 'English', null)], value: lang, onChanged: (v) => setState(() => lang = v)),
            const SizedBox(height: 14),
            SizedBox(
              height: 54,
              child: FilledButton(
                key: const Key('checkout_ok'),
                style: FilledButton.styleFrom(backgroundColor: Brand.green, foregroundColor: Colors.white),
                onPressed: busy ? null : _submit,
                child: busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(
                        paid ? (where == 'cod' ? 'إتمام البيع (عند الاستلام — مدفوع)' : 'إتمام البيع') : 'حفظ الفاتورة (غير مدفوعة)',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بعد البيع: الباقي للعميل + فتح الفاتورة/واتساب/PDF
class DoneSheet extends StatefulWidget {
  const DoneSheet({super.key, required this.sale});

  final Map<String, dynamic> sale;

  @override
  State<DoneSheet> createState() => _DoneSheetState();
}

class _DoneSheetState extends State<DoneSheet> {
  String paper = '80';
  late String phone = (mapOf(widget.sale['customer'])['phone'] ?? widget.sale['phone'] ?? widget.sale['customer_phone'] ?? '').toString();
  bool sent = false;

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final id = n(sale['id']).toInt();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.check_circle_rounded, color: Brand.green, size: 64),
          Text(
            'تم البيع ✓',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
          ),
          Text(sale['number']?.toString() ?? '', textAlign: TextAlign.center),
          const SizedBox(height: 10),
          if (n(sale['change']) > 0)
            Text(
              'الباقي للعميل: ${money(sale['change'])}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Brand.green),
            )
          else
            Text(
              'الإجمالي: ${money(sale['total'])}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
          if (n(sale['due']) > 0)
            Text(
              'غير مدفوع (مستحق): ${money(sale['due'])}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Brand.red, fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 16),
          // إرسال الفاتورة للعميل على واتساب: الحجم + الرقم برمز الدولة
          Container(
            key: const Key('done_wa_box'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF25D366).withValues(alpha: .08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF25D366).withValues(alpha: .35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.chat_rounded, color: Color(0xFF1DA851)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('إرسال الفاتورة للعميل على واتساب', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                PaperChoice(value: paper, onChanged: (v) => setState(() => paper = v)),
                const SizedBox(height: 10),
                PhoneInput(initial: phone, fieldKey: const Key('done_wa_phone'), label: 'جوال العميل', onChanged: (v) => phone = v),
                FilledButton.icon(
                  key: const Key('done_wa_send'),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1DA851), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
                  onPressed: () async {
                    if (phone.isEmpty) {
                      toast('اكتب رقم جوال العميل.', error: true);
                      return;
                    }
                    await sendSaleWhatsapp(context, id, phone, paper);
                    if (mounted) setState(() => sent = true);
                  },
                  icon: Icon(sent ? Icons.done_all_rounded : Icons.send_rounded),
                  label: Text(sent ? 'أُرسلت — إرسال مرة أخرى' : 'إرسال ${paper == 'a4' ? 'فاتورة A4' : 'إيصال 80mm'}'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('done_print'),
                  onPressed: () => salePdf(context, id, sale['number']?.toString() ?? 'invoice', print: true),
                  icon: const Icon(Icons.print_rounded),
                  label: const Text('طباعة'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    push(context, SaleDetailScreen(id: id));
                  },
                  icon: const Icon(Icons.receipt_long_rounded),
                  label: const Text('الفاتورة'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(key: const Key('new_sale'), onPressed: () => Navigator.pop(context), child: const Text('بيع جديد')),
        ],
      ),
    );
  }
}

/// الفواتير المعلّقة: استرجاع أو حذف
Future<void> openHeld(BuildContext context, Cart cart) async {
  final r = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true, builder: (_) => const _HeldSheet());
  if (r == null || !context.mounted) return;
  if (cart.lines.isNotEmpty && !await confirm(context, 'الفاتورة الحالية فيها منتجات. استبدالها بالمعلّقة؟', ok: 'استبدال')) return;
  // sales/held ما يرجع track_serial/المخزون/الصورة ← نجيب المنتج من sell/products بالاسم (حتى يطلب IMEI للجهاز اللي يحتاجه)
  final full = <int, Map<String, dynamic>>{};
  for (final i in listOf(r['items'])) {
    final vid = n(i['variant_id']).toInt();
    if (vid == 0 || full.containsKey(vid) || (i['name'] ?? '').toString().isEmpty || !context.mounted) continue;
    try {
      final res = await Pos.get(context, 'sell/products', {'q': i['name'].toString(), 'per': 60});
      for (final p in listOf(res['products'])) {
        full[n(p['variant_id']).toInt()] = Map<String, dynamic>.from(p);
      }
    } on ApiException catch (_) {
      // بدون معلومات إضافية
    }
  }
  if (!context.mounted) return;
  cart.snapshot();
  cart.lines = [
    for (final i in listOf(r['items']))
      CartLine(
        {
          'stock': 9999,
          ...?full[n(i['variant_id']).toInt()],
          'variant_id': i['variant_id'],
          'name': i['name'],
          'variant': i['variant'],
          'price': i['list_price'] ?? i['price'],
          if (full[n(i['variant_id']).toInt()]?['image'] == null) 'image': i['image'],
        },
        qty: n(i['qty']).toInt(),
        price: i['price'] != null && (n(i['price']) - n(i['list_price'] ?? i['price'])).abs() > .0005 ? n(i['price']).toDouble() : null,
        discount: n(i['discount']).toDouble(),
        note: (i['note'] ?? '').toString(),
      ),
  ];
  final c = mapOf(r['customer']);
  cart.customer = (c['phone'] ?? '').toString().isEmpty ? null : c;
  cart.discount = n(r['discount']).toDouble();
  cart.reason = (r['discount_reason'] ?? '').toString() == 'معلّقة' ? '' : (r['discount_reason'] ?? '').toString();
  cart.note = (r['note'] ?? '').toString();
  cart.heldId = n(r['id']).toInt();
  cart.changed();
  toast('تم استرجاع الفاتورة المعلّقة.');
}

class _HeldSheet extends StatefulWidget {
  const _HeldSheet();

  @override
  State<_HeldSheet> createState() => _HeldSheetState();
}

class _HeldSheetState extends State<_HeldSheet> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'sales/held');

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.of(context).size.height * .7,
    child: Column(
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('الفواتير المعلّقة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
        Expanded(
          child: body((d) {
            final held = listOf(d['held']);
            if (held.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 60),
                  EmptyView(icon: Icons.pause_circle_outline_rounded, text: 'لا توجد فواتير معلّقة'),
                ],
              );
            }
            return ListView(
              children: [
                for (final h in held)
                  ListTile(
                    key: Key('held_${h['id']}'),
                    leading: const IconBox(Icons.pause_rounded, color: Brand.orange),
                    title: Text(h['label']?.toString() ?? ''),
                    subtitle: Text('${h['count']} قطعة · ${h['who'] ?? ''} · ${mapOf(h['customer'])['phone'] ?? ''}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(money(h['total']), style: const TextStyle(fontWeight: FontWeight.w800)),
                        IconButton(
                          icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
                          onPressed: () async {
                            if (!await confirm(context, 'حذف الفاتورة المعلّقة؟', danger: true, ok: 'حذف')) return;
                            if (!context.mounted) return;
                            if (await Pos.run(context, Pos.delete(context, 'sales/held/${h['id']}')) != null) reload();
                          },
                        ),
                      ],
                    ),
                    onTap: () => Navigator.pop(context, h),
                  ),
              ],
            );
          }),
        ),
      ],
    ),
  );
}
