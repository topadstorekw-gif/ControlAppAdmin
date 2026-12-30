import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../widgets/common.dart';

/// إضافة طلب من التطبيق أو تعديل طلب (العميل، العنوان، المنتجات والكميات، المبالغ، الملاحظات)
class OrderEditScreen extends StatefulWidget {
  const OrderEditScreen({super.key, this.order});

  final Map<String, dynamic>? order;

  @override
  State<OrderEditScreen> createState() => _OrderEditScreenState();
}

class _OrderEditScreenState extends State<OrderEditScreen> {
  final _form = GlobalKey<FormState>();
  final f = <String, TextEditingController>{};
  String country = 'KW';
  String paymentStatus = 'pending';
  String status = 'new';
  bool notify = false;
  List<Map<String, dynamic>> items = [];
  Map<String, String> countries = {'KW': 'الكويت', 'SA': 'السعودية', 'AE': 'الإمارات', 'QA': 'قطر', 'OM': 'عُمان', 'BH': 'البحرين'};
  String? error;

  bool get isNew => widget.order == null;

  TextEditingController c(String k, [String? v]) => f.putIfAbsent(k, () => TextEditingController(text: v ?? ''));

  @override
  void initState() {
    super.initState();
    final o = widget.order;
    final cust = Map<String, dynamic>.from((o?['customer'] ?? {}) as Map);
    final a = Map<String, dynamic>.from((o?['address'] ?? {}) as Map);
    c('name', cust['name']?.toString());
    c('phone', cust['phone']?.toString());
    c('email', cust['email']?.toString());
    for (final k in ['governorate', 'city', 'area', 'block', 'street', 'avenue', 'building']) {
      c(k, a[k]?.toString());
    }
    c('shipping_fee', (o?['shipping_fee'] ?? 0).toString());
    c('discount', (o?['discount'] ?? 0).toString());
    c('delivery_label', o?['delivery']?['label']?.toString());
    c('delivery_eta', o?['delivery']?['eta']?.toString());
    c('customer_notes', o?['notes']?.toString());
    c('admin_notes', o?['admin_notes']?.toString());
    c('customer_message');
    country = (o?['country'] ?? a['country'] ?? 'KW').toString();
    paymentStatus = (o?['payment_status'] ?? 'pending').toString();
    items = ((o?['edit_items'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _loadCountries();
  }

  Future<void> _loadCountries() async {
    try {
      final r = await apiOf(context).get('admin/payments');
      if (r['country_names'] is Map && mounted) setState(() => countries = Map<String, String>.from((r['country_names'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()))));
    } on ApiException {
      //
    }
  }

  double get subtotal => items.fold(0, (s, i) => s + ((i['price'] as num?) ?? 0) * ((i['qty'] as num?) ?? 1));

  Future<void> _addProduct() async {
    final p = await showModalBottomSheet<Map<String, dynamic>>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const _ProductPicker());
    if (p == null) return;
    setState(() {
      final existing = items.indexWhere((i) => i['variant_id'] != null && i['variant_id'] == p['variant_id']);
      if (existing >= 0) {
        items[existing]['qty'] = ((items[existing]['qty'] as num) + 1).toInt();
      } else {
        items.add({
          'product_id': p['product_id'],
          'variant_id': p['variant_id'],
          'name': p['name'],
          'variant': p['variant'],
          'price': p['price'],
          'qty': 1,
          'image': p['image'],
          'stock': p['stock'],
          'external': p['external'],
        });
      }
    });
  }

  Future<void> _addManual() async {
    final name = await promptText(context, context.l.isAr ? 'اسم المنتج (يدوي بدون مخزون)' : 'Manual item name');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final price = await promptText(context, context.tr('price'), keyboard: const TextInputType.numberWithOptions(decimal: true));
    setState(() => items.add({'name': name.trim(), 'price': double.tryParse(price ?? '') ?? 0, 'qty': 1}));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (items.isEmpty) {
      setState(() => error = context.l.isAr ? 'أضف منتجاً واحداً على الأقل.' : 'Add at least one item.');
      return;
    }
    final body = {
      if (widget.order?['customer_id'] != null) 'customer_id': widget.order!['customer_id'],
      'name': f['name']!.text.trim(),
      'phone': f['phone']!.text.trim(),
      'email': f['email']!.text.trim(),
      'country': country,
      for (final k in ['governorate', 'city', 'area', 'block', 'street', 'avenue', 'building']) k: f[k]!.text.trim(),
      'items': [
        // id السطر: المنتج الخارجي المحذوف من المتجر يبقى خارجياً في الطلب
        for (final i in items) {'id': ?i['id'], 'product_id': i['product_id'], 'variant_id': i['variant_id'], 'name': i['name'], 'price': i['price'], 'qty': i['qty']},
      ],
      'shipping_fee': double.tryParse(f['shipping_fee']!.text) ?? 0,
      'discount': double.tryParse(f['discount']!.text) ?? 0,
      'delivery_label': f['delivery_label']!.text.trim(),
      'delivery_eta': f['delivery_eta']!.text.trim(),
      'payment_status': paymentStatus,
      if (isNew) 'status': status,
      'customer_notes': f['customer_notes']!.text.trim(),
      'admin_notes': f['admin_notes']!.text.trim(),
      if (!isNew) 'customer_message': f['customer_message']!.text.trim(),
      'notify': notify,
    };
    try {
      final api = apiOf(context);
      final r = isNew ? await api.post('admin/orders', body) : await api.post('admin/orders/${widget.order!['id']}', body);
      toast(r['message']?.toString() ?? '');
      if (mounted) Navigator.pop(context, (r['order']?['id'] as num?)?.toInt());
    } on ApiException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final kw = country == 'KW';
    Widget field(String k, String label, {bool req = false, TextInputType? kb, int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: f[k],
        keyboardType: kb,
        inputFormatters: numFmt(kb),
        maxLines: lines,
        decoration: InputDecoration(labelText: label + (req ? ' *' : '')),
        validator: req ? (v) => (v ?? '').trim().isEmpty ? label : null : null,
      ),
    );
    final total = subtotal - (double.tryParse(f['discount']!.text) ?? 0) + (double.tryParse(f['shipping_fee']!.text) ?? 0);
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? (ar ? 'طلب جديد' : 'New order') : '${context.tr('edit')} #${widget.order!['number']}')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: BusyButton(
            label: '${context.tr('save')} · ${Fmt.money(total, ar: ar)}',
            icon: Icons.check_rounded,
            onPressed: _save,
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
                ),
              ),
            SectionCard(
              title: context.tr('customer'),
              icon: Icons.person_outline,
              child: Column(
                children: [
                  field('name', ar ? 'الاسم' : 'Name', req: true),
                  field('phone', ar ? 'الجوال مع رمز الدولة' : 'Phone (+965…)', req: true, kb: TextInputType.phone),
                  field('email', context.tr('email'), kb: TextInputType.emailAddress),
                ],
              ),
            ),
            SectionCard(
              title: context.tr('address'),
              icon: Icons.location_on_outlined,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: countries.containsKey(country) ? country : null,
                      decoration: InputDecoration(labelText: ar ? 'الدولة' : 'Country'),
                      items: [for (final e in countries.entries) DropdownMenuItem(value: e.key, child: Text('${Fmt.countryFlag(e.key)} ${e.value}'))],
                      onChanged: (v) => setState(() => country = v ?? 'KW'),
                    ),
                  ),
                  if (!kw) field('city', ar ? 'المدينة' : 'City'),
                  field('governorate', ar ? 'المحافظة' : 'Governorate'),
                  field('area', ar ? 'المنطقة' : 'Area', req: true),
                  Row(
                    children: [
                      Expanded(child: field('block', ar ? 'القطعة' : 'Block', req: kw)),
                      const SizedBox(width: 10),
                      Expanded(child: field('street', ar ? 'الشارع' : 'Street')),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: field('avenue', ar ? 'الجادة' : 'Avenue')),
                      const SizedBox(width: 10),
                      Expanded(child: field('building', ar ? 'المنزل / المبنى' : 'Building')),
                    ],
                  ),
                ],
              ),
            ),
            SectionCard(
              title: context.tr('items'),
              icon: Icons.shopping_bag_outlined,
              trailing: PopupMenuButton<String>(
                icon: const Icon(Icons.add_circle_outline),
                onSelected: (v) => v == 'p' ? _addProduct() : _addManual(),
                itemBuilder: (_) => [PopupMenuItem(value: 'p', child: Text(ar ? 'منتج من المتجر' : 'Store product')), PopupMenuItem(value: 'm', child: Text(ar ? 'منتج يدوي' : 'Manual item'))],
              ),
              child: Column(
                children: [
                  if (items.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(context.tr('empty'))),
                  for (var idx = 0; idx < items.length; idx++) _itemRow(idx),
                ],
              ),
            ),
            SectionCard(
              title: context.tr('payment'),
              icon: Icons.payments_outlined,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: field('shipping_fee', context.tr('shipping_fee'), kb: const TextInputType.numberWithOptions(decimal: true))),
                      const SizedBox(width: 10),
                      Expanded(child: field('discount', context.tr('discount'), kb: const TextInputType.numberWithOptions(decimal: true))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: field('delivery_label', ar ? 'طريقة التوصيل' : 'Delivery method')),
                      const SizedBox(width: 10),
                      Expanded(child: field('delivery_eta', ar ? 'مدة التوصيل' : 'Delivery ETA')),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: paymentStatus,
                    decoration: InputDecoration(labelText: ar ? 'حالة الدفع' : 'Payment status'),
                    items: [
                      for (final p in ['pending', 'paid', 'failed', 'refunded']) DropdownMenuItem(value: p, child: Text(context.l.status(p))),
                    ],
                    onChanged: (v) => setState(() => paymentStatus = v ?? 'pending'),
                  ),
                  if (isNew) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: status,
                      decoration: InputDecoration(labelText: ar ? 'حالة الطلب' : 'Order status'),
                      items: [for (final s in Fmt.statuses) DropdownMenuItem(value: s, child: Text(context.l.status(s)))],
                      onChanged: (v) => setState(() => status = v ?? 'new'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  KV(context.tr('subtotal'), Fmt.money(subtotal, ar: ar)),
                  KV(context.tr('total'), Fmt.money(total, ar: ar), bold: true),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'الملاحظات' : 'Notes',
              icon: Icons.notes_rounded,
              child: Column(
                children: [
                  field('customer_notes', context.tr('customer_notes'), lines: 2),
                  field('admin_notes', context.tr('admin_notes'), lines: 2),
                  if (!isNew) field('customer_message', context.tr('note_customer'), lines: 2),
                  SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, value: notify, onChanged: (v) => setState(() => notify = v), title: Text(context.tr('notify_customer'))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemRow(int idx) {
    final i = items[idx];
    final ar = context.l.isAr;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          NetImage(i['image']?.toString(), size: 44),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(i['name'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
                if ((i['variant'] ?? '').toString().isNotEmpty) Text('${i['variant']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                if (isExternal(i)) const Padding(padding: EdgeInsets.symmetric(vertical: 3), child: ExternalChip()),
                InkWell(
                  onTap: () async {
                    final v = await promptText(context, context.tr('price'), initial: '${i['price']}', keyboard: const TextInputType.numberWithOptions(decimal: true));
                    final d = double.tryParse(v ?? '');
                    if (d != null) setState(() => i['price'] = d);
                  },
                  child: Text(
                    '${Fmt.money(i['price'] as num?, ar: ar)} ✎',
                    style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () => setState(() {
              if ((i['qty'] as num) > 1) {
                i['qty'] = (i['qty'] as num).toInt() - 1;
              } else {
                items.removeAt(idx);
              }
            }),
          ),
          Text('${i['qty']}', style: const TextStyle(fontWeight: FontWeight.w800)),
          IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => setState(() => i['qty'] = (i['qty'] as num).toInt() + 1)),
        ],
      ),
    );
  }
}

class _ProductPicker extends StatefulWidget {
  const _ProductPicker();

  @override
  State<_ProductPicker> createState() => _ProductPickerState();
}

class _ProductPickerState extends State<_ProductPicker> {
  List<Map<String, dynamic>> list = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    setState(() => loading = true);
    try {
      final r = await apiOf(context).get('admin/orders/products', {'q': q});
      list = ((r['products'] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MediaQuery.of(context).size.height * .8,
    child: Column(
      children: [
        SearchField(hint: context.tr('search_products'), onChanged: _search),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator.adaptive())
              : ListView(
                  children: [
                    for (final p in list)
                      ListTile(
                        leading: NetImage(p['image']?.toString(), size: 44),
                        title: Text(
                          [p['name'], p['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — '),
                          maxLines: (p['variant'] ?? '').toString().isEmpty ? 2 : null,
                          overflow: (p['variant'] ?? '').toString().isEmpty ? TextOverflow.ellipsis : null,
                        ),
                        subtitle: Text(
                          '${p['sku'] ?? ''} · ${isExternal(p) ? '${context.l.isAr ? 'منتج خارجي' : 'External'} · ${availableLabel(((p['stock'] as num?) ?? 0) > 0, context.l.isAr)}' : '${context.tr('stock')}: ${p['stock']}'}',
                        ),
                        trailing: Text(Fmt.money(p['price'] as num?, ar: context.l.isAr)),
                        onTap: () => Navigator.pop(context, p),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}
