import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// عناوين عميل المتجر في صفحته: عرض + إضافة/تعديل/افتراضي/حذف (للمالك والمدير)
/// POST admin/customers/{id}/addresses[/{aid}]، POST …/{aid}/default، DELETE …/{aid} ← {addresses, message}
const _countries = {'KW': 'الكويت', 'SA': 'السعودية', 'AE': 'الإمارات', 'QA': 'قطر', 'OM': 'عُمان'};

/// المحافظات لكل دولة (نفس REGIONS في public/js/countries.js)
const _regions = {
  'KW': ['العاصمة', 'حولي', 'الفروانية', 'الأحمدي', 'الجهراء', 'مبارك الكبير'],
  'SA': ['الرياض', 'مكة المكرمة', 'المدينة المنورة', 'القصيم', 'المنطقة الشرقية', 'عسير', 'تبوك', 'حائل', 'الحدود الشمالية', 'جازان', 'نجران', 'الباحة', 'الجوف'],
  'AE': ['أبوظبي', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة'],
  'QA': ['الدوحة', 'الريان', 'الوكرة', 'الخور', 'الظعاين', 'أم صلال', 'الشمال', 'الشحانية'],
  'OM': ['مسقط', 'ظفار', 'مسندم', 'البريمي', 'الداخلية', 'شمال الباطنة', 'جنوب الباطنة', 'جنوب الشرقية', 'شمال الشرقية', 'الظاهرة', 'الوسطى'],
};

String addressText(Map<dynamic, dynamic> a) {
  String s(String k) => (a[k] ?? '').toString().trim();
  return [
    if (s('country_code').isNotEmpty) '${Fmt.countryFlag(s('country_code'))} ${s('city')}'.trim() else s('city'),
    s('area'),
    if (s('block').isNotEmpty) 'قطعة ${s('block')}',
    s('street'),
    s('building'),
    if (s('floor').isNotEmpty) 'دور ${s('floor')}',
    if (s('apartment').isNotEmpty) 'شقة ${s('apartment')}',
  ].where((e) => e.isNotEmpty).join('، ');
}

bool _isDefault(Map a) => a['is_default'] == true || a['is_default'] == 1;

class CustomerAddressesCard extends StatelessWidget {
  const CustomerAddressesCard({super.key, required this.customer, required this.addresses, required this.canEdit, required this.onChanged});

  final Map<String, dynamic> customer;
  final List<Map<dynamic, dynamic>> addresses;
  final bool canEdit;
  final ValueChanged<List<dynamic>> onChanged;

  void _done(Map<String, dynamic>? r) {
    if (r != null && r['addresses'] is List) onChanged(r['addresses'] as List);
  }

  Future<void> _edit(BuildContext context, [Map<dynamic, dynamic>? a]) async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AddressEditor(customer: customer, address: a),
    );
    _done(r);
  }

  @override
  Widget build(BuildContext context) {
    if (addresses.isEmpty && !canEdit) return const SizedBox.shrink();
    final base = 'admin/customers/${customer['id']}/addresses';
    final cs = Theme.of(context).colorScheme;
    return SectionCard(
      title: 'العناوين (${addresses.length})',
      icon: Icons.location_on_outlined,
      trailing: canEdit ? TextButton.icon(key: const Key('ad_add'), onPressed: () => _edit(context), icon: const Icon(Icons.add_rounded), label: const Text('إضافة')) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (addresses.isEmpty) Text('ما عنده عنوان محفوظ.', style: TextStyle(color: cs.outline)),
          for (final (n, a) in addresses.indexed) ...[
            if (n > 0) const Divider(height: 18),
            Row(
              key: Key('ad_${a['id']}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text([a['label'], a['recipient']].where((e) => (e ?? '').toString().isNotEmpty).join(' — '), style: const TextStyle(fontWeight: FontWeight.w700)),
                          if (_isDefault(a)) const StatusChip('active', label: 'الافتراضي', color: Brand.green, dense: true),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SelectableText(addressText(a), style: const TextStyle(height: 1.5)),
                      if ((a['phone'] ?? '').toString().isNotEmpty) Text('الجوال: ${a['phone']}', style: TextStyle(fontSize: 12.5, color: cs.outline)),
                      if ((a['notes'] ?? '').toString().isNotEmpty) Text('ملاحظة: ${a['notes']}', style: TextStyle(fontSize: 12.5, color: cs.outline)),
                    ],
                  ),
                ),
                if (canEdit)
                  PopupMenuButton<String>(
                    key: Key('ad_menu_${a['id']}'),
                    onSelected: (v) async {
                      final api = apiOf(context);
                      switch (v) {
                        case 'edit':
                          await _edit(context, a);
                        case 'default':
                          _done(await run(api.post('$base/${a['id']}/default', {})));
                        case 'delete':
                          if (await confirm(context, 'حذف هذا العنوان؟ الطلبات القديمة ما تتأثر.', ok: 'حذف', danger: true)) _done(await run(api.delete('$base/${a['id']}')));
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                      if (!_isDefault(a)) const PopupMenuItem(value: 'default', child: Text('اجعله الافتراضي')),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('حذف', style: TextStyle(color: Brand.red)),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class AddressEditor extends StatefulWidget {
  const AddressEditor({super.key, required this.customer, this.address});

  final Map<String, dynamic> customer;
  final Map<dynamic, dynamic>? address;

  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  static const _keys = ['label', 'recipient', 'phone', 'area', 'block', 'street', 'building', 'floor', 'apartment', 'notes'];
  late final Map a = widget.address ?? {'recipient': widget.customer['name'], 'phone': widget.customer['phone'], 'country_code': widget.customer['phone_country']};
  late final f = {for (final k in _keys) k: TextEditingController(text: (a[k] ?? '').toString())};
  late String country = (a['country_code'] ?? 'KW').toString().isEmpty ? 'KW' : (a['country_code'] ?? 'KW').toString();
  late String? city = (a['city'] ?? '').toString().isEmpty ? null : a['city'].toString();
  late bool isDefault = _isDefault(a);
  Map<String, String> errors = {};

  @override
  void initState() {
    super.initState();
    if (widget.address == null && !_countries.containsKey(country)) country = 'KW';
  }

  @override
  void dispose() {
    for (final c in f.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => errors = {});
    try {
      final path = 'admin/customers/${widget.customer['id']}/addresses${widget.address == null ? '' : '/${widget.address!['id']}'}';
      final r = await apiOf(context).post(path, {
        for (final e in f.entries) e.key: e.key == 'phone' ? NumInput.norm(e.value.text.trim()) : e.value.text.trim(),
        'country_code': country,
        'city': city ?? '',
        'is_default': isDefault,
      });
      toast(r['message']?.toString() ?? '');
      if (mounted) Navigator.pop(context, r);
    } on ApiException catch (e) {
      if (mounted) setState(() => errors = {for (final x in (e.fields ?? {}).entries) x.key: x.value is List ? '${(x.value as List).firstOrNull ?? ''}' : '${x.value}'});
      toast(e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget t(String k, String label, {TextInputType? kb}) => TextField(
      key: Key('ad_$k'),
      controller: f[k],
      keyboardType: kb,
      decoration: InputDecoration(labelText: label, errorText: errors[k], errorMaxLines: 2),
    );
    Widget row(List<Widget> w) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, x) in w.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: x)],
        ],
      ),
    );
    // قيمة محفوظة خارج القائمة (كتابة قديمة) تبقى كما هي
    final cities = {...?_regions[country], ?city}.toList();
    final countries = {..._countries, if (!_countries.containsKey(country)) country: country};
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.address == null ? 'عنوان جديد' : 'تعديل العنوان', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 10),
          row([t('label', 'اسم العنوان (البيت، العمل)')]),
          row([t('recipient', 'اسم المستلم *'), t('phone', 'الجوال *', kb: TextInputType.phone)]),
          row([
            DropdownButtonFormField<String>(
              key: const Key('ad_country'),
              isExpanded: true,
              initialValue: country,
              decoration: InputDecoration(labelText: 'الدولة', errorText: errors['country_code']),
              items: [for (final e in countries.entries) DropdownMenuItem(value: e.key, child: Text('${Fmt.countryFlag(e.key)} ${e.value}'))],
              onChanged: (v) => setState(() {
                if (v == null || v == country) return;
                country = v;
                city = null;
              }),
            ),
            DropdownButtonFormField<String>(
              key: ValueKey('ad_city_$country'),
              isExpanded: true,
              initialValue: city,
              decoration: InputDecoration(labelText: 'المحافظة *', errorText: errors['city']),
              items: [for (final c in cities) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => setState(() => city = v),
            ),
          ]),
          row([t('area', 'المنطقة *'), if (country == 'KW') t('block', 'القطعة *')]),
          row([t('street', 'الشارع *'), t('building', 'المنزل أو المبنى *')]),
          row([t('floor', 'الدور'), t('apartment', 'الشقة')]),
          row([t('notes', 'ملاحظة للمندوب')]),
          SwitchListTile.adaptive(
            key: const Key('ad_default'),
            contentPadding: EdgeInsets.zero,
            title: const Text('العنوان الافتراضي'),
            value: isDefault,
            onChanged: (v) => setState(() => isDefault = v),
          ),
          const SizedBox(height: 8),
          BusyButton(key: const Key('ad_save'), label: 'حفظ', icon: Icons.check_rounded, onPressed: _save),
        ],
      ),
    );
  }
}
