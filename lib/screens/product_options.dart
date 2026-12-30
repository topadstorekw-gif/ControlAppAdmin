import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'catalog/product_images.dart';

/// «خيارات المنتج» (اللون، الرام، السعة…): لكل خيار سعره وكميته، ولكل لون صوره. مثل لوحة الويب (public/js/dashboard-options.js).
/// GET admin/products/{id} ← option_set {groups[{name, type c|t, vals[{id, t, c?}]}], rows[{id, key, name, qty, price, cost?}]} (null = منتج عادي)
/// + option_grid (مقاسات/ألوان أُضيفت من نقطة البيع) + option_left (كميات رجعت لخيارات محذوفة).
/// الحفظ: option_set بنفس الشكل مع seen لكل صف (الكمية عند الفتح) ← 409 option_stock_changed {key, stock} لو انباع شي وقت التعديل.
/// متجر أقدم (بدون option_set) ← البطاقة مخفية ولا يُرسل شيء.
class OptionValue {
  OptionValue(this.id, this.text, {this.color, this.ownColor = false, this.src});

  final String id;
  String text;
  String? color;

  /// اللون اختاره المستخدم بيده: لا يتغير مع الاسم
  bool ownColor;

  /// الاسم الأصلي في شبكة نقطة البيع
  final String? src;
}

class OptionGroup {
  OptionGroup(this.name, this.isColor, this.vals);

  String name;
  bool isColor;
  final List<OptionValue> vals;
}

class OptionRow {
  OptionRow({this.id, this.qty = '0', this.seen, this.price = '', this.cost = ''});

  final int? id;
  String qty, price, cost;

  /// الكمية وقت فتح المحرر
  int? seen;

  /// الكمية قبل التحويل لخارجي
  String? back;

  /// التوفر قبل التحويل لعادي
  String? extBack;

  int get q => int.tryParse(NumInput.norm(qty.trim())) ?? 0;
}

typedef OptionCombo = ({String key, List<OptionValue> vals, String name});

class ProductOptions extends ChangeNotifier {
  static const maxGroups = 3, maxValues = 20, maxCombos = 100;
  static const quick = ['اللون', 'الرام', 'السعة', 'المقاس'];
  static const named = {
    'أسود': '#22252a',
    'اسود': '#22252a',
    'أبيض': '#f4f4f4',
    'ابيض': '#f4f4f4',
    'رمادي': '#8b9096',
    'فضي': '#c9ccd1',
    'ذهبي': '#d4af5a',
    'أحمر': '#d3302f',
    'احمر': '#d3302f',
    'أزرق': '#2f6fd6',
    'ازرق': '#2f6fd6',
    'كحلي': '#1d2f55',
    'سماوي': '#7ec4ea',
    'أخضر': '#2c9c63',
    'اخضر': '#2c9c63',
    'أصفر': '#f7ca2e',
    'اصفر': '#f7ca2e',
    'برتقالي': '#f58220',
    'وردي': '#ef8fb4',
    'بنفسجي': '#7c4bc9',
    'بني': '#7a5238',
    'بيج': '#e2d3b8',
    'تيتانيوم': '#9d978d',
    'شفاف': '#e8edf1',
  };
  static const fresh = ['#22252a', '#f58220', '#f7ca2e', '#2f6fd6', '#2c9c63', '#d3302f'];

  static Color hex(String? c) => Color(0xff000000 | (int.tryParse((c ?? '').replaceFirst('#', ''), radix: 16) ?? 0x888888));

  /// الخادم يدعم الخيارات
  bool ready = false;
  bool on = false;

  /// منتج خارجي: متوفر/غير متوفر بدل الكمية وبدون تكلفة
  bool ext = false;
  bool seesCost = false;

  /// المنتج المحفوظ (null = منتج جديد)
  Map<String, dynamic>? saved;
  List<OptionGroup> groups = [];
  Map<String, OptionRow> rows = {};
  int _seq = 0;

  /// يتغير لما نكتب نحن في الخانات (لا المستخدم) حتى تُرسم من جديد
  int rev = 0;

  String? message;

  /// خيار خارجي صار متوفراً ← «متوفر للبيع» يشتغل معه (وإلا الخادم يوقف الكل)
  VoidCallback? onAvailable;

  bool get wasOn => saved?['option_set'] is Map;
  bool get _wasExt => saved != null && isExternal(saved!);
  bool get active => ready && on && combos.isNotEmpty;
  bool get withCost => seesCost && !ext;
  int get total => combos.fold(0, (a, c) => a + (rows[c.key]?.q ?? 0));

  void load(Map<String, dynamic>? product, {required bool external, required bool cost}) {
    saved = product;
    ext = external;
    seesCost = cost;
    ready = product != null && product.containsKey('option_set');
    final s = product?['option_set'];
    if (s is Map) {
      on = true;
      groups = [
        for (final g in (s['groups'] as List).cast<Map>())
          OptionGroup('${g['name'] ?? ''}', g['type'] == 'c', [
            for (final v in (g['vals'] as List).cast<Map>()) OptionValue('${v['id']}', '${v['t'] ?? ''}', color: v['c']?.toString(), ownColor: true),
          ]),
      ];
      for (final r in ((s['rows'] ?? []) as List).cast<Map>()) {
        final q = (r['qty'] as num?)?.toInt() ?? 0;
        rows['${r['key']}'] = OptionRow(id: (r['id'] as num?)?.toInt(), qty: '$q', seen: q, price: _num(r['price']), cost: _num(r['cost']));
      }
      _seq = [for (final g in groups) ...g.vals].fold(0, (m, v) {
        final n = int.tryParse(v.id.substring(1)) ?? 0;
        return n > m ? n : m;
      });
    }
  }

  static String _num(dynamic v) => v == null ? '' : (v is num && v == v.roundToDouble() ? '${v.toInt()}' : '$v');

  String _uid() => 'v${++_seq}';

  OptionValue? value(String? id) => [for (final g in groups) ...g.vals].where((v) => v.id == id).firstOrNull;

  String labelOf(dynamic id) => active ? (value(id?.toString())?.text ?? '') : '';

  List<OptionCombo> get combos {
    final gs = groups.where((g) => g.vals.isNotEmpty);
    if (gs.isEmpty) return [];
    var out = <List<OptionValue>>[[]];
    for (final g in gs) {
      out = [
        for (final c in out)
          for (final v in g.vals) [...c, v],
      ];
    }
    return [for (final c in out) (key: c.map((v) => v.id).join('-'), vals: c, name: c.map((v) => v.text.trim().isEmpty ? '…' : v.text.trim()).join(' / '))];
  }

  /// تغيّرت المجموعات: كل خيار قديم ينتقل برقمه وكميته لأول خيار جديد يطابقه، والباقي بكمية صفر
  void _remap() {
    final old = rows, list = combos, used = <String>{};
    final next = <String, OptionRow>{};
    for (final c in list) {
      if (old[c.key] case final r?) {
        next[c.key] = r;
        used.add(c.key);
      }
    }
    for (final c in list) {
      if (next.containsKey(c.key)) continue;
      final a = c.key.split('-');
      final k = old.keys.where((o) {
        final b = o.split('-');
        return !used.contains(o) && b.length != a.length && (b.every(a.contains) || a.every(b.contains));
      }).firstOrNull;
      if (k != null) used.add(k);
      next[c.key] = k != null ? old[k]! : OptionRow(qty: ext ? '1' : '0');
    }
    // أول تشغيل: كمية المنتج الحالية تنتقل لأول خيار
    if (old.isEmpty && list.isNotEmpty && saved != null && !wasOn && !_wasExt) {
      final q = (saved!['stock_qty'] as num?)?.toInt() ?? 0;
      next[list.first.key] = OptionRow(qty: ext ? '1' : '$q', seen: q)..back = ext ? '$q' : null;
    }
    rows = next;
    rev++;
  }

  /// مقاسات وألوان أُضيفت سابقاً من نقطة البيع: تُملأ هنا بكمياتها
  void _fromGrid() {
    final g = ((saved?['option_grid'] ?? []) as List).cast<Map>();
    if (g.isEmpty) return;
    List<String> names(String f) {
      final l = {for (final r in g) '${r[f] ?? ''}'}.toList();
      return l.length > 1 || l.first.isNotEmpty ? l : [];
    }

    OptionGroup make(String name, bool color, List<String> l) =>
        OptionGroup(name, color, [for (final (i, t) in l.indexed) OptionValue(_uid(), t.isEmpty ? 'أساسي' : t, src: t, color: color ? named[t] ?? fresh[i % fresh.length] : null)]);
    final colors = names('color'), sizes = names('size');
    final gc = colors.isEmpty ? null : make('اللون', true, colors), gs = sizes.isEmpty ? null : make('المقاس', false, sizes);
    groups = [?gc, ?gs];
    rows = {};
    if (groups.isEmpty) return;
    final sell = ((saved!['sale_price'] ?? saved!['price']) as num?)?.toDouble() ?? 0;
    final base = (saved!['cost'] as num?)?.toDouble();
    for (final r in g) {
      final k = [?gc?.vals.where((v) => v.src == '${r['color'] ?? ''}').firstOrNull?.id, ?gs?.vals.where((v) => v.src == '${r['size'] ?? ''}').firstOrNull?.id].join('-');
      final q = (r['qty'] as num?)?.toInt() ?? 0;
      final price = (r['price'] as num?)?.toDouble() ?? sell, cost = (r['cost'] as num?)?.toDouble();
      rows.putIfAbsent(
        k,
        () =>
            OptionRow(
                id: (r['id'] as num?)?.toInt(),
                // كان خارجياً: 9999 ليست كمية حقيقية
                qty: ext ? (_wasExt ? '$q' : '1') : (_wasExt ? '0' : '$q'),
                seen: _wasExt && !ext ? null : q,
                price: (price - sell).abs() < .0005 ? '' : _num(price),
                cost: cost == null || (base != null && (cost - base).abs() < .0005) ? '' : _num(cost),
              )
              ..back = ext && !_wasExt ? '$q' : null
              ..extBack = _wasExt && !ext ? '$q' : null,
      );
    }
    for (final c in combos) {
      rows.putIfAbsent(c.key, () => OptionRow(qty: ext ? '1' : '0'));
    }
    rev++;
  }

  void toggle(bool v) {
    on = v;
    message = null;
    if (on && groups.isEmpty) _fromGrid();
    notifyListeners();
  }

  /// العدد بعد الإضافة ضمن الحد؟
  bool _room(int n) {
    if (combos.isEmpty || n <= maxCombos) return true;
    message = 'عدد الخيارات كبير (الحد $maxCombos لكل منتج).';
    notifyListeners();
    return false;
  }

  void addGroup(String name) {
    if (groups.length >= maxGroups) return;
    final color = name == 'اللون';
    groups.add(OptionGroup(name, color, [OptionValue(_uid(), '', color: color ? fresh.first : null)]));
    _changed();
  }

  void addValue(OptionGroup g) {
    if (g.vals.length >= maxValues) {
      message = 'الحد الأقصى $maxValues قيمة لكل خيار.';
      return notifyListeners();
    }
    if (!_room(combos.length ~/ (g.vals.isEmpty ? 1 : g.vals.length) * (g.vals.length + 1))) return;
    g.vals.add(OptionValue(_uid(), '', color: g.isColor ? fresh[g.vals.length % fresh.length] : null));
    _changed();
  }

  void setType(OptionGroup g, bool color) {
    g.isColor = color;
    if (color) {
      for (final (i, v) in g.vals.indexed) {
        v.color ??= named[v.text.trim()] ?? fresh[i % fresh.length];
      }
    }
    _changed();
  }

  void removeGroup(OptionGroup g) {
    groups.remove(g);
    _changed();
  }

  void removeValue(OptionGroup g, OptionValue v) {
    g.vals.remove(v);
    _changed();
  }

  void _changed() {
    message = null;
    _remap();
    notifyListeners();
  }

  void rename(OptionValue v, String t) {
    v.text = t;
    if (v.color != null && !v.ownColor && named[t.trim()] != null) v.color = named[t.trim()];
    touch();
  }

  void setColor(OptionValue v, String c) {
    v
      ..color = c
      ..ownColor = true;
    touch();
  }

  void touch() {
    message = null;
    notifyListeners();
  }

  void fail(String m) {
    message = m;
    notifyListeners();
  }

  /// كمية محفوظة تطلع من المخزون لو انحذفت هذه القيم
  int stockOf(Iterable<String> ids) => ext ? 0 : rows.entries.where((e) => e.key.split('-').any(ids.contains)).fold(0, (a, e) => a + (e.value.seen ?? 0));

  /// تحويل لخارجي أو رجوعه: التوفر بدل الكمية
  void setExternal(bool v) {
    if (v == ext) return;
    ext = v;
    for (final r in rows.values) {
      if (v) {
        r
          ..back = r.qty
          ..qty = r.extBack ?? '1';
      } else {
        r
          ..extBack = r.qty
          ..qty = r.back ?? '0';
      }
    }
    rev++;
    notifyListeners();
  }

  /// «متوفر للبيع» رجع يشتغل وكل الخيارات متوقفة ← كلها متوفرة
  void allOn() {
    if (!on || rows.values.any((r) => r.q > 0)) return;
    for (final r in rows.values) {
      r.qty = '1';
    }
    notifyListeners();
  }

  /// المخزون تغيّر بعد فتح المحرر: الكمية الحالية في الخانة
  void stockChanged(String key, int n) {
    if (rows[key] case final r?) {
      r
        ..qty = '$n'
        ..seen = n;
      rev++;
      notifyListeners();
    }
  }

  static double? _dbl(String s) => double.tryParse(NumInput.norm(s.trim()));

  /// تنبيه قبل الحفظ، أو null
  String? check() {
    if (!ready || !on) return null;
    if (combos.isEmpty) return 'أضف قيمة واحدة على الأقل (مثل: أسود) أو أطفئ «المنتج له خيارات».';
    for (final g in groups) {
      final seen = <String>{};
      for (final v in g.vals) {
        final t = v.text.trim();
        if (t.isEmpty) return 'اكتب اسم كل قيمة في «${g.name.trim().isEmpty ? 'الخيار' : g.name.trim()}» أو احذفها.';
        if (!seen.add(t)) return '«$t» مكررة في «${g.name}».';
      }
    }
    for (final c in combos) {
      final r = rows[c.key]!;
      if (r.price.trim().isNotEmpty && (_dbl(r.price) ?? 0) <= 0) return 'سعر «${c.name}» يجب أن يكون رقماً أكبر من صفر، أو اتركه فارغاً.';
      if (withCost && r.cost.trim().isNotEmpty && (_dbl(r.cost) ?? -1) < 0) return 'تكلفة «${c.name}» يجب أن تكون رقماً.';
      final q = NumInput.norm(r.qty.trim());
      if (!ext && q.isNotEmpty && (int.tryParse(q) ?? -1) < 0) return 'كمية «${c.name}» يجب أن تكون رقماً صحيحاً.';
    }
    return null;
  }

  /// ما يُرسل في option_set (null = منتج عادي)
  Map<String, dynamic>? body() => !active
      ? null
      : {
          'groups': [
            for (final g in groups)
              if (g.vals.isNotEmpty)
                {
                  'name': g.name.trim(),
                  'type': g.isColor ? 'c' : 't',
                  'vals': [
                    for (final v in g.vals) {'id': v.id, 't': v.text.trim(), if (g.isColor) 'c': v.color ?? '#888888'},
                  ],
                },
          ],
          'rows': [
            for (final c in combos)
              if (rows[c.key] case final r?) {'id': r.id, 'key': c.key, 'price': _dbl(r.price), 'qty': r.q, if (r.seen != null) 'seen': r.seen, if (withCost) 'cost': _dbl(r.cost)},
          ],
        };
}

/// بطاقة «خيارات المنتج» في محرر المنتج
class ProductOptionsEditor extends StatelessWidget {
  const ProductOptionsEditor({super.key, required this.options, required this.images, required this.onImages, required this.basePrice, required this.baseCost, this.altOf});

  final ProductOptions options;

  /// صور المنتج [{url, thumb, media_id, alt, v}] — v = رقم القيمة صاحبة الصورة
  final List<Map<String, dynamic>> Function() images;
  final ValueChanged<List<Map<String, dynamic>>> onImages;
  final String Function() basePrice, baseCost;
  final String Function()? altOf;

  void _untag(Iterable<String> ids) {
    if (!images().any((i) => ids.contains(i['v']))) return;
    onImages([
      for (final i in images()) ids.contains(i['v']) ? {...i, 'v': null} : i,
    ]);
  }

  Future<bool> _sure(BuildContext context, Iterable<String> ids, String what) async {
    final n = options.stockOf(ids);
    return n == 0 || await confirm(context, 'حذف $what؟\n\nعنده $n قطعة في المخزون. بعد الحفظ تطلع هذه الكمية من المخزون ورأس المال. طلباته القديمة تبقى كما هي.', ok: 'حذف', danger: true);
  }

  Future<void> _toggle(BuildContext context, bool v) async {
    if (!v &&
        options.wasOn &&
        !await confirm(context, 'إيقاف خيارات المنتج؟\n\nيرجع منتجاً عادياً بكمية واحدة تكتبها في خانة المخزون، وتُحذف أسعار وكميات الخيارات بعد الحفظ.', ok: 'إيقاف', danger: true)) {
      return;
    }
    options.toggle(v);
  }

  Future<void> _delValue(BuildContext context, OptionGroup g, OptionValue v) async {
    // آخر قيمة في نوع ومعه أنواع ثانية: يختفي النوع والكميات تبقى لباقي الأنواع
    final last = g.vals.length == 1 && options.groups.where((x) => x.vals.isNotEmpty).length > 1;
    if (!last && !await _sure(context, [v.id], '«${v.text}»')) return;
    _untag([v.id]);
    options.removeValue(g, v);
  }

  Future<void> _delGroup(BuildContext context, OptionGroup g) async {
    final ids = [for (final v in g.vals) v.id];
    final alone = options.groups.where((x) => x.vals.isNotEmpty).length == 1;
    if ((g.vals.length > 1 || alone) && !await _sure(context, alone ? ids : ids.skip(1), '«${g.name}»')) return;
    _untag(ids);
    options.removeGroup(g);
  }

  Future<void> _pickColor(BuildContext context, OptionValue v) async {
    final c = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('درجة لون «${v.text.trim().isEmpty ? 'الخيار' : v.text}»', style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final h in {...ProductOptions.named.values, ?v.color})
                    InkWell(
                      key: Key('po_hex_$h'),
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(c, h),
                      child: _Dot(h, size: 44, on: h == v.color),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (c != null) options.setColor(v, c);
  }

  Future<void> _photos(BuildContext context, OptionValue v) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PhotosSheet(value: v, options: options, images: images, onImages: onImages, altOf: altOf),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: options,
    builder: (context, _) {
      final o = options;
      if (!o.ready) return const SizedBox.shrink();
      final cs = Theme.of(context).colorScheme;
      final list = o.combos, left = ((o.saved?['option_left'] ?? []) as List).cast<Map>();
      return SectionCard(
        key: const Key('product_options'),
        title: 'خيارات المنتج',
        icon: Icons.palette_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile.adaptive(
              key: const Key('po_on'),
              contentPadding: EdgeInsets.zero,
              title: const Text('المنتج له خيارات', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('مثل اللون أو الرام أو السعة: لكل خيار سعره وكميته، ولكل لون صوره.'),
              value: o.on,
              onChanged: (v) => _toggle(context, v),
            ),
            if (o.message != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  o.message!,
                  key: const Key('po_error'),
                  style: TextStyle(color: cs.error, fontWeight: FontWeight.w600),
                ),
              ),
            if (o.on) ...[
              for (final (i, g) in o.groups.indexed) _group(context, i, g),
              if (o.groups.length < ProductOptions.maxGroups)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final q in ProductOptions.quick)
                      if (!o.groups.any((g) => g.name == q)) ActionChip(key: Key('po_add_$q'), avatar: const Icon(Icons.add_rounded, size: 18), label: Text(q), onPressed: () => o.addGroup(q)),
                  ],
                ),
              if (list.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text('${o.ext ? 'السعر والتوفر' : 'السعر والكمية'} لكل خيار (${list.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    if (!o.ext)
                      Text(
                        'المجموع: ${o.total}',
                        key: const Key('po_total'),
                        style: TextStyle(color: cs.outline, fontSize: 12.5),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('اترك السعر فارغاً إذا نفس سعر المنتج.${o.ext ? '' : ' الكمية 0 = نفد.'}', style: TextStyle(color: cs.outline, fontSize: 12.5)),
                for (final c in list) _row(context, c),
              ],
            ],
            if (left.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'كميات رجعت لخيارات محذوفة وما تنباع: ${left.map((l) => '${l['name']} (${l['qty']})').join('، ')}. لبيعها أضف الخيار بنفس الاسم.',
                  key: const Key('po_left'),
                  style: const TextStyle(color: Brand.amber, fontSize: 12.5),
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _group(BuildContext context, int i, OptionGroup g) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: ObjectKey(g),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: Key('po_name_$i'),
                  initialValue: g.name,
                  maxLength: 30,
                  decoration: const InputDecoration(labelText: 'اسم الخيار', counterText: '', isDense: true),
                  onChanged: (v) => g.name = v,
                ),
              ),
              IconButton(key: Key('po_del_group_$i'), tooltip: 'حذف ${g.name}', icon: const Icon(Icons.close_rounded), onPressed: () => _delGroup(context, g)),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SegmentedButton<bool>(
              key: Key('po_type_$i'),
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: true, label: Text('ألوان')),
                ButtonSegment(value: false, label: Text('نص')),
              ],
              selected: {g.isColor},
              onSelectionChanged: (s) => options.setType(g, s.first),
            ),
          ),
          for (final v in g.vals)
            Padding(
              key: ObjectKey(v),
              padding: const EdgeInsets.only(top: 8),
              child: LayoutBuilder(
                builder: (context, box) {
                  final photos = TextButton(
                    key: Key('po_photos_${v.id}'),
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 44)),
                    onPressed: () => _photos(context, v),
                    child: Text('الصور (${images().where((m) => m['v'] == v.id).length})'),
                  );
                  // جوال صغير أو خط مكبّر: زر الصور تحت الاسم حتى يبقى الاسم مقروءاً
                  final k = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final narrow = box.maxWidth - (g.isColor ? 92 : 48) - 75 * k < 64 * k;
                  final row = Row(
                    children: [
                      if (g.isColor)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: InkWell(key: Key('po_color_${v.id}'), customBorder: const CircleBorder(), onTap: () => _pickColor(context, v), child: _Dot(v.color, size: 36)),
                        ),
                      Expanded(
                        child: TextFormField(
                          key: Key('po_val_${v.id}'),
                          initialValue: v.text,
                          maxLength: 40,
                          decoration: InputDecoration(
                            hintText: g.isColor ? 'مثال: أسود' : 'القيمة',
                            counterText: '',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          ),
                          onChanged: (t) => options.rename(v, t),
                        ),
                      ),
                      if (!narrow) photos,
                      IconButton(key: Key('po_del_${v.id}'), tooltip: 'حذف ${v.text}', icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => _delValue(context, g, v)),
                    ],
                  );
                  return narrow
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            row,
                            Align(alignment: AlignmentDirectional.centerStart, child: photos),
                          ],
                        )
                      : row;
                },
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(key: Key('po_add_val_$i'), onPressed: () => options.addValue(g), icon: const Icon(Icons.add_rounded), label: Text(g.isColor ? 'لون' : 'قيمة')),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, OptionCombo c) {
    final r = options.rows[c.key]!;
    final k = '${c.key}_${options.rev}';
    final img = [for (final v in c.vals) images().where((i) => i['v'] == v.id).firstOrNull].nonNulls.firstOrNull;
    final color = c.vals.where((v) => v.color != null).firstOrNull;
    Widget f(String name, String label, String value, ValueChanged<String> set, {String hint = '', bool whole = false}) => Expanded(
      child: TextFormField(
        key: ValueKey('po_${name}_$k'),
        initialValue: value,
        keyboardType: TextInputType.numberWithOptions(decimal: !whole),
        inputFormatters: numInput,
        decoration: InputDecoration(labelText: label, hintText: hint, isDense: true, floatingLabelBehavior: FloatingLabelBehavior.always),
        onChanged: (v) {
          set(v);
          options.touch();
        },
      ),
    );
    return Padding(
      key: Key('po_row_${c.key}'),
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (img != null) NetImage((img['thumb'] ?? img['url'])?.toString(), size: 32, radius: 8) else if (color != null) _Dot(color.color, size: 24),
              if (img != null || color != null) const SizedBox(width: 8),
              Expanded(
                child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (options.ext) ...[
                Text(r.q > 0 ? 'متوفر' : 'غير متوفر', style: const TextStyle(fontSize: 12.5)),
                Switch.adaptive(
                  key: Key('po_av_${c.key}'),
                  value: r.q > 0,
                  onChanged: (v) {
                    r.qty = v ? '1' : '0';
                    if (v) options.onAvailable?.call();
                    options.touch();
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              f('price', 'السعر', r.price, (v) => r.price = v, hint: basePrice()),
              if (options.withCost) ...[const SizedBox(width: 8), f('cost', 'التكلفة', r.cost, (v) => r.cost = v, hint: baseCost())],
              if (!options.ext) ...[const SizedBox(width: 8), f('qty', 'الكمية', r.qty, (v) => r.qty = v, hint: '0', whole: true)],
            ],
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, {required this.size, this.on = false});

  final String? color;
  final double size;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: ProductOptions.hex(color),
      shape: BoxShape.circle,
      border: Border.all(color: on ? Brand.teal : Theme.of(context).colorScheme.outlineVariant, width: on ? 3 : 1),
    ),
  );
}

/// صور قيمة واحدة: ضغطة على الصورة تربطها بهذه القيمة، وغير المربوطة تظهر مع كل الخيارات
class _PhotosSheet extends StatefulWidget {
  const _PhotosSheet({required this.value, required this.options, required this.images, required this.onImages, this.altOf});

  final OptionValue value;
  final ProductOptions options;
  final List<Map<String, dynamic>> Function() images;
  final ValueChanged<List<Map<String, dynamic>>> onImages;
  final String Function()? altOf;

  @override
  State<_PhotosSheet> createState() => _PhotosSheetState();
}

class _PhotosSheetState extends State<_PhotosSheet> {
  int uploading = 0, done = 0;

  void _set(List<Map<String, dynamic>> l) {
    widget.onImages(l);
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final id = widget.value.id, alt = widget.altOf?.call() ?? '';
    final room = productImagesMax(options: true) - widget.images().length;
    if (room <= 0) return toast('الحد الأقصى ${productImagesMax(options: true)} صورة للمنتج.', error: true);
    // النافذة قد تُغلق أثناء الرفع: الصور ترتبط بالمنتج ولو أُغلقت
    final images = widget.images, onImages = widget.onImages, options = widget.options;
    final source = await chooseImageSource(context, cameraLabel: 'تصوير المنتج');
    if (source == null || !mounted) return;
    final got = await obtainMedia(
      context,
      source,
      max: room,
      alt: alt,
      onStart: (n) {
        if (mounted) {
          setState(() {
            uploading = n;
            done = 0;
          });
        }
      },
      onProgress: (d) {
        if (mounted) setState(() => done = d);
      },
    );
    if (mounted) setState(() => uploading = 0);
    if (got.isEmpty) return;
    final v = options.value(id) == null ? null : id;
    final ids = {for (final m in got) m['id']};
    final l = [
      for (final i in images()) ids.contains(i['media_id']) ? {...i, 'v': v} : i,
    ];
    final have = {for (final i in l) i['media_id']};
    onImages([
      ...l,
      for (final m in got)
        if (!have.contains(m['id'])) {'url': m['url'], 'thumb': m['thumb'], 'media_id': m['id'], 'alt': m['alt'] ?? alt, 'v': v},
    ]);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l = widget.images(), v = widget.value;
    final name = v.text.trim().isEmpty ? 'الخيار' : v.text.trim();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('صور «$name»', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('اضغط الصور التي تظهر عند اختيار «$name». الصورة غير المحددة لأي خيار تظهر مع كل الخيارات.', style: TextStyle(color: cs.outline, fontSize: 13)),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, im) in l.indexed)
                    InkWell(
                      key: Key('po_im_$i'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _set([
                        for (final (j, x) in l.indexed) j == i ? {...x, 'v': x['v'] == v.id ? null : v.id} : x,
                      ]),
                      child: Stack(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: im['v'] == v.id ? Brand.teal : cs.outlineVariant, width: im['v'] == v.id ? 3 : 1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: NetImage((im['thumb'] ?? im['url'])?.toString(), size: 84, radius: 11),
                          ),
                          if (im['v'] == v.id) const PositionedDirectional(top: 4, end: 4, child: Icon(Icons.check_circle_rounded, color: Brand.teal, size: 22)),
                          if (im['v'] != v.id && widget.options.labelOf(im['v']).isNotEmpty) PositionedDirectional(bottom: 4, start: 4, child: OptionTag(widget.options.labelOf(im['v']))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const Key('po_photos_add'),
            onPressed: uploading > 0 ? null : _add,
            icon: const Icon(Icons.add_a_photo_rounded),
            label: Text(uploading > 0 ? 'رفع $done/$uploading…' : 'إضافة صور'),
          ),
          const SizedBox(height: 8),
          FilledButton(key: const Key('po_photos_done'), onPressed: uploading > 0 ? null : () => Navigator.pop(context), child: const Text('تم')),
        ],
      ),
    );
  }
}

/// صفحة المنتج: كل خيار وسعره وكميته (التعديل من «تعديل»)
class ProductOptionsSummary extends StatelessWidget {
  const ProductOptionsSummary({super.key, required this.product});

  final Map<String, dynamic> product;

  @override
  Widget build(BuildContext context) {
    final s = product['option_set'] as Map;
    final ar = context.l.isAr, ext = isExternal(product);
    final cs = Theme.of(context).colorScheme;
    final colors = {
      for (final g in (s['groups'] as List).cast<Map>())
        for (final v in (g['vals'] as List).cast<Map>())
          if (v['c'] != null) '${v['id']}': '${v['c']}',
    };
    final images = ((product['images'] ?? []) as List).cast<Map>();
    return SectionCard(
      key: const Key('pd_options'),
      title: ar ? 'خيارات المنتج' : 'Product options',
      icon: Icons.palette_outlined,
      child: Column(
        children: [
          for (final r in ((s['rows'] ?? []) as List).cast<Map>())
            () {
              final ids = '${r['key']}'.split('-');
              final img = images.where((i) => ids.contains(i['v'])).firstOrNull, color = ids.map((i) => colors[i]).nonNulls.firstOrNull;
              final q = (r['qty'] as num?)?.toInt() ?? 0;
              return Padding(
                key: Key('pd_opt_${r['key']}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    if (img != null) NetImage((img['thumb'] ?? img['url'])?.toString(), size: 36, radius: 8) else if (color != null) _Dot(color, size: 26),
                    if (img != null || color != null) const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            Fmt.money((r['price'] ?? product['sale_price'] ?? product['price']) as num?, ar: ar),
                            style: TextStyle(color: cs.outline, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    StatusChip(q > 0 ? 'completed' : 'cancelled', label: ext ? availableLabel(q > 0, ar) : '${context.tr('stock')}: $q', dense: true),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}
