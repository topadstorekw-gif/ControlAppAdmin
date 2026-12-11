import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../marketing/coupons_screen.dart' show ProductPicker;

/// سلايدر الصفحة الرئيسية: GET/PUT admin/slider — كل تغيير يُحفظ فوراً مثل لوحة الويب.
/// إضافة شريحة جديدة تحتاج اختيار صور من مكتبة الوسائط (لوحة الويب).
class SliderScreen extends StatefulWidget {
  const SliderScreen({super.key});

  @override
  State<SliderScreen> createState() => _SliderScreenState();
}

class _SliderScreenState extends State<SliderScreen> with Loader {
  Map<String, dynamic> cfg = {};
  List<Map<String, dynamic>> slides = [];
  Map<String, String> effects = {};
  List<Map> categories = [], brands = [], products = [];
  bool saving = false;

  static const shadowColors = ['#0f1111', '#131921', '#37475a', '#008296', '#ff9900', '#b12704'];

  static Map<String, dynamic> _deep(Map m) => m.map((k, v) => MapEntry('$k', v is Map ? _deep(v) : (v is List ? v.map((e) => e is Map ? _deep(e) : e).toList() : v)));

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/slider');
    cfg = _deep((r['slider'] ?? {}) as Map);
    slides = [for (final s in (cfg['slides'] ?? const []) as List) Map<String, dynamic>.from(s as Map)];
    final e = r['effects'];
    effects = e is Map ? e.map((k, v) => MapEntry('$k', '$v')) : {'slide': 'انزلاق'};
    categories = ((r['categories'] ?? const []) as List).cast<Map>();
    brands = ((r['brands'] ?? const []) as List).cast<Map>();
    products = ((r['products'] ?? const []) as List).cast<Map>();
    return r;
  }

  Map<String, dynamic> _payload() => {
    'enabled': cfg['enabled'] != false,
    'autoplay': cfg['autoplay'] != false,
    'interval': (cfg['interval'] as num?)?.toInt() ?? 5,
    'effect': cfg['effect'] ?? 'slide',
    if (cfg['shadow'] is Map)
      'shadow': {'enabled': cfg['shadow']['enabled'] != false, 'strength': (cfg['shadow']['strength'] as num?)?.toInt() ?? 40, 'color': (cfg['shadow']['color'] ?? '#0f1111').toString()},
    'slides': [
      for (final s in slides)
        {
          'id': s['id'],
          'active': s['active'] != false,
          'alt': (s['alt'] ?? '').toString(),
          'image': {
            for (final k in ['desktop', 'tablet', 'mobile'])
              if (s['image'] is Map && s['image'][k] is Map && (s['image'][k]['url'] ?? '').toString().isNotEmpty) k: {'url': s['image'][k]['url']},
          },
          'link_type': s['link_type'] ?? 'none',
          'link_id': s['link_id'],
          'link_url': (s['link_url'] ?? '').toString(),
          'new_tab': s['new_tab'] == true,
        },
    ],
  };

  /// حفظ فوري؛ عند الفشل يرجع للحالة المحفوظة
  Future<void> _save() async {
    setState(() => saving = true);
    final r = await run(apiOf(context).put('admin/slider', _payload()), toastOk: false);
    if (!mounted) return;
    setState(() => saving = false);
    if (r == null) {
      reload();
    } else if (r['slider'] is Map) {
      setState(() {
        cfg = _deep(r['slider'] as Map);
        slides = [for (final s in (cfg['slides'] ?? const []) as List) Map<String, dynamic>.from(s as Map)];
      });
      HapticFeedback.lightImpact();
    }
  }

  String _img(Map s, [String prefer = 'mobile']) {
    final i = s['image'];
    if (i is! Map) return '';
    for (final k in [prefer, 'tablet', 'desktop']) {
      if (i[k] is Map && (i[k]['url'] ?? '').toString().isNotEmpty) return i[k]['url'].toString();
    }
    return '';
  }

  String _linkLabel(Map s, bool ar) {
    String nameOf(List<Map> l, String key) => l.where((e) => e['id'] == s['link_id']).map((e) => (e[key] ?? e['name'] ?? '').toString()).firstOrNull ?? '#${s['link_id']}';
    return switch (s['link_type']) {
      'category' => '${ar ? 'قسم' : 'Category'}: ${nameOf(categories, 'name_ar')}',
      'brand' => '${ar ? 'علامة' : 'Brand'}: ${nameOf(brands, 'name_ar')}',
      'product' => '${ar ? 'منتج' : 'Product'}: ${nameOf(products, 'name')}',
      'url' => s['link_url'].toString(),
      _ => ar ? 'بدون رابط' : 'No link',
    };
  }

  IconData _linkIcon(String? t) => switch (t) {
    'category' => Icons.category_rounded,
    'brand' => Icons.workspace_premium_rounded,
    'product' => Icons.shopping_bag_rounded,
    'url' => Icons.link_rounded,
    _ => Icons.link_off_rounded,
  };

  Future<void> _edit(int i) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SlideSheet(slide: slides[i], categories: categories, brands: brands, products: products, img: apiOf(context).absolute(_img(slides[i], 'desktop'))),
    );
    if (r == null) return;
    if (r['_product'] is Map) products = [...products, r.remove('_product') as Map];
    setState(() => slides[i] = r);
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(ar ? 'سلايدر الصفحة الرئيسية' : 'Home slider'),
        actions: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: saving
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : const SizedBox(width: 8),
          ),
        ],
      ),
      body: body((d) {
        final sh = cfg['shadow'] is Map ? cfg['shadow'] as Map : null;
        final live = slides.where((s) => s['active'] != false && _img(s).isNotEmpty).toList();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 40),
          children: [
            if (live.isNotEmpty)
              FadeSlideIn(
                child: _Preview(
                  key: ValueKey('${live.length}-${cfg['interval']}-${cfg['autoplay']}'),
                  urls: [for (final s in live) apiOf(context).absolute(_img(s))],
                  autoplay: cfg['autoplay'] != false,
                  interval: (cfg['interval'] as num?)?.toInt() ?? 5,
                  fade: cfg['effect'] == 'fade',
                  shadow: sh != null && sh['enabled'] != false ? _hex(sh['color']?.toString()).withValues(alpha: ((sh['strength'] as num?) ?? 40) / 100 * .6) : null,
                ),
              ),
            SectionCard(
              title: ar ? 'الإعدادات' : 'Settings',
              icon: Icons.tune_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile.adaptive(
                    key: const Key('slider_enabled'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'إظهار السلايدر في الرئيسية' : 'Show on home page'),
                    value: cfg['enabled'] != false,
                    onChanged: can
                        ? (v) {
                            setState(() => cfg['enabled'] = v);
                            _save();
                          }
                        : null,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ar ? 'تشغيل تلقائي' : 'Autoplay'),
                    value: cfg['autoplay'] != false,
                    onChanged: can
                        ? (v) {
                            setState(() => cfg['autoplay'] = v);
                            _save();
                          }
                        : null,
                  ),
                  Row(
                    children: [
                      Text(ar ? 'المدة بين الشرائح' : 'Interval'),
                      Expanded(
                        child: Slider.adaptive(
                          value: ((cfg['interval'] as num?) ?? 5).toDouble().clamp(3, 15),
                          min: 3,
                          max: 15,
                          divisions: 12,
                          activeColor: Brand.teal,
                          onChanged: can && cfg['autoplay'] != false ? (v) => setState(() => cfg['interval'] = v.round()) : null,
                          onChangeEnd: can ? (_) => _save() : null,
                        ),
                      ),
                      Text('${cfg['interval'] ?? 5} ${ar ? 'ث' : 's'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(ar ? 'حركة الانتقال' : 'Transition', style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in effects.entries)
                        ChoiceChip(
                          key: Key('effect_${e.key}'),
                          label: Text(ar ? e.value : e.key),
                          selected: (cfg['effect'] ?? 'slide') == e.key,
                          onSelected: can
                              ? (_) {
                                  setState(() => cfg['effect'] = e.key);
                                  _save();
                                }
                              : null,
                        ),
                    ],
                  ),
                  if (sh != null) ...[
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(ar ? 'ظل أسفل السلايدر (الجوال والتابلت)' : 'Shadow below (mobile & tablet)'),
                      value: sh['enabled'] != false,
                      onChanged: can
                          ? (v) {
                              setState(() => sh['enabled'] = v);
                              _save();
                            }
                          : null,
                    ),
                    if (sh['enabled'] != false) ...[
                      Row(
                        children: [
                          Text(ar ? 'القوة' : 'Strength'),
                          Expanded(
                            child: Slider.adaptive(
                              value: ((sh['strength'] as num?) ?? 40).toDouble().clamp(0, 100),
                              max: 100,
                              divisions: 20,
                              activeColor: Brand.teal,
                              onChanged: can ? (v) => setState(() => sh['strength'] = v.round()) : null,
                              onChangeEnd: can ? (_) => _save() : null,
                            ),
                          ),
                          Text('${sh['strength'] ?? 40}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                      Wrap(
                        spacing: 10,
                        children: [
                          for (final c in {...shadowColors, (sh['color'] ?? '#0f1111').toString().toLowerCase()})
                            GestureDetector(
                              onTap: can
                                  ? () {
                                      setState(() => sh['color'] = c);
                                      _save();
                                    }
                                  : null,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: _hex(c),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: sh['color'] == c ? Brand.yellow : cs.outlineVariant, width: sh['color'] == c ? 3 : 1),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
            SectionCard(
              title: '${ar ? 'الشرائح' : 'Slides'} (${slides.length})',
              icon: Icons.view_carousel_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (slides.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: EmptyView(icon: Icons.view_carousel_outlined, text: ar ? 'لا توجد شرائح بعد' : 'No slides yet'),
                    )
                  else
                    ReorderableListView(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      onReorderItem: (from, to) {
                        setState(() => slides.insert(to, slides.removeAt(from)));
                        _save();
                      },
                      children: [for (var i = 0; i < slides.length; i++) Padding(key: ValueKey(slides[i]['id'] ?? i), padding: const EdgeInsets.only(bottom: 10), child: _slideTile(i, can, ar))],
                    ),
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline_rounded, color: Brand.teal, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ar
                                ? 'إضافة شريحة جديدة أو تغيير صورها من لوحة الويب (تحتاج مكتبة الوسائط). المقاسات: كمبيوتر 1600×500، تابلت 1200×450، جوال 800×400.'
                                : 'Add slides or change images from the web dashboard (media library).',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _slideTile(int i, bool can, bool ar) {
    final s = slides[i];
    final cs = Theme.of(context).colorScheme;
    final on = s['active'] != false;
    final url = apiOf(context).absolute(_img(s, 'desktop'));
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: on ? 1 : .55,
      child: Container(
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 5,
                  child: url.isEmpty
                      ? Container(
                          color: cs.surfaceContainerHighest,
                          child: Icon(Icons.image_outlined, color: cs.outline),
                        )
                      : Image.network(
                          url,
                          fit: BoxFit.cover,
                          cacheWidth: 900,
                          errorBuilder: (_, _, _) => Container(color: cs.surfaceContainerHighest),
                        ),
                ),
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                    ),
                  ),
                ),
                for (final k in ['tablet', 'mobile'])
                  if (s['image'] is Map && s['image'][k] is Map)
                    PositionedDirectional(
                      top: 8,
                      end: k == 'mobile' ? 8 : 40,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: .55), shape: BoxShape.circle),
                        child: Icon(k == 'mobile' ? Icons.phone_iphone_rounded : Icons.tablet_mac_rounded, color: Colors.white, size: 14),
                      ),
                    ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 2, 0, 2),
              child: Row(
                children: [
                  if (can)
                    ReorderableDragStartListener(
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(Icons.drag_indicator_rounded, color: cs.outline),
                      ),
                    ),
                  Icon(_linkIcon(s['link_type']?.toString()), size: 18, color: Brand.teal),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _linkLabel(s, ar),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                        ),
                        if ((s['alt'] ?? '').toString().isNotEmpty)
                          Text(
                            s['alt'].toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: cs.outline, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  Switch.adaptive(
                    key: Key('slide_active_$i'),
                    value: on,
                    onChanged: can
                        ? (v) {
                            setState(() => s['active'] = v);
                            _save();
                          }
                        : null,
                  ),
                  if (can)
                    PopupMenuButton<String>(
                      onSelected: (a) async {
                        if (a == 'edit') {
                          await _edit(i);
                        } else if (a == 'delete' && await confirm(context, ar ? 'حذف هذه الشريحة؟' : 'Delete this slide?', danger: true)) {
                          setState(() => slides.removeAt(i));
                          await _save();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: ListTile(leading: const Icon(Icons.edit_rounded), title: Text(ar ? 'الرابط والوصف' : 'Link & text'), contentPadding: EdgeInsets.zero),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            leading: const Icon(Icons.delete_outline_rounded, color: Brand.red),
                            title: Text(ar ? 'حذف' : 'Delete', style: const TextStyle(color: Brand.red)),
                            contentPadding: EdgeInsets.zero,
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

Color _hex(String? h) {
  final v = int.tryParse((h ?? '').replaceFirst('#', ''), radix: 16);
  return v == null ? Colors.black : Color(0xFF000000 | v);
}

/// معاينة حية للسلايدر كما يظهر على الجوال
class _Preview extends StatefulWidget {
  const _Preview({super.key, required this.urls, required this.autoplay, required this.interval, required this.fade, this.shadow});

  final List<String> urls;
  final bool autoplay;
  final int interval;
  final bool fade;
  final Color? shadow;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  final page = PageController();
  int index = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    if (widget.autoplay && widget.urls.length > 1) {
      timer = Timer.periodic(Duration(seconds: widget.interval), (_) {
        if (!mounted || !page.hasClients) return;
        final next = (index + 1) % widget.urls.length;
        page.animateToPage(
          next,
          duration: Duration(milliseconds: widget.fade ? 1 : 550),
          curve: Curves.easeOutCubic,
        );
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: Column(
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: [if (widget.shadow != null) BoxShadow(color: widget.shadow!, blurRadius: 18, offset: const Offset(0, 10))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: AspectRatio(
              aspectRatio: 2,
              child: PageView.builder(
                controller: page,
                itemCount: widget.urls.length,
                onPageChanged: (i) => setState(() => index = i),
                itemBuilder: (_, i) => AnimatedOpacity(
                  duration: const Duration(milliseconds: 500),
                  opacity: !widget.fade || i == index ? 1 : 0,
                  child: Image.network(
                    widget.urls[i],
                    fit: BoxFit.cover,
                    cacheWidth: 900,
                    errorBuilder: (_, _, _) => const ColoredBox(color: Colors.black12),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.urls.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == index ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(color: i == index ? Brand.teal : Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(4)),
              ),
          ],
        ),
      ],
    ),
  );
}

/// تعديل رابط الشريحة ووصفها
class _SlideSheet extends StatefulWidget {
  const _SlideSheet({required this.slide, required this.categories, required this.brands, required this.products, required this.img});

  final Map<String, dynamic> slide;
  final List<Map> categories, brands, products;
  final String img;

  @override
  State<_SlideSheet> createState() => _SlideSheetState();
}

class _SlideSheetState extends State<_SlideSheet> {
  late final s = Map<String, dynamic>.from(widget.slide);
  late final alt = TextEditingController(text: (s['alt'] ?? '').toString());
  late final url = TextEditingController(text: (s['link_url'] ?? '').toString());
  Map? picked;

  @override
  void dispose() {
    alt.dispose();
    url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final type = (s['link_type'] ?? 'none').toString();
    final types = {'none': ar ? 'بدون' : 'None', 'category': ar ? 'قسم' : 'Category', 'product': ar ? 'منتج' : 'Product', 'brand': ar ? 'علامة' : 'Brand', 'url': ar ? 'رابط' : 'URL'};
    Widget dropdown(List<Map> list) => DropdownButtonFormField<int>(
      key: const Key('slide_target'),
      isExpanded: true,
      initialValue: list.any((e) => e['id'] == s['link_id']) ? (s['link_id'] as num).toInt() : null,
      decoration: InputDecoration(labelText: types[type]),
      items: [
        for (final e in list)
          DropdownMenuItem(
            value: (e['id'] as num).toInt(),
            child: Text('${e['parent_id'] != null ? '— ' : ''}${(e['name_ar'] ?? e['name'] ?? '').toString()}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => s['link_id'] = v),
    );
    final productName = picked?['name'] ?? widget.products.where((e) => e['id'] == s['link_id']).map((e) => e['name']).firstOrNull;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.img.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 16 / 5,
                  child: Image.network(widget.img, fit: BoxFit.cover, cacheWidth: 900, errorBuilder: (_, _, _) => const SizedBox()),
                ),
              ),
            const SizedBox(height: 14),
            Text(ar ? 'عند الضغط على الشريحة تفتح' : 'Tapping the slide opens', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in types.entries)
                  ChoiceChip(
                    key: Key('link_${e.key}'),
                    label: Text(e.value),
                    selected: type == e.key,
                    onSelected: (_) => setState(() {
                      s['link_type'] = e.key;
                      s['link_id'] = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              child: switch (type) {
                'category' => dropdown(widget.categories),
                'brand' => dropdown(widget.brands),
                'product' => OutlinedButton.icon(
                  key: const Key('pick_product'),
                  onPressed: () async {
                    final p = await showModalBottomSheet<Map>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => const ProductPicker(path: 'admin/slider/products'),
                    );
                    if (p != null) {
                      setState(() {
                        picked = p;
                        s['link_id'] = (p['id'] as num).toInt();
                      });
                    }
                  },
                  icon: const Icon(Icons.search_rounded),
                  label: Text(productName?.toString() ?? (ar ? 'اختر المنتج' : 'Choose product'), overflow: TextOverflow.ellipsis),
                ),
                'url' => Column(
                  children: [
                    TextField(
                      key: const Key('slide_url'),
                      controller: url,
                      keyboardType: TextInputType.url,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      decoration: InputDecoration(labelText: ar ? 'الرابط' : 'Link', hintText: '/deals  أو  https://…'),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(ar ? 'فتح في نافذة جديدة' : 'Open in new tab'),
                      value: s['new_tab'] == true,
                      onChanged: (v) => setState(() => s['new_tab'] = v),
                    ),
                  ],
                ),
                _ => const SizedBox(width: double.infinity),
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('slide_alt'),
              controller: alt,
              maxLength: 160,
              decoration: InputDecoration(labelText: ar ? 'وصف الصورة (لمحركات البحث)' : 'Image description (SEO)'),
            ),
            const SizedBox(height: 6),
            FilledButton.icon(
              key: const Key('save_slide'),
              onPressed: () {
                if (const ['category', 'brand', 'product'].contains(type) && s['link_id'] == null) {
                  toast(ar ? 'اختر ${types[type]}' : 'Choose a ${types[type]}', error: true);
                  return;
                }
                Navigator.pop(context, {...s, 'alt': alt.text.trim(), 'link_url': type == 'url' ? url.text.trim() : '', 'new_tab': type == 'url' && s['new_tab'] == true, '_product': ?picked});
              },
              icon: const Icon(Icons.check_rounded),
              label: Text(context.tr('save')),
            ),
          ],
        ),
      ),
    );
  }
}
