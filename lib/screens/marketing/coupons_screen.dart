import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// الكوبونات والعروض: نفس لوحة الويب (admin/coupons). العرض للجميع، والتعديل للمالك والمدير.
class CouponsScreen extends StatefulWidget {
  const CouponsScreen({super.key});

  @override
  State<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends State<CouponsScreen> with Loader {
  String tab = 'all';

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/coupons');

  static const states = ['active', 'scheduled', 'expired', 'used_up', 'off'];

  static String stateLabel(String s, bool ar) => switch (s) {
    'active' => ar ? 'فعّال' : 'Active',
    'scheduled' => ar ? 'مجدول' : 'Scheduled',
    'expired' => ar ? 'منتهي' : 'Expired',
    'used_up' => ar ? 'استُنفد' : 'Used up',
    'off' => ar ? 'موقوف' : 'Off',
    _ => s,
  };

  static Color stateColor(String s) => switch (s) {
    'active' => Brand.green,
    'scheduled' => Brand.blue,
    'expired' => const Color(0xFF6B7280),
    'used_up' => Brand.amber,
    _ => Brand.red,
  };

  Future<void> _settings(String key, bool v) async {
    final st = Map<String, dynamic>.from((data!['settings'] ?? {}) as Map)..[key] = v;
    final r = await run(apiOf(context).put('admin/coupons/settings', {'codes_enabled': st['codes_enabled'] != false, 'offers_enabled': st['offers_enabled'] != false}));
    if (r != null && mounted) setState(() => data!['settings'] = r['settings']);
  }

  Future<void> _open([Map<String, dynamic>? c, bool copy = false]) async {
    final saved = await push<bool>(context, CouponFormScreen(coupon: c, meta: data!, copy: copy));
    if (saved == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    final can = context.watch<Session>().can('settings_edit');
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('coupons'))),
      floatingActionButton: can && data != null ? FloatingActionButton.extended(onPressed: () => _open(), icon: const Icon(Icons.add_rounded), label: Text(ar ? 'كوبون أو عرض' : 'New coupon')) : null,
      body: body((d) {
        final all = ((d['coupons'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final st = Map<String, dynamic>.from((d['settings'] ?? {}) as Map);
        int count(String s) => all.where((c) => c['state'] == s).length;
        final list = tab == 'all' ? all : all.where((c) => c['state'] == tab).toList();
        return ListView(
          padding: const EdgeInsets.only(bottom: 100),
          children: [
            SectionCard(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    key: const Key('codes_enabled'),
                    value: st['codes_enabled'] != false,
                    onChanged: can ? (v) => _settings('codes_enabled', v) : null,
                    secondary: const IconBox(Icons.confirmation_number_rounded, color: Brand.orange, size: 36),
                    title: Text(ar ? 'خانة «كود الخصم» في السلة' : 'Discount code box in cart'),
                    subtitle: Text(ar ? 'إيقافها يخفي الخانة من السلة وصفحة الدفع' : 'Hide it from cart and checkout'),
                  ),
                  SwitchListTile.adaptive(
                    value: st['offers_enabled'] != false,
                    onChanged: can ? (v) => _settings('offers_enabled', v) : null,
                    secondary: const IconBox(Icons.auto_awesome_rounded, color: Color(0xFF7C3AED), size: 36),
                    title: Text(ar ? 'العروض التلقائية' : 'Automatic offers'),
                    subtitle: Text(ar ? 'تُطبَّق بدون كود متى تحققت الشروط' : 'Applied without a code'),
                  ),
                ],
              ),
            ),
            FilterChips(options: [('all', ar ? 'الكل' : 'All', all.length), for (final s in states) (s, stateLabel(s, ar), count(s))], value: tab, onChanged: (v) => setState(() => tab = v)),
            const SizedBox(height: 6),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 50),
                child: EmptyView(icon: Icons.local_offer_outlined, text: ar ? 'لا توجد كوبونات' : 'No coupons'),
              ),
            for (var i = 0; i < list.length; i++) FadeSlideIn(key: ValueKey('c${list[i]['id']}'), index: i, child: _tile(list[i], can, ar)),
          ],
        );
      }),
    );
  }

  Widget _tile(Map<String, dynamic> c, bool can, bool ar) {
    final cs = Theme.of(context).colorScheme;
    final state = c['state'].toString();
    final stats = Map<String, dynamic>.from((c['stats'] ?? {}) as Map);
    final auto = c['is_auto'] == true;
    final limit = c['usage_limit'];
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(c),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(gradient: auto ? null : Brand.accent, color: auto ? const Color(0xFF7C3AED).withValues(alpha: .14) : null, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      auto ? (ar ? 'عرض تلقائي' : 'Auto offer') : c['code'].toString(),
                      style: TextStyle(fontWeight: FontWeight.w800, color: auto ? const Color(0xFF7C3AED) : Brand.navy, letterSpacing: auto ? 0 : .8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(state, label: stateLabel(state, ar), dense: true, color: stateColor(state)),
                  const Spacer(),
                  if (can)
                    Switch.adaptive(
                      value: c['is_active'] == true,
                      onChanged: (v) async {
                        final r = await run(apiOf(context).patch('admin/coupons/${c['id']}/active', {'active': v}));
                        if (r != null) reload();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if ((c['title'] ?? '').toString().isNotEmpty) Text(c['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(c['label']?.toString() ?? '', style: TextStyle(color: cs.outline)),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _stat(Icons.shopping_bag_outlined, '${stats['orders'] ?? 0} ${ar ? 'طلب' : 'orders'}'),
                  _stat(Icons.sell_outlined, Fmt.money(stats['discount'] as num?, ar: ar)),
                  _stat(Icons.payments_outlined, Fmt.money(stats['sales'] as num?, ar: ar)),
                  if (limit != null) _stat(Icons.data_usage_rounded, '${c['used_count']}/$limit'),
                  if (c['ends_at'] != null) _stat(Icons.event_rounded, Fmt.date(c['ends_at'], ar: ar, time: false)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(IconData i, String t) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(i, size: 15, color: Theme.of(context).colorScheme.outline),
      const SizedBox(width: 4),
      Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    ],
  );
}

// ───────────────────────── نموذج الكوبون ─────────────────────────

class CouponFormScreen extends StatefulWidget {
  const CouponFormScreen({super.key, this.coupon, required this.meta, this.copy = false});

  final Map<String, dynamic>? coupon;
  final Map<String, dynamic> meta; // countries, categories, brands
  final bool copy;

  @override
  State<CouponFormScreen> createState() => _CouponFormScreenState();
}

class _CouponFormScreenState extends State<CouponFormScreen> {
  late final Map<String, dynamic> c = widget.coupon == null
      ? {
          'is_auto': false,
          'type': 'percent',
          'applies_to': 'all',
          'customer_scope': 'all',
          'target_ids': <int>[],
          'exclude_ids': <int>[],
          'countries': <String>[],
          'free_shipping': false,
          'exclude_sale': false,
          'is_active': true,
        }
      : Map<String, dynamic>.from(widget.coupon!);
  late final code = TextEditingController(text: widget.copy ? '' : (c['is_auto'] == true ? '' : (c['code'] ?? '').toString()));
  late final title = TextEditingController(text: (c['title'] ?? '').toString());
  late final note = TextEditingController(text: (c['note'] ?? '').toString());
  late final value = TextEditingController(text: _num(c['value']));
  late final maxDiscount = TextEditingController(text: _num(c['max_discount']));
  late final minOrder = TextEditingController(text: _num(c['min_order']));
  late final minItems = TextEditingController(text: _num(c['min_items']));
  late final usageLimit = TextEditingController(text: _num(c['usage_limit']));
  late final perCustomer = TextEditingController(text: _num(c['per_customer_limit']));
  late DateTime? starts = _kw(c['starts_at']);
  late DateTime? ends = _kw(c['ends_at']);
  Map<String, dynamic> errors = {};
  Map<int, String> productNames = {};

  bool get editing => widget.coupon != null && !widget.copy;

  static String _num(dynamic v) {
    if (v == null) return '';
    final n = v is num ? v : num.tryParse(v.toString());
    if (n == null || n == 0) return '';
    return n == n.roundToDouble() ? n.toInt().toString() : n.toString();
  }

  /// الخادم يرسل ISO (UTC) والنموذج بتوقيت الكويت (UTC+3)
  static DateTime? _kw(dynamic iso) {
    final d = iso == null ? null : DateTime.tryParse(iso.toString());
    if (d == null) return null;
    final k = d.toUtc().add(const Duration(hours: 3));
    return DateTime(k.year, k.month, k.day, k.hour, k.minute);
  }

  List<int> ids(String k) => ((c[k] ?? []) as List).map((e) => (e as num).toInt()).toList();

  @override
  void initState() {
    super.initState();
    final all = {...ids('exclude_ids'), if (c['applies_to'] == 'products') ...ids('target_ids')};
    if (all.isNotEmpty) {
      apiOf(context)
          .get('admin/coupons/products', {'ids': all.join(',')})
          .then((r) {
            if (!mounted) return;
            setState(() => productNames = {for (final p in (r['products'] as List)) (p['id'] as num).toInt(): p['name'].toString()});
          })
          .catchError((_) {});
    }
  }

  Map<String, dynamic> _payload() {
    String? dt(DateTime? d) => d == null ? null : DateFormat("yyyy-MM-dd'T'HH:mm").format(d);
    num? n(TextEditingController t) => num.tryParse(t.text.trim());
    return {
      'is_auto': c['is_auto'] == true,
      'code': code.text.trim(),
      'title': title.text.trim(),
      'note': note.text.trim(),
      'type': c['type'],
      'value': c['type'] == 'free_shipping' ? 0 : n(value),
      'max_discount': c['type'] == 'percent' ? n(maxDiscount) : null,
      'free_shipping': c['type'] != 'free_shipping' && c['free_shipping'] == true,
      'min_order': n(minOrder) ?? 0,
      'min_items': n(minItems)?.toInt() ?? 0,
      'applies_to': c['applies_to'],
      'target_ids': c['applies_to'] == 'all' ? <int>[] : ids('target_ids'),
      'exclude_ids': ids('exclude_ids'),
      'exclude_sale': c['exclude_sale'] == true,
      'countries': c['countries'] ?? [],
      'customer_scope': c['customer_scope'],
      'usage_limit': n(usageLimit)?.toInt(),
      'per_customer_limit': n(perCustomer)?.toInt() ?? 0,
      'starts_at': dt(starts),
      'ends_at': dt(ends),
      'is_active': c['is_active'] != false,
    };
  }

  Future<void> _save() async {
    setState(() => errors = {});
    final api = apiOf(context);
    try {
      final r = editing ? await api.put('admin/coupons/${widget.coupon!['id']}', _payload()) : await api.post('admin/coupons', _payload());
      toast(r['message']?.toString() ?? '');
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => errors = e.fields ?? {});
      toast(e.message, error: true);
    }
  }

  String? err(String k) {
    final v = errors[k];
    return v is List && v.isNotEmpty ? v.first.toString() : null;
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final can = context.watch<Session>().can('settings_edit');
    final auto = c['is_auto'] == true;
    final type = c['type'].toString();
    Widget field(TextEditingController t, String label, {String? k, String? hint, bool number = false, bool decimal = false, int lines = 1, TextDirection? dir, String? suffix}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: t,
        enabled: can,
        maxLines: lines,
        textDirection: dir,
        keyboardType: number ? TextInputType.numberWithOptions(decimal: decimal) : null,
        inputFormatters: number ? [const NumInput(), FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.]' : r'[0-9]'))] : null,
        decoration: InputDecoration(labelText: label, hintText: hint, errorText: k == null ? null : err(k), suffixText: suffix),
      ),
    );
    Widget sw(String k, String label, {String? sub}) => SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      value: c[k] == true,
      onChanged: can ? (v) => setState(() => c[k] = v) : null,
      title: Text(label),
      subtitle: sub == null ? null : Text(sub),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? (ar ? 'تعديل' : 'Edit') : (ar ? 'كوبون جديد' : 'New coupon')),
        actions: [
          if (editing && can)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'copy') {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CouponFormScreen(coupon: widget.coupon, meta: widget.meta, copy: true),
                    ),
                  );
                } else if (v == 'delete' && await confirm(context, ar ? 'حذف هذا الكوبون؟ الطلبات السابقة تحتفظ بالخصم.' : 'Delete this coupon?', danger: true)) {
                  if (!context.mounted) return;
                  final r = await run(apiOf(context).delete('admin/coupons/${widget.coupon!['id']}'));
                  if (r != null && context.mounted) Navigator.pop(context, true);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'copy',
                  child: ListTile(leading: const Icon(Icons.copy_rounded), title: Text(ar ? 'نسخة مكررة' : 'Duplicate')),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: const Icon(Icons.delete_outline, color: Brand.red),
                    title: Text(ar ? 'حذف' : 'Delete'),
                  ),
                ),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 40),
        children: [
          if (!can) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(context.tr('read_only'))),
          SectionCard(
            title: ar ? 'النوع' : 'Kind',
            icon: Icons.style_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.confirmation_number_outlined), label: Text(ar ? 'كود يكتبه العميل' : 'Code')),
                    ButtonSegment(value: true, icon: const Icon(Icons.auto_awesome_outlined), label: Text(ar ? 'عرض تلقائي' : 'Auto offer')),
                  ],
                  selected: {auto},
                  onSelectionChanged: can && !editing ? (v) => setState(() => c['is_auto'] = v.first) : null,
                ),
                const SizedBox(height: 14),
                if (!auto) field(code, ar ? 'الكود' : 'Code', k: 'code', hint: 'SALE10', dir: TextDirection.ltr),
                field(title, auto ? (ar ? 'اسم العرض (يظهر للعميل في السلة)' : 'Offer name (shown in cart)') : (ar ? 'اسم داخلي (اختياري)' : 'Title (optional)'), k: 'title'),
              ],
            ),
          ),
          SectionCard(
            title: ar ? 'الخصم' : 'Discount',
            icon: Icons.percent_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'percent', label: Text(ar ? 'نسبة %' : 'Percent')),
                    ButtonSegment(value: 'fixed', label: Text(ar ? 'مبلغ ثابت' : 'Fixed')),
                    ButtonSegment(value: 'free_shipping', label: Text(ar ? 'شحن مجاني' : 'Free ship')),
                  ],
                  selected: {type},
                  onSelectionChanged: can ? (v) => setState(() => c['type'] = v.first) : null,
                ),
                const SizedBox(height: 14),
                if (type != 'free_shipping') field(value, ar ? 'قيمة الخصم' : 'Value', k: 'value', number: true, decimal: true, suffix: type == 'percent' ? '%' : (ar ? 'د.ك' : 'KWD')),
                if (type == 'percent') field(maxDiscount, ar ? 'أقصى مبلغ خصم (اختياري)' : 'Max discount (optional)', number: true, decimal: true, suffix: ar ? 'د.ك' : 'KWD'),
                if (type != 'free_shipping') sw('free_shipping', ar ? 'مع شحن مجاني أيضاً' : 'Also free shipping'),
              ],
            ),
          ),
          SectionCard(
            title: ar ? 'يُطبَّق على' : 'Applies to',
            icon: Icons.category_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: c['applies_to'].toString(),
                  decoration: InputDecoration(errorText: err('target_ids')),
                  items: [
                    DropdownMenuItem(value: 'all', child: Text(ar ? 'كل المنتجات' : 'All products')),
                    DropdownMenuItem(value: 'products', child: Text(ar ? 'منتجات معينة' : 'Specific products')),
                    DropdownMenuItem(value: 'categories', child: Text(ar ? 'أقسام معينة' : 'Specific categories')),
                    DropdownMenuItem(value: 'brands', child: Text(ar ? 'علامات تجارية معينة' : 'Specific brands')),
                  ],
                  onChanged: can
                      ? (v) => setState(
                          () => c
                            ..['applies_to'] = v
                            ..['target_ids'] = <int>[],
                        )
                      : null,
                ),
                if (c['applies_to'] != 'all') ...[const SizedBox(height: 10), _targets(ar, can)],
                const SizedBox(height: 8),
                Text(ar ? 'استثناء منتجات' : 'Exclude products', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                _productChips('exclude_ids', ar, can),
                sw('exclude_sale', ar ? 'لا يشمل المنتجات المخفّضة' : 'Exclude products on sale'),
              ],
            ),
          ),
          SectionCard(
            title: ar ? 'الشروط' : 'Conditions',
            icon: Icons.rule_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: field(minOrder, ar ? 'أقل مبلغ للطلب' : 'Min order', number: true, decimal: true)),
                    const SizedBox(width: 10),
                    Expanded(child: field(minItems, ar ? 'أقل عدد قطع' : 'Min items', number: true)),
                  ],
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: c['customer_scope'].toString(),
                  decoration: InputDecoration(labelText: ar ? 'العملاء' : 'Customers'),
                  items: [
                    DropdownMenuItem(value: 'all', child: Text(ar ? 'كل العملاء' : 'Everyone')),
                    DropdownMenuItem(value: 'registered', child: Text(ar ? 'العملاء المسجلين فقط' : 'Registered only')),
                    DropdownMenuItem(value: 'new', child: Text(ar ? 'الطلب الأول فقط' : 'First order only')),
                  ],
                  onChanged: can ? (v) => setState(() => c['customer_scope'] = v) : null,
                ),
                const SizedBox(height: 12),
                Text(ar ? 'الدول (فارغ = كل دول الشحن)' : 'Countries (empty = all)', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final co in ((widget.meta['countries'] ?? []) as List).cast<Map>())
                      FilterChip(
                        label: Text('${Fmt.countryFlag(co['code'].toString())} ${co['name']}'),
                        selected: (c['countries'] as List).contains(co['code']),
                        onSelected: can
                            ? (v) => setState(() {
                                final l = List<String>.from(c['countries'] as List);
                                v ? l.add(co['code'].toString()) : l.remove(co['code']);
                                c['countries'] = l;
                              })
                            : null,
                      ),
                  ],
                ),
              ],
            ),
          ),
          SectionCard(
            title: ar ? 'الاستخدام والمدة' : 'Usage & dates',
            icon: Icons.event_available_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: field(usageLimit, ar ? 'حد الاستخدام الكلي' : 'Total limit', number: true, hint: '∞')),
                    const SizedBox(width: 10),
                    Expanded(child: field(perCustomer, ar ? 'لكل عميل' : 'Per customer', number: true, hint: '∞')),
                  ],
                ),
                _date(ar ? 'يبدأ' : 'Starts', starts, (d) => setState(() => starts = d), can),
                const SizedBox(height: 8),
                _date(ar ? 'ينتهي' : 'Ends', ends, (d) => setState(() => ends = d), can, error: err('ends_at')),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(ar ? 'التواريخ بتوقيت الكويت' : 'Kuwait time', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
                ),
              ],
            ),
          ),
          SectionCard(
            title: ar ? 'ملاحظة داخلية' : 'Internal note',
            icon: Icons.sticky_note_2_outlined,
            child: Column(children: [field(note, ar ? 'لا تظهر للعملاء' : 'Not shown to customers', lines: 2), sw('is_active', ar ? 'مفعّل' : 'Active')]),
          ),
          if (can)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BusyButton(key: const Key('save_coupon'), label: context.tr('save'), icon: Icons.check_rounded, onPressed: _save),
            ),
        ],
      ),
    );
  }

  Widget _date(String label, DateTime? v, ValueChanged<DateTime?> set, bool can, {String? error}) {
    final ar = context.l.isAr;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: !can
          ? null
          : () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, initialDate: v ?? now, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 5));
              if (d == null || !mounted) return;
              final t = await showTimePicker(context: context, initialTime: v != null ? TimeOfDay.fromDateTime(v) : const TimeOfDay(hour: 0, minute: 0));
              set(DateTime(d.year, d.month, d.day, t?.hour ?? 0, t?.minute ?? 0));
            },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          prefixIcon: const Icon(Icons.calendar_month_rounded),
          suffixIcon: v != null && can ? IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => set(null)) : null,
        ),
        child: Text(v == null ? (ar ? 'بدون' : 'None') : DateFormat('yyyy/MM/dd  HH:mm').format(v)),
      ),
    );
  }

  Widget _targets(bool ar, bool can) {
    final kind = c['applies_to'].toString();
    if (kind == 'products') return _productChips('target_ids', ar, can);
    final list = ((widget.meta[kind] ?? []) as List).cast<Map>();
    final sel = ids('target_ids');
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final x in list)
          FilterChip(
            label: Text((x['name_ar'] ?? x['name']).toString()),
            selected: sel.contains((x['id'] as num).toInt()),
            onSelected: can
                ? (v) => setState(() {
                    final id = (x['id'] as num).toInt();
                    v ? sel.add(id) : sel.remove(id);
                    c['target_ids'] = sel;
                  })
                : null,
          ),
      ],
    );
  }

  Widget _productChips(String key, bool ar, bool can) {
    final sel = ids(key);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in sel)
          InputChip(
            label: Text(productNames[id] ?? '#$id', overflow: TextOverflow.ellipsis),
            onDeleted: can ? () => setState(() => c[key] = sel..remove(id)) : null,
          ),
        if (can)
          ActionChip(
            avatar: const Icon(Icons.add_rounded, size: 18),
            label: Text(ar ? 'إضافة منتج' : 'Add product'),
            onPressed: () async {
              final p = await showModalBottomSheet<Map>(context: context, isScrollControlled: true, builder: (_) => const ProductPicker());
              if (p == null) return;
              final id = (p['id'] as num).toInt();
              setState(() {
                productNames[id] = p['name'].toString();
                if (!sel.contains(id)) c[key] = sel..add(id);
              });
            },
          ),
      ],
    );
  }
}

/// اختيار منتج بالبحث (path: مسار البحث في الخادم)
class ProductPicker extends StatefulWidget {
  const ProductPicker({super.key, this.path = 'admin/coupons/products'});

  final String path;

  @override
  State<ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<ProductPicker> {
  List<Map> items = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  Future<void> _load(String q) async {
    setState(() => loading = true);
    try {
      final r = await apiOf(context).get(widget.path, {'q': q});
      if (mounted) setState(() => items = (r['products'] as List).cast<Map>());
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.of(context).size.height * .75,
    child: Column(
      children: [
        SearchField(hint: context.l.isAr ? 'ابحث باسم المنتج أو SKU' : 'Search name or SKU', onChanged: _load),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: ListView(
            children: [
              for (final p in items)
                ListTile(
                  leading: NetImage(p['image']?.toString(), size: 44),
                  title: Text(p['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${p['sku'] ?? ''} · ${Fmt.money(p['price'] as num?, ar: context.l.isAr)}'),
                  onTap: () => Navigator.pop(context, p),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
