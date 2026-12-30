import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';

/// تصفّح كل المنتجات لفاتورة الشراء: فلتر العلامة التجارية والقسم + بحث، اختيار عدة منتجات أو «تحديد الكل»
/// (sell/products?brand&category&q&page&per، والعلامات والأقسام من sell/boot). يرجع قائمة المنتجات المختارة.
class PurchaseProductPicker extends StatefulWidget {
  const PurchaseProductPicker({super.key, this.added = const {}});

  /// variant_id للمنتجات الموجودة في الفاتورة (تظهر «مضاف»)
  final Set<dynamic> added;

  @override
  State<PurchaseProductPicker> createState() => _PurchaseProductPickerState();
}

class _PurchaseProductPickerState extends State<PurchaseProductPicker> {
  static const per = 60;
  List<Map<String, dynamic>> brands = [], cats = [], items = [];
  String brand = '', cat = '', q = '';
  int page = 0, pages = 1, total = 0;
  bool loading = false, booted = false;
  String? error;
  final selected = <dynamic, Map<String, dynamic>>{};
  final search = TextEditingController();
  final scroll = ScrollController();
  Timer? _t;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.pixels > scroll.position.maxScrollExtent - 400) _more();
    });
    _boot();
  }

  @override
  void dispose() {
    _t?.cancel();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    try {
      final b = await Pos.get(context, 'sell/boot');
      if (!mounted) return;
      setState(() {
        brands = listOf(b['brands']);
        cats = listOf(b['categories']).where((c) => c['parent_id'] == null).toList();
      });
    } on ApiException {
      // الفلاتر اختيارية: القائمة تعمل بدونها
    }
    booted = true;
    _reload();
  }

  void _reload() {
    _gen++;
    setState(() {
      items = [];
      page = 0;
      pages = 1;
      error = null;
      loading = false;
    });
    _more();
  }

  Future<bool> _more() async {
    if (loading || page >= pages) return false;
    final gen = _gen;
    setState(() => loading = true);
    try {
      final r = await Pos.get(context, 'sell/products', {'q': q, 'brand': brand, 'category': cat, 'page': page + 1, 'per': per});
      if (!mounted || gen != _gen) return false;
      setState(() {
        items = [...items, ...listOf(r['products'])];
        page = n(r['page'] ?? page + 1).toInt();
        pages = n(r['pages'] ?? 1).toInt();
        total = n(r['total'] ?? items.length).toInt();
        loading = false;
      });
      return true;
    } on ApiException catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          loading = false;
          error = e.message;
        });
      }
      return false;
    }
  }

  void _search(String v) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 350), () {
      q = v.trim();
      _reload();
    });
  }

  /// المضاف مسبقاً والمنتج الخارجي (الخادم يرفضه في المشتريات) لا يُختاران
  bool _locked(Map<String, dynamic> p) => widget.added.contains(p['variant_id']) || isExternal(p);

  bool get allSelected => items.any((p) => !_locked(p)) && page >= pages && items.every((p) => _locked(p) || selected.containsKey(p['variant_id']));

  /// تحديد كل منتجات الفلتر الحالي (يحمّل باقي الصفحات أولاً، بحد 600 منتج)
  Future<void> _toggleAll() async {
    if (allSelected) {
      setState(() => selected.removeWhere((k, _) => items.any((p) => p['variant_id'] == k)));
      return;
    }
    while (page < pages && items.length < 600) {
      if (loading) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        continue;
      }
      if (!await _more()) break;
    }
    if (!mounted) return;
    setState(() {
      for (final p in items) {
        if (!_locked(p)) selected[p['variant_id']] = p;
      }
    });
  }

  String _name(Map<String, dynamic> p) => [p['name'], p['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — ');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('تصفّح المنتجات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              key: const Key('pb_search'),
              controller: search,
              onChanged: _search,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'بحث بالاسم أو الباركود', isDense: true),
            ),
          ),
          if (brands.isNotEmpty)
            FilterChips(
              key: const Key('pb_brands'),
              options: [('', 'كل العلامات', null), for (final b in brands) ('${b['id']}', b['name'].toString(), null)],
              value: brand,
              onChanged: (v) {
                brand = v;
                _reload();
              },
            ),
          if (cats.isNotEmpty)
            FilterChips(
              key: const Key('pb_cats'),
              options: [('', 'كل الأقسام', null), for (final c in cats) ('${c['id']}', c['name'].toString(), null)],
              value: cat,
              onChanged: (v) {
                cat = v;
                _reload();
              },
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text('$total منتج', style: TextStyle(color: cs.outline, fontSize: 13)),
                ),
                TextButton.icon(
                  key: const Key('pb_all'),
                  onPressed: items.isEmpty ? null : _toggleAll,
                  icon: Icon(allSelected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded),
                  label: Text(allSelected ? 'إلغاء التحديد' : 'تحديد الكل'),
                ),
              ],
            ),
          ),
          Expanded(
            child: error != null && items.isEmpty
                ? ErrorView(message: error!, onRetry: _reload)
                : items.isEmpty && (loading || !booted)
                ? const Center(child: CircularProgressIndicator.adaptive())
                : items.isEmpty
                ? const EmptyView(icon: Icons.inventory_2_outlined, text: 'لا توجد منتجات')
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.only(bottom: 100),
                    itemCount: items.length + (page < pages ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= items.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator.adaptive()),
                        );
                      }
                      final p = items[i];
                      final id = p['variant_id'];
                      final added = widget.added.contains(id);
                      final ext = isExternal(p);
                      final on = added || selected.containsKey(id);
                      return ListTile(
                        key: Key('pb_${p['variant_id']}'),
                        enabled: !_locked(p),
                        leading: NetImage(p['image']?.toString(), size: 46),
                        title: Text(_name(p), maxLines: (p['variant'] ?? '').toString().isEmpty ? 2 : null, overflow: (p['variant'] ?? '').toString().isEmpty ? TextOverflow.ellipsis : null),
                        subtitle: Text(
                          ext
                              ? 'منتج خارجي — لا يدخل المشتريات'
                              : 'المخزون ${p['stock']} · ${money(p['price'])}${p['cost'] != null ? ' · التكلفة ${moneyShort(p['cost'])}' : ''}${added ? ' · مضاف' : ''}',
                          style: TextStyle(fontSize: 12, color: !ext && n(p['stock']) <= 0 ? Brand.red : null),
                        ),
                        trailing: Checkbox(value: on, onChanged: _locked(p) ? null : (_) => _flip(p)),
                        onTap: _locked(p) ? null : () => _flip(p),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton.icon(
            key: const Key('pb_done'),
            onPressed: selected.isEmpty ? null : () => Navigator.pop(context, selected.values.toList()),
            icon: const Icon(Icons.add_shopping_cart_rounded),
            label: Text(selected.isEmpty ? 'اختر المنتجات' : 'إضافة ${selected.length} للفاتورة'),
          ),
        ),
      ),
    );
  }

  void _flip(Map<String, dynamic> p) => setState(() => selected.containsKey(p['variant_id']) ? selected.remove(p['variant_id']) : selected[p['variant_id']] = p);
}
