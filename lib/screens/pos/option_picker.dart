import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../product_options.dart';
import 'pos_core.dart';

/// منتج له أكثر من خيار في شاشة البيع (sell/products?group=1): بطاقة واحدة، والكاشير يحدد اللون أو السعة عند البيع.
/// `variant_id` للمنتج نفسه null، والصف الكامل لكل خيار في options.variants. متجر قديم لا يرسل options ← القائمة كما كانت.
Map<String, dynamic>? sellOptions(Map<String, dynamic> p) => p['options'] is Map ? mapOf(p['options']) : null;

bool _can(Map<String, dynamic> v) => v['is_service'] == true || n(v['stock']) > 0;

/// دوائر ألوان المنتج على بطاقته (أو «3 خيارات» إذا بدون ألوان)
class SellOptionDots extends StatelessWidget {
  const SellOptionDots(this.options, {super.key});

  final Map<String, dynamic> options;

  @override
  Widget build(BuildContext context) {
    final mute = TextStyle(fontSize: 12, height: 1.25, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.outline);
    final colors = listOf(listOf(options['groups']).where((g) => g['type'] == 'c').firstOrNull?['vals']);
    return SizedBox(
      height: 16,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          children: [
            if (colors.isEmpty) Text('${listOf(options['variants']).length} خيارات', style: mute),
            for (final c in colors.take(4)) Padding(padding: const EdgeInsetsDirectional.only(end: 5), child: _dot(context, c['c'], 15)),
            if (colors.length > 4) Text('+${colors.length - 4}', textDirection: TextDirection.ltr, style: mute),
          ],
        ),
      ),
    );
  }
}

Widget _dot(BuildContext context, Object? hex, double size) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: ProductOptions.hex(hex?.toString()),
    shape: BoxShape.circle,
    border: Border.all(color: const Color(0x8C808080)),
  ),
);

/// نافذة اختيار الخيار: ترجع صف الخيار (يُضاف للفاتورة كما هو) أو null. آخر اختيار يغلقها.
Future<Map<String, dynamic>?> pickSellOption(BuildContext context, Map<String, dynamic> p) {
  final o = sellOptions(p)!;
  final groups = listOf(o['groups']);
  return sheet<Map<String, dynamic>>(context, title: groups.length > 1 ? 'اختر الخيارات' : 'اختر ${groups.first['name']}', builder: (c, _) => _Picker(p, groups, listOf(o['variants'])));
}

class _Picker extends StatefulWidget {
  const _Picker(this.p, this.groups, this.variants);

  final Map<String, dynamic> p;
  final List<Map<String, dynamic>> groups, variants;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  // نوع فيه قيمة وحدة محدد من نفسه
  late final List<String?> sel = [for (final g in widget.groups) widget.groups.length > 1 && listOf(g['vals']).length == 1 ? '${listOf(g['vals']).first['id']}' : null];

  /// الخيارات التي فيها هذه القيمة وتوافق باقي الاختيارات
  List<Map<String, dynamic>> _fits(int gi, String id) => widget.variants.where((v) {
    final k = '${v['key']}'.split('-');
    return k[gi] == id && [for (var j = 0; j < k.length; j++) j == gi || sel[j] == null || sel[j] == k[j]].every((x) => x);
  }).toList();

  /// متوفر لكن ليس مع باقي الاختيارات: الضغط يختاره ويلغي ما يخالفه (ليس «نفد»)
  bool _other(int gi, String id) => widget.variants.any((v) => '${v['key']}'.split('-')[gi] == id && _can(v));

  void _tap(int gi, String id) {
    if (sel[gi] == id) {
      if (listOf(widget.groups[gi]['vals']).length > 1) setState(() => sel[gi] = null); // ضغطة ثانية تلغي الاختيار
      return;
    }
    setState(() {
      if (!_fits(gi, id).any(_can)) {
        for (final (j, g) in widget.groups.indexed) {
          if (listOf(g['vals']).length > 1) sel[j] = null;
        }
      }
      sel[gi] = id;
    });
    if (sel.contains(null)) return;
    Navigator.of(context).pop(widget.variants.where((v) => v['key'] == sel.join('-')).firstOrNull);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final many = widget.groups.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: NetImage(widget.p['image']?.toString(), size: 68, radius: 11),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.p['name']}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, height: 1.4),
                  ),
                  Text(many ? 'آخر اختيار يضيفه للفاتورة' : 'اضغط الخيار ويدخل الفاتورة', style: TextStyle(color: cs.outline, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
        for (final (gi, g) in widget.groups.indexed) ...[
          const SizedBox(height: 14),
          if (many)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${g['name']}',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: cs.outline),
              ),
            ),
          LayoutBuilder(
            builder: (_, box) {
              final cols = max(1, ((box.maxWidth + 8) / (MediaQuery.textScalerOf(context).scale(138) + 8)).floor());
              final vals = listOf(g['vals']);
              return Column(
                children: [
                  for (var i = 0; i < vals.length; i += cols)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var j = i; j < i + cols; j++) ...[if (j > i) const SizedBox(width: 8), Expanded(child: j < vals.length ? _tile(gi, g, vals[j]) : const SizedBox())],
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _tile(int gi, Map<String, dynamic> g, Map<String, dynamic> x) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = widget.p, id = '${x['id']}';
    final fit = _fits(gi, id), ok = fit.where(_can).toList();
    final on = sel[gi] == id, ext = isExternal(p), service = p['is_service'] == true;
    final stock = fit.fold(0, (a, v) => a + max(0, n(v['stock']).toInt()));
    final low = ok.isNotEmpty && !ext && !service && stock <= fit.fold(0, (a, v) => max(a, n(v['low_stock']).toInt()));
    final prices = (ok.isEmpty ? fit : ok).map((v) => n(v['price']).toDouble());
    final other = ok.isEmpty && _other(gi, id);
    final text = ok.isEmpty
        ? (other
              ? 'غير متوفر مع اختيارك'
              : ext
              ? availableLabel(false, true)
              : 'نفد')
        : (service ? 'خدمة' : (ext ? availableLabel(true, true) : 'المتوفر $stock'));
    return Semantics(
      button: true,
      selected: on,
      enabled: ok.isNotEmpty || other,
      child: Opacity(
        opacity: ok.isEmpty ? .5 : 1,
        child: Material(
          color: on ? const Color(0xFFFFF8D6) : Theme.of(context).cardTheme.color ?? cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: on ? const Color(0xFFE0B400) : cs.outlineVariant, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: Key('so_${gi}_$id'),
            onTap: ok.isEmpty && !other ? null : () => _tap(gi, id),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 62),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                child: Row(
                  children: [
                    if ((x['image'] ?? '').toString().isNotEmpty) ...[
                      Container(color: Colors.white, child: NetImage(x['image'].toString(), size: 44, radius: 8)),
                      const SizedBox(width: 10),
                    ] else if (g['type'] == 'c') ...[
                      _dot(context, x['c'], 28),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${x['t']}',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, height: 1.35, color: on ? Brand.navy : cs.onSurface),
                          ),
                          Text(
                            p['from'] == true && gi == widget.groups.length - 1 && prices.isNotEmpty && !other ? '$text · ${money(prices.reduce(min))}' : text,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: on
                                  ? const Color(0xFF565959)
                                  : ok.isEmpty
                                  ? (dark ? const Color(0xFFFF8F7A) : Brand.red)
                                  : low
                                  ? (dark ? const Color(0xFFFFB661) : Brand.amber)
                                  : cs.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
