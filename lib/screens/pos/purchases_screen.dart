import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../orders_screen.dart';
import 'pos_core.dart';
import 'purchase_browse.dart';
import 'purchase_files.dart';
import 'sales_screen.dart';
import 'scan_screen.dart';

const supplierMethods = {'cash': 'كاش', 'knet': 'كي نت', 'bank': 'تحويل بنكي', 'other': 'أخرى'};

// ───────────────────────── الموردين ─────────────────────────

/// رصيد المورد بكلام واضح: (اللون، العنوان، المبلغ)
(Color, String, String) supplierBalance(dynamic balance) {
  final b = n(balance);
  if (b > 0.0005) return (Brand.red, 'مطلوب منك للمورد', money(b));
  if (b < -0.0005) return (Brand.green, 'مطلوب من المورد لك', money(-b));
  return (Brand.slate, 'خالص', money(0));
}

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> with Loader {
  String q = '';
  Timer? _t;

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'suppliers', {'q': q, 'all': 1});

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الموردين')),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('add_supplier'),
      onPressed: () async {
        if (await editSupplier(context, null) != null) reload();
      },
      icon: const Icon(Icons.add_business_rounded),
      label: const Text('مورد جديد'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: SearchField(
            hint: 'اسم المورد أو الجوال',
            onChanged: (v) {
              q = v;
              reload();
            },
          ),
        ),
        Expanded(
          child: body((d) {
            final list = listOf(d['suppliers']);
            num sum(String k) => list.fold<num>(0, (a, x) => a + n(x[k]));
            final owe = list.fold<num>(0, (a, x) => a + (n(x['balance']) > 0 ? n(x['balance']) : 0));
            final owed = list.fold<num>(0, (a, x) => a + (n(x['balance']) < 0 ? -n(x['balance']) : 0));
            return ListView(
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                StatGrid([
                  StatBox('قيمة المشتريات كاملة', money(sum('purchases')), icon: Icons.shopping_cart_rounded, color: Brand.teal),
                  StatBox('المدفوع للموردين', money(sum('paid')), icon: Icons.payments_rounded, color: Brand.blue),
                  StatBox('مطلوب منك للموردين', money(owe), icon: Icons.schedule_rounded, color: owe > 0 ? Brand.red : Brand.slate),
                  StatBox('مطلوب من الموردين لك', money(owed), icon: Icons.savings_rounded, color: owed > 0 ? Brand.green : Brand.slate),
                ]),
                if (list.isEmpty) const EmptyView(icon: Icons.store_outlined, text: 'لا يوجد موردين'),
                for (final s in list)
                  Card(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: ListTile(
                      key: Key('sup_${s['id']}'),
                      leading: IconBox(Icons.store_rounded, color: s['is_active'] == false ? Colors.grey : Brand.teal),
                      title: Text(s['name'].toString()),
                      subtitle: Text(
                        ['المشتريات ${moneyShort(s['purchases'])}', 'المدفوع ${moneyShort(s['paid'])}', s['phone']].where((e) => e != null && e.toString().isNotEmpty).join(' · '),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: Builder(
                        builder: (_) {
                          final (c, l, a) = supplierBalance(s['balance']);
                          return Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                a,
                                style: TextStyle(color: c, fontWeight: FontWeight.w900),
                              ),
                              Text(l, style: TextStyle(color: c, fontSize: 11)),
                            ],
                          );
                        },
                      ),
                      onTap: () async {
                        await push(context, SupplierScreen(id: n(s['id']).toInt()));
                        reload();
                      },
                    ),
                  ),
              ],
            );
          }),
        ),
      ],
    ),
  );
}

Future<Map<String, dynamic>?> editSupplier(BuildContext context, Map<String, dynamic>? s) async {
  final f = {
    for (final k in ['name', 'contact_name', 'phone', 'email', 'address', 'notes']) k: TextEditingController(text: s?[k]?.toString() ?? ''),
  };
  var active = s?['is_active'] != false;
  final ok = await sheet<bool>(
    context,
    title: s == null ? 'مورد جديد' : 'تعديل المورد',
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Field(f['name']!, 'اسم المورد'),
        Field(f['contact_name']!, 'اسم المسؤول'),
        Field(f['phone']!, 'الجوال', phone: true),
        Field(f['email']!, 'البريد'),
        Field(f['address']!, 'العنوان'),
        Field(f['notes']!, 'ملاحظات', lines: 2),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: const Text('نشط')),
        FilledButton(key: const Key('sup_save'), onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return null;
  final body = {for (final e in f.entries) e.key: e.value.text.trim(), 'is_active': active};
  final r = await Pos.run(context, Pos.post(context, s == null ? 'suppliers' : 'suppliers/${s['id']}', body));
  return r == null ? null : mapOf(r['supplier']);
}

class SupplierScreen extends StatefulWidget {
  const SupplierScreen({super.key, required this.id});

  final int id;

  @override
  State<SupplierScreen> createState() => _SupplierScreenState();
}

class _SupplierScreenState extends State<SupplierScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'suppliers/${widget.id}');

  Map<String, dynamic> get s => mapOf(data?['supplier']);

  @override
  Widget build(BuildContext context) {
    final owner = context.watch<Session>().role == 'owner';
    return Scaffold(
      appBar: AppBar(
        title: Text(s['name']?.toString() ?? 'المورد'),
        actions: [
          if (data != null)
            IconButton(
              onPressed: () async {
                if (await editSupplier(context, s) != null) reload();
              },
              icon: const Icon(Icons.edit_rounded),
            ),
        ],
      ),
      body: body((d) {
        final st = listOf(d['statement']);
        final open = listOf(d['open_purchases']);
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 40),
          children: [
            Builder(
              builder: (_) {
                final (c, l, a) = supplierBalance(s['balance']);
                return StatGrid([
                  StatBox('قيمة المشتريات كاملة', money(s['purchases']), icon: Icons.shopping_cart_rounded, color: Brand.teal),
                  StatBox('المدفوع للمورد', money(s['paid']), icon: Icons.payments_rounded, color: Brand.blue),
                  StatBox(l, a, icon: Icons.account_balance_wallet_rounded, color: c),
                ]);
              },
            ),
            if ((s['phone'] ?? '').toString().isNotEmpty || (s['contact_name'] ?? '').toString().isNotEmpty)
              SectionCard(
                child: Column(
                  children: [
                    if ((s['contact_name'] ?? '').toString().isNotEmpty) KV('المسؤول', s['contact_name'].toString()),
                    if ((s['phone'] ?? '').toString().isNotEmpty) KV('الجوال', s['phone'].toString()),
                    if ((s['address'] ?? '').toString().isNotEmpty) KV('العنوان', s['address'].toString()),
                    if ((s['notes'] ?? '').toString().isNotEmpty) KV('ملاحظات', s['notes'].toString()),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(key: const Key('sup_pay'), onPressed: () => _pay(open), icon: const Icon(Icons.payments_rounded), label: const Text('تسجيل دفعة')),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await push(context, PurchaseEditor(supplierId: widget.id));
                      reload();
                    },
                    icon: const Icon(Icons.add_shopping_cart_rounded),
                    label: const Text('فاتورة شراء'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => push(context, PurchasesScreen(supplierId: widget.id)),
                    icon: const Icon(Icons.receipt_long_rounded),
                    label: const Text('فواتيره'),
                  ),
                ],
              ),
            ),
            if (open.isNotEmpty)
              SectionCard(
                title: 'فواتير غير مدفوعة',
                icon: Icons.pending_actions_rounded,
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Column(
                  children: [
                    for (final p in open)
                      Line(
                        '${p['number']}${(p['supplier_ref'] ?? '').toString().isNotEmpty ? ' (${p['supplier_ref']})' : ''}',
                        sub: 'الإجمالي ${moneyShort(p['total'])}${p['due_date'] != null ? ' · الاستحقاق ${p['due_date']}' : ''}',
                        amount: money(p['remaining']),
                        amountColor: Brand.red,
                        onTap: () => push(context, PurchaseScreen(id: n(p['id']).toInt())),
                      ),
                  ],
                ),
              ),
            SectionCard(
              title: 'كشف الحساب',
              icon: Icons.description_outlined,
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: st.isEmpty
                  ? const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد حركات'))
                  : Column(
                      children: [
                        for (final r in st)
                          Line(
                            r['title'].toString(),
                            sub: '${Fmt.date(r['date'], time: false)} · الباقي للمورد ${moneyShort(r['balance'])}',
                            amount: n(r['debit']) > 0 ? '+${moneyShort(r['debit'])}' : '-${moneyShort(r['credit'])}',
                            amountColor: n(r['debit']) > 0 ? Brand.red : Brand.green,
                            onTap: r['kind'] == 'purchase'
                                ? () => push(context, PurchaseScreen(id: n(r['id']).toInt()))
                                : (owner && r['kind'] == 'payment' ? () => _deletePayment(n(r['id']).toInt()) : null),
                          ),
                      ],
                    ),
            ),
          ],
        );
      }),
    );
  }

  Future<void> _deletePayment(int id) async {
    if (!await confirm(context, 'حذف هذه الدفعة؟', ok: 'حذف', danger: true) || !mounted) return;
    if (await Pos.run(context, Pos.delete(context, 'payments/$id')) != null) reload();
  }

  Future<void> _pay(List<Map<String, dynamic>> open) async {
    final amount = TextEditingController(text: n(s['balance']) > 0 ? moneyShort(s['balance']).replaceAll(',', '') : '');
    final note = TextEditingController();
    var method = 'cash';
    var date = today();
    int? purchase;
    final ok = await sheet<bool>(
      context,
      title: 'دفعة للمورد',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Choice<String>(options: [for (final e in supplierMethods.entries) (e.key, e.value, null)], value: method, onChanged: (v) => set(() => method = v)),
          const SizedBox(height: 12),
          Field(amount, 'المبلغ', number: true),
          if (open.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<int?>(
                initialValue: purchase,
                decoration: const InputDecoration(labelText: 'عن فاتورة (اختياري)'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('دفعة عامة')),
                  for (final p in open) DropdownMenuItem(value: n(p['id']).toInt(), child: Text('${p['number']} · باقي ${moneyShort(p['remaining'])}')),
                ],
                onChanged: (v) => set(() {
                  purchase = v;
                  final p = open.where((x) => n(x['id']).toInt() == v).firstOrNull;
                  if (p != null) amount.text = moneyShort(p['remaining']).replaceAll(',', '');
                }),
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_rounded),
            title: Text('تاريخ الدفع: $date'),
            onTap: () async {
              final d = await pickDate(c, date);
              if (d != null) set(() => date = d);
            },
          ),
          Field(note, 'ملاحظة'),
          FilledButton(key: const Key('sup_pay_ok'), onPressed: () => Navigator.pop(c, true), child: const Text('حفظ الدفعة')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await Pos.run(
      context,
      Pos.post(context, 'suppliers/${widget.id}/payments', {
        'amount': dbl(amount.text) ?? 0,
        'method': method,
        'paid_on': date,
        'purchase_id': ?purchase,
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
      }),
    );
    if (r != null) reload();
  }
}

// ───────────────────────── فواتير الشراء ─────────────────────────

const purchaseStatuses = {'draft': 'مسودة', 'ordered': 'أمر شراء · قادمة', 'received': 'مستلمة', 'cancelled': 'ملغاة'};

Color purchaseColor(String? s) => switch (s) {
  'received' => Brand.green,
  'ordered' => Brand.blue,
  'cancelled' => Brand.red,
  _ => Brand.amber,
};

class PurchasesScreen extends StatefulWidget {
  const PurchasesScreen({super.key, this.supplierId});

  final int? supplierId;

  @override
  State<PurchasesScreen> createState() => _PurchasesScreenState();
}

class _PurchasesScreenState extends State<PurchasesScreen> {
  String status = '', q = '';
  final selected = <int>{}; // تحديد متعدد للحذف النهائي (المالك)

  void _toggle(int id) => setState(() => selected.contains(id) ? selected.remove(id) : selected.add(id));

  Future<void> _bulkDelete() async {
    final ids = selected.toList();
    if (!await confirm(context, 'حذف ${ids.length} فاتورة شراء نهائياً؟\nترجع الكميات والتكلفة وتنحذف دفعات المورد.', ok: 'حذف نهائي', danger: true) || !mounted) return;
    final r = await Pos.run(context, Pos.post(context, 'purchases/bulk-delete', {'ids': ids}));
    if (r == null || !mounted) return;
    toast(r['message']?.toString() ?? 'تم الحذف');
    setState(selected.clear);
    ctl.refresh();
  }

  late final ctl = PagedController((page) => Pos.get(context, 'purchases', {'status': status, 'q': q, 'supplier': widget.supplierId, 'page': page}), key: 'purchases');

  @override
  void initState() {
    super.initState();
    ctl.refresh();
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(selected.isEmpty ? 'فواتير الشراء' : '${selected.length} محددة'),
      actions: [
        if (selected.isNotEmpty) IconButton(tooltip: 'إلغاء التحديد', onPressed: () => setState(selected.clear), icon: const Icon(Icons.close_rounded)),
        if (context.watch<Session>().role == 'owner')
          IconButton(
            key: const Key('pu_select_all'),
            tooltip: 'تحديد الكل',
            onPressed: () => setState(() {
              if (selected.length == ctl.items.length) {
                selected.clear();
              } else {
                selected.addAll(ctl.items.map((p) => n(p['id']).toInt()));
              }
            }),
            icon: const Icon(Icons.select_all_rounded),
          ),
        if (selected.isNotEmpty)
          IconButton(
            key: const Key('pu_bulk_delete'),
            tooltip: 'حذف نهائي',
            onPressed: _bulkDelete,
            icon: const Icon(Icons.delete_forever_rounded, color: Brand.red),
          ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('new_purchase'),
      onPressed: () async {
        await push(context, PurchaseEditor(supplierId: widget.supplierId));
        ctl.refresh();
      },
      icon: const Icon(Icons.add_shopping_cart_rounded),
      label: const Text('فاتورة شراء'),
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SearchField(
            hint: 'رقم الفاتورة، المورد، المنتج أو IMEI',
            onScan: () => scanCode(context, title: 'امسح IMEI / السيريال'),
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
        ),
        FilterChips(
          options: [('', 'الكل', null), for (final e in purchaseStatuses.entries) (e.key, e.value, null)],
          value: status,
          onChanged: (v) {
            setState(() => status = v);
            ctl.refresh();
          },
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            emptyIcon: Icons.shopping_cart_outlined,
            itemBuilder: (context, p) => Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              color: selected.contains(n(p['id']).toInt()) ? Brand.teal.withValues(alpha: .1) : null,
              child: ListTile(
                key: Key('pu_${p['id']}'),
                onLongPress: context.read<Session>().role == 'owner' ? () => _toggle(n(p['id']).toInt()) : null,
                leading: selected.isNotEmpty
                    ? Checkbox(value: selected.contains(n(p['id']).toInt()), onChanged: (_) => _toggle(n(p['id']).toInt()))
                    : IconBox(Icons.receipt_rounded, color: purchaseColor(p['status']?.toString())),
                title: Text('${p['number']} · ${p['supplier'] ?? 'بدون مورد'}'),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['status_label'] ?? purchaseStatuses[p['status']] ?? ''} · ${p['units']} قطعة · ${Fmt.date(p['purchase_date'] ?? p['created_at'], time: false)}'),
                    // نتائج البحث داخل الفاتورة: IMEI مطابق أو منتج مطابق
                    for (final h in listOf(p['hits']))
                      Container(
                        margin: const EdgeInsets.only(top: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .14), borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          h['serial'] != null ? '🔎 IMEI ${h['serial']} — ${h['name']}' : '🔎 ${h['name']} × ${h['qty']}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
                trailing: Text(money(p['total']), style: const TextStyle(fontWeight: FontWeight.w800)),
                onTap: () async {
                  if (selected.isNotEmpty) return _toggle(n(p['id']).toInt());
                  await push(context, PurchaseScreen(id: n(p['id']).toInt()));
                  ctl.refresh();
                },
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class PurchaseScreen extends StatefulWidget {
  const PurchaseScreen({super.key, required this.id});

  final int id;

  @override
  State<PurchaseScreen> createState() => _PurchaseScreenState();
}

class _PurchaseScreenState extends State<PurchaseScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'purchases/${widget.id}');

  Map<String, dynamic> get p => mapOf(data?['purchase']);

  void _apply(Map<String, dynamic>? r) {
    if (r == null) return;
    if (r['purchase'] is Map) {
      setState(() => data = {'purchase': r['purchase']});
    } else {
      reload();
    }
    final waiting = listOf(r['waiting']);
    if (waiting.isNotEmpty && mounted) {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('طلبات تنتظر هذه البضاعة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final w in waiting)
                ListTile(
                  title: Text('${w['number']} · ${w['customer'] ?? ''}'),
                  subtitle: Text(w['items']?.toString() ?? ''),
                  trailing: (w['phone'] ?? '').toString().isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.chat_rounded, color: Brand.green),
                          onPressed: () => Pos.open('https://wa.me/${w['phone']}'),
                        ),
                ),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('حسناً'))],
        ),
      );
    }
  }

  /// IMEI/السيريال في الفاتورة وحالته: مباع ← فاتورة البيع (ضغطة تفتحها) / في المخزون (بعد الاستلام)
  Widget _serialRow(String sn, Object? sale, String? st) {
    final id = sale is Map ? (sale['id'] as num?)?.toInt() : null;
    final c = id != null ? Brand.red : (st == 'received' ? Brand.teal : Colors.grey);
    // مباع في المحل ← {id, number}، أو في طلب أونلاين ← {order: true, id, number}
    final order = sale is Map && sale['order'] == true;
    final no = sale is Map ? sale['number'] : null;
    final label = id != null ? (order ? 'مباع ← طلب #$no' : 'مباع ← فاتورة #$no') : (st == 'received' ? 'في المخزون' : 'لم يُستلم');
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'IMEI: $sn',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          InkWell(
            key: Key('pu_sn_$sn'),
            onTap: id == null ? null : () => push(context, order ? OrderDetailScreen(orderId: id) : SaleDetailScreen(id: id)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(6)),
              child: Text(
                label,
                style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = p['status']?.toString();
    final editable = st == 'draft' || st == 'ordered';
    return Scaffold(
      appBar: AppBar(
        title: Text(p['number']?.toString() ?? 'فاتورة شراء'),
        actions: [
          if (data != null)
            PopupMenuButton<String>(
              key: const Key('pu_menu'),
              onSelected: (v) => switch (v) {
                'edit' => _edit(),
                'order' => _order(),
                'pdf' => Pos.pdf(context, 'purchases/${widget.id}/pdf', '${p['number']}.pdf'),
                'wa' => _whatsapp(),
                'cancel' => _cancel(),
                'delete' => _delete(),
                'purge' => _purge(),
                _ => null,
              },
              itemBuilder: (_) => [
                if (editable) const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                if (editable) const PopupMenuItem(value: 'order', child: Text('تحويل لأمر شراء (للمورد)')),
                const PopupMenuItem(value: 'pdf', child: Text('أمر الشراء PDF')),
                if (p['share_url'] != null && (p['supplier_phone'] ?? '').toString().isNotEmpty) const PopupMenuItem(value: 'wa', child: Text('إرسال للمورد واتساب')),
                if (st != 'cancelled') const PopupMenuItem(value: 'cancel', child: Text('إلغاء الفاتورة')),
                if (st == 'draft')
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('حذف المسودة', style: TextStyle(color: Brand.red)),
                  ),
                if (st != 'draft' && context.read<Session>().role == 'owner')
                  const PopupMenuItem(
                    value: 'purge',
                    child: Text('حذف نهائي', style: TextStyle(color: Brand.red)),
                  ),
              ],
            ),
        ],
      ),
      body: body((d) {
        final items = listOf(p['items']);
        final extras = listOf(p['extras']);
        final pays = listOf(p['payments']);
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 40),
          children: [
            SectionCard(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(money(p['total']), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                      ),
                      StatusChip(st ?? '', label: p['status_label']?.toString() ?? purchaseStatuses[st] ?? '', color: purchaseColor(st)),
                    ],
                  ),
                  KV('المورد', p['supplier']?.toString() ?? '—'),
                  if ((p['supplier_ref'] ?? '').toString().isNotEmpty) KV('رقم فاتورة المورد', p['supplier_ref'].toString()),
                  KV('تاريخ الشراء', Fmt.date(p['purchase_date'], time: false)),
                  if (p['due_date'] != null) KV('موعد السداد', Fmt.date(p['due_date'], time: false)),
                  if (p['expected_at'] != null) KV('الوصول المتوقع', Fmt.date(p['expected_at'], time: false)),
                  if (p['received_at'] != null) KV('تاريخ الاستلام', Fmt.date(p['received_at'])),
                  KV('المدفوع', money(p['paid_linked'])),
                  if ((p['notes'] ?? '').toString().isNotEmpty) KV('ملاحظات', p['notes'].toString()),
                ],
              ),
            ),
            if (editable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: FilledButton.icon(
                  key: const Key('pu_receive'),
                  style: FilledButton.styleFrom(backgroundColor: Brand.green, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50)),
                  onPressed: _receive,
                  icon: const Icon(Icons.inventory_rounded),
                  label: const Text('استلام البضاعة وإضافتها للمخزون'),
                ),
              ),
            SectionCard(
              title: 'المنتجات (${p['units'] ?? 0} قطعة)',
              icon: Icons.inventory_2_rounded,
              child: Column(
                children: [
                  for (final i in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NetImage(i['image']?.toString(), size: 50),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(i['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text(
                                  '${i['qty']} × ${money(i['unit_cost'])}${n(i['landed_cost']) != n(i['unit_cost']) ? ' · التكلفة الفعلية ${moneyShort(i['landed_cost'])}' : ''}',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                if (i['price'] != null) Text('سعر البيع ${money(i['price'])} · المخزون ${i['stock'] ?? '—'}', style: const TextStyle(fontSize: 12)),
                                if ((i['barcode'] ?? '').toString().isNotEmpty) Text('باركود ${i['barcode']}', style: const TextStyle(fontSize: 11.5)),
                                for (final sn in (i['serials'] is List ? i['serials'] as List : const [])) _serialRow(sn.toString(), mapOf(i['serial_sales'])[sn.toString()], st),
                              ],
                            ),
                          ),
                          Text(money(i['line_total']), style: const TextStyle(fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            SectionCard(
              child: Column(
                children: [
                  KV('مجموع المنتجات', money(p['subtotal'])),
                  for (final e in extras) KV(e['label'].toString(), money(e['amount'])),
                  if (n(p['discount']) > 0) KV('الخصم', '- ${money(p['discount'])}', valueColor: Brand.green),
                  KV('الإجمالي', money(p['total']), bold: true),
                ],
              ),
            ),
            if (pays.isNotEmpty)
              SectionCard(
                title: 'الدفعات',
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                child: Column(
                  children: [for (final x in pays) Line(x['method_label']?.toString() ?? '', sub: '${x['paid_on'] ?? ''} ${x['note'] ?? ''}', amount: money(x['amount']))],
                ),
              ),
            PurchaseAttachments(files: listOf(p['attachments']), onChanged: _saveFiles),
          ],
        );
      }),
    );
  }

  Future<bool> _saveFiles(List<Map<String, dynamic>> l) async {
    final r = await Pos.run(context, Pos.post(context, 'purchases/${widget.id}/files', {'attachments': attachmentsBody(l)}));
    if (r == null || !mounted) return false;
    setState(
      () => data = {
        ...?data,
        'purchase': {...p, 'attachments': r['attachments'] ?? l},
      },
    );
    return true;
  }

  Future<void> _edit() async {
    await push(context, PurchaseEditor(purchase: p));
    reload();
  }

  Future<void> _order() async {
    final date = await pickDate(context, p['expected_at']?.toString());
    if (!mounted) return;
    _apply(await Pos.run(context, Pos.post(context, 'purchases/${widget.id}/order', {'expected_at': ?date})));
  }

  Future<void> _whatsapp() async {
    final phone = (p['supplier_phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final full = phone.length == 8 ? '965$phone' : phone;
    final text = Uri.encodeComponent('أمر شراء ${p['number']}\n${p['share_url']}');
    await Pos.open('https://wa.me/$full?text=$text');
  }

  Future<void> _cancel() async {
    final msg = p['status'] == 'received' ? 'إلغاء الفاتورة المستلمة؟ سترجع كمياتها من المخزون.' : 'إلغاء الفاتورة؟';
    if (!await confirm(context, msg, ok: 'إلغاء الفاتورة', danger: true) || !mounted) return;
    _apply(await Pos.run(context, Pos.post(context, 'purchases/${widget.id}/cancel', {})));
  }

  /// حذف نهائي بأي حالة (المالك): يرجع المخزون والتكلفة ويحذف دفعات المورد
  Future<void> _purge() async {
    if (!await confirm(context, 'حذف فاتورة الشراء نهائياً؟\nترجع الكميات والتكلفة وتنحذف دفعات المورد. لا يمكن التراجع.', ok: 'حذف نهائي', danger: true) || !mounted) return;
    if (await Pos.run(context, Pos.post(context, 'purchases/${widget.id}/purge', {})) != null && mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'حذف المسودة نهائياً؟', ok: 'حذف', danger: true) || !mounted) return;
    if (await Pos.run(context, Pos.delete(context, 'purchases/${widget.id}')) != null && mounted) Navigator.pop(context);
  }

  /// الاستلام: دفعة اختيارية + الأرقام التسلسلية لكل سطر
  Future<void> _receive() async {
    final items = listOf(p['items']);
    final serials = {for (final i in items) n(i['id']).toInt(): TextEditingController(text: (i['serials'] is List ? (i['serials'] as List).join('\n') : ''))};
    final pay = TextEditingController();
    var method = 'cash';
    final ok = await sheet<bool>(
      context,
      title: 'استلام البضاعة',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('تُضاف الكميات للمخزون وتتحدث تكلفة المنتجات.'),
          const SizedBox(height: 12),
          for (final i in items)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('${i['name']} × ${i['qty']}', style: const TextStyle(fontSize: 14)),
              children: [Field(serials[n(i['id']).toInt()]!, 'IMEI / الأرقام التسلسلية (رقم في كل سطر)', lines: 3, hint: i['track_serial'] == true ? 'مطلوب رقم لكل قطعة' : 'اختياري')],
            ),
          const Divider(),
          Field(pay, 'دفعة للمورد الآن (اختياري)', number: true),
          Choice<String>(options: [for (final e in supplierMethods.entries) (e.key, e.value, null)], value: method, onChanged: (v) => set(() => method = v)),
          const SizedBox(height: 14),
          FilledButton(key: const Key('receive_ok'), onPressed: () => Navigator.pop(c, true), child: const Text('استلام')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final lines = [
      for (final i in items) {'id': n(i['id']).toInt(), 'serials': serials[n(i['id']).toInt()]!.text.split(RegExp(r'[\n,]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList()},
    ];
    final amount = dbl(pay.text) ?? 0;
    _apply(await Pos.run(context, Pos.post(context, 'purchases/${widget.id}/receive', {'lines': lines, if (amount > 0) 'pay_amount': amount, if (amount > 0) 'pay_method': method})));
  }
}

/// سطر في محرر فاتورة الشراء
class _PLine {
  _PLine(this.p, {int qty = 1, double? cost, double? price, List<String>? serials})
    : serials = serials ?? [],
      qty = TextEditingController(text: '$qty'),
      cost = TextEditingController(text: cost == null ? '' : _s(cost)),
      price = TextEditingController(text: price == null ? '' : _s(price));

  final Map<String, dynamic> p;
  final TextEditingController qty, cost, price;

  /// IMEI / السيريال لكل قطعة (اختياري، العدد ≤ الكمية)
  List<String> serials;

  static String _s(double v) => v.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');

  int get q => int.tryParse(qty.text.trim()) ?? 0;
  double get c => dbl(cost.text) ?? 0;
  double? get pr => dbl(price.text);
  double get total => q * c;
  double? get sell => pr ?? (p['price_now'] == null ? null : n(p['price_now']).toDouble());
  double? get margin => sell == null || sell! <= 0 ? null : (sell! - c) / sell! * 100;
}

/// فاتورة شراء جديدة/تعديل: بطاقات المنتجات بالصور، بحث مباشر، الكمية ±، التكلفة، سعر البيع الجديد، الهامش، الربح المتوقع
class PurchaseEditor extends StatefulWidget {
  const PurchaseEditor({super.key, this.purchase, this.supplierId});

  final Map<String, dynamic>? purchase;
  final int? supplierId;

  @override
  State<PurchaseEditor> createState() => _PurchaseEditorState();
}

/// للاختبارات: بديل ماسح الكاميرا
@visibleForTesting
Future<String?> Function(BuildContext context)? skuScanner;

class _PurchaseEditorState extends State<PurchaseEditor> {
  List<Map<String, dynamic>> suppliers = [];
  int? supplier;
  final ref = TextEditingController();
  final notes = TextEditingController();
  final discount = TextEditingController();
  String date = today();
  String? due;
  final lines = <_PLine>[];
  final extras = <(TextEditingController, TextEditingController)>[];
  final search = TextEditingController();
  List<Map<String, dynamic>> results = [];
  Timer? _t;
  bool busy = false;
  List<Map<String, dynamic>> files = [];
  bool filesChanged = false;

  @override
  void initState() {
    super.initState();
    final p = widget.purchase;
    files = listOf(p?['attachments']);
    supplier = p == null ? widget.supplierId : (p['supplier_id'] == null ? null : n(p['supplier_id']).toInt());
    if (p != null) {
      ref.text = p['supplier_ref']?.toString() ?? '';
      notes.text = p['notes']?.toString() ?? '';
      if (n(p['discount']) > 0) discount.text = '${p['discount']}';
      date = p['purchase_date']?.toString() ?? today();
      due = p['due_date']?.toString();
      for (final i in listOf(p['items'])) {
        lines.add(
          _PLine(
            {...i, 'price_now': i['price']},
            qty: n(i['qty']).toInt(),
            cost: n(i['unit_cost']).toDouble(),
            price: i['price'] == null ? null : n(i['price']).toDouble(),
            serials: [for (final x in (i['serials'] is List ? i['serials'] as List : const [])) x.toString()],
          ),
        );
      }
      for (final e in listOf(p['extras'])) {
        extras.add((TextEditingController(text: e['label'].toString()), TextEditingController(text: '${e['amount']}')));
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final s = await _loadSuppliers();
      if (mounted) setState(() => suppliers = s);
    });
  }

  Future<List<Map<String, dynamic>>> _loadSuppliers() async {
    try {
      return listOf((await Pos.get(context, 'suppliers'))['suppliers']);
    } on ApiException catch (_) {
      return [];
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _search(String v) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 300), () async {
      if (v.trim().isEmpty) {
        setState(() => results = []);
        return;
      }
      try {
        final r = await Pos.get(context, 'sell/products', {'q': v.trim(), 'per': 20});
        if (mounted) setState(() => results = listOf(r['products']));
      } on ApiException catch (e) {
        toast(e.message, error: true);
      }
    });
  }

  void _add(Map<String, dynamic> p) {
    final ex = lines.where((l) => l.p['variant_id'] == p['variant_id']).firstOrNull;
    setState(() {
      if (ex != null) {
        ex.qty.text = '${ex.q + 1}';
      } else {
        lines.insert(0, _PLine({...p, 'price_now': p['price']}, cost: p['cost'] == null ? null : n(p['cost']).toDouble()));
      }
      results = [];
      search.clear();
    });
  }

  Future<void> _browse() async {
    final picked = await Navigator.of(context).push<List<Map<String, dynamic>>>(MaterialPageRoute(builder: (_) => PurchaseProductPicker(added: {for (final l in lines) l.p['variant_id']})));
    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() {
      for (final p in picked.reversed) {
        if (lines.any((l) => l.p['variant_id'] == p['variant_id'])) continue;
        lines.insert(0, _PLine({...p, 'price_now': p['price']}, cost: p['cost'] == null ? null : n(p['cost']).toDouble()));
      }
    });
    toast('أُضيف ${picked.length} منتج — عدّل الكميات والتكلفة.');
  }

  double get subtotal => lines.fold(0.0, (a, l) => a + l.total);
  double get extrasTotal => extras.fold(0.0, (a, e) => a + (dbl(e.$2.text) ?? 0));
  double get total => subtotal + extrasTotal - (dbl(discount.text) ?? 0);
  double get expectedProfit => lines.fold(0.0, (a, l) => a + (l.sell == null ? 0 : (l.sell! - l.c) * l.q));

  Future<void> _save({bool receive = false}) async {
    if (lines.isEmpty) {
      toast('أضف منتجاً واحداً على الأقل.', error: true);
      return;
    }
    setState(() => busy = true);
    final body = {
      'supplier_id': supplier,
      'supplier_ref': ref.text.trim(),
      'purchase_date': date,
      'due_date': due,
      'notes': notes.text.trim(),
      'discount': dbl(discount.text) ?? 0,
      'extras': [
        for (final e in extras)
          if (e.$1.text.trim().isNotEmpty) {'label': e.$1.text.trim(), 'amount': dbl(e.$2.text) ?? 0},
      ],
      'items': [
        for (final l in lines) {'product_id': l.p['product_id'], 'variant_id': l.p['variant_id'], 'qty': l.q, 'unit_cost': l.c, 'price': ?l.pr, if (l.serials.isNotEmpty) 'serials': l.serials},
      ],
      if (receive) 'receive': true,
    };
    final id = widget.purchase?['id'];
    final r = await Pos.run(context, Pos.post(context, id == null ? 'purchases' : 'purchases/$id', body));
    if (!mounted) return;
    setState(() => busy = false);
    if (r == null) return;
    final pid = mapOf(r['purchase'])['id'] ?? id;
    if (filesChanged && pid != null) {
      final fr = await Pos.run(context, Pos.post(context, 'purchases/$pid/files', {'attachments': attachmentsBody(files)}));
      if (!mounted) return;
      if (fr == null) toast('حُفظت الفاتورة لكن لم تُحفظ المرفقات، أضفها من صفحة الفاتورة.', error: true);
    }
    if (id == null && pid != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => PurchaseScreen(id: n(pid).toInt())));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.purchase == null ? 'فاتورة شراء جديدة' : 'تعديل ${widget.purchase!['number']}')),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          DropdownButtonFormField<int?>(
            key: ValueKey('sup_dd_${suppliers.length}'),
            initialValue: suppliers.any((s) => n(s['id']).toInt() == supplier) ? supplier : null,
            decoration: const InputDecoration(labelText: 'المورد', prefixIcon: Icon(Icons.store_rounded)),
            items: [
              const DropdownMenuItem(value: null, child: Text('بدون مورد')),
              for (final s in suppliers) DropdownMenuItem(value: n(s['id']).toInt(), child: Text(s['name'].toString())),
            ],
            onChanged: (v) => setState(() => supplier = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: Field(ref, 'رقم فاتورة المورد')),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final d = await pickDate(context, date);
                      if (d != null) setState(() => date = d);
                    },
                    icon: const Icon(Icons.event_rounded),
                    label: Text(date),
                  ),
                ),
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await pickDate(context, due);
              setState(() => due = d);
            },
            icon: const Icon(Icons.event_available_rounded),
            label: Text(due == null ? 'موعد السداد (اختياري)' : 'موعد السداد: $due'),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pu_search'),
            controller: search,
            onChanged: _search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'ابحث عن منتج لإضافته (الاسم أو الباركود)'),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(key: const Key('pu_browse'), onPressed: _browse, icon: const Icon(Icons.grid_view_rounded), label: const Text('تصفّح كل المنتجات (حسب العلامة أو القسم)')),
          ),
          for (final p in results)
            ListTile(
              key: Key('pu_res_${p['variant_id']}'),
              leading: NetImage(p['image']?.toString(), size: 40),
              title: Text([p['name'], p['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — ')),
              subtitle: Text('المخزون ${p['stock']} · ${money(p['price'])}${p['cost'] != null ? ' · التكلفة ${moneyShort(p['cost'])}' : ''}'),
              trailing: const Icon(Icons.add_circle_rounded, color: Brand.teal),
              onTap: () => _add(p),
            ),
          const SizedBox(height: 12),
          if (lines.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                border: Border.all(color: cs.outlineVariant),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text('ابحث أو تصفّح المنتجات وأضفها للفاتورة', textAlign: TextAlign.center),
            ),
          for (final l in lines) _lineCard(l),
          const SizedBox(height: 8),
          Text('مصاريف إضافية (شحن، جمارك…) تُوزّع على التكلفة', style: TextStyle(color: cs.outline)),
          for (final e in extras)
            Row(
              children: [
                Expanded(flex: 3, child: Field(e.$1, 'البند')),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: Field(e.$2, 'المبلغ', number: true, onChanged: (_) => setState(() {}))),
                IconButton(onPressed: () => setState(() => extras.remove(e)), icon: const Icon(Icons.close_rounded)),
              ],
            ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => extras.add((TextEditingController(text: extras.isEmpty ? 'شحن' : ''), TextEditingController()))),
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة مصروف'),
            ),
          ),
          Field(discount, 'خصم المورد', number: true, onChanged: (_) => setState(() {})),
          Field(notes, 'ملاحظات', lines: 2),
          PurchaseAttachments(
            files: files,
            onChanged: (l) async {
              setState(() {
                files = l;
                filesChanged = true;
              });
              return true;
            },
          ),
          Card(
            color: Brand.teal.withValues(alpha: .08),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  KV('عدد القطع', '${lines.fold(0, (a, l) => a + l.q)}'),
                  KV('مجموع المنتجات', money(subtotal)),
                  if (extrasTotal > 0) KV('المصاريف', money(extrasTotal)),
                  KV('الإجمالي', money(total), bold: true),
                  KV('الربح المتوقع عند البيع', money(expectedProfit), valueColor: Brand.green, bold: true),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(key: const Key('pu_save'), onPressed: busy ? null : () => _save(), child: const Text('حفظ كمسودة')),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  key: const Key('pu_save_receive'),
                  style: FilledButton.styleFrom(backgroundColor: Brand.green, foregroundColor: Colors.white),
                  onPressed: busy ? null : () => _save(receive: true),
                  child: const Text('حفظ واستلام'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lineCard(_PLine l) {
    final m = l.margin;
    final mc = m == null ? Colors.grey : (m < 10 ? Brand.red : (m < 25 ? Brand.amber : Brand.green));
    final cs = Theme.of(context).colorScheme;
    final vid = l.p['variant_id'];
    final sku = (l.p['sku'] ?? '').toString();
    InputDecoration dec(String label) => InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      labelStyle: const TextStyle(fontSize: 12),
      floatingLabelStyle: const TextStyle(fontSize: 12),
    );
    Widget step(IconData icon, VoidCallback onTap, {Key? key}) => InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: 30, height: 34, child: Icon(icon, size: 18, color: Brand.teal)),
    );
    return Card(
      key: Key('pl_$vid'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NetImage(l.p['image']?.toString(), size: 40),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [l.p['name'], l.p['variant']].where((e) => e != null && e.toString().isNotEmpty).join(' — '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.3),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text('المخزون ${l.p['stock'] ?? '—'} · ${moneyShort(l.p['price_now'])}', style: TextStyle(fontSize: 11, color: cs.outline)),
                          InkWell(
                            key: Key('pl_sku_$vid'),
                            onTap: () => _editSku(l),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    sku.isEmpty ? '+ SKU' : 'SKU: $sku',
                                    style: const TextStyle(fontSize: 11, color: Brand.teal, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(width: 3),
                                  const Icon(Icons.edit_rounded, size: 11, color: Brand.teal),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            key: Key('pl_imei_$vid'),
                            onTap: () => _editSerials(l),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(color: Brand.purple.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
                              child: Text(
                                l.serials.isEmpty ? '+ IMEI' : 'IMEI ${l.serials.length}/${l.q}',
                                style: const TextStyle(fontSize: 11, color: Brand.purple, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  tooltip: 'حذف',
                  onPressed: () => setState(() => lines.remove(l)),
                  icon: const Icon(Icons.close_rounded, color: Brand.red),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: cs.outlineVariant),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      step(Icons.remove_rounded, () => setState(() => l.qty.text = '${(l.q - 1).clamp(1, 1000000)}')),
                      SizedBox(
                        width: 38,
                        child: TextField(
                          key: Key('pl_qty_$vid'),
                          controller: l.qty,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: numInput,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            isDense: true,
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      step(Icons.add_rounded, () => setState(() => l.qty.text = '${l.q + 1}'), key: Key('pl_plus_$vid')),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: Key('pl_cost_$vid'),
                    controller: l.cost,
                    style: const TextStyle(fontSize: 14),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numInput,
                    onChanged: (_) => setState(() {}),
                    decoration: dec('سعر الشراء'),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: l.price,
                    style: const TextStyle(fontSize: 14),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: numInput,
                    onChanged: (_) => setState(() {}),
                    decoration: dec('سعر البيع'),
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text('الإجمالي ${money(l.total)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
                if (m != null)
                  Container(
                    margin: const EdgeInsetsDirectional.only(end: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: mc.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      'هامش ${m.toStringAsFixed(1)}%',
                      style: TextStyle(color: mc, fontWeight: FontWeight.w800, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// IMEI / السيريال لكل قطعة: سطر لكل رقم + مسح بالكاميرا (يُضاف سطر). العدد لا يزيد عن الكمية.
  Future<void> _editSerials(_PLine l) async {
    final c = TextEditingController(text: l.serials.join('\n'));
    List<String> parse() => c.text.split(RegExp(r'[\n,،]+')).map((e) => NumInput.norm(e.trim())).where((e) => e.isNotEmpty).toSet().toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final list = parse();
          final over = list.length > l.q;
          return AlertDialog(
            title: Text('IMEI / السيريال — ${l.p['name']}', style: const TextStyle(fontSize: 16)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('imei_field'),
                  controller: c,
                  minLines: 3,
                  maxLines: 8,
                  autofocus: true,
                  textDirection: TextDirection.ltr,
                  onChanged: (_) => set(() {}),
                  decoration: InputDecoration(hintText: 'رقم في كل سطر', helperText: '${list.length} من ${l.q} قطعة', errorText: over ? 'عدد الأرقام أكبر من الكمية (${l.q})' : null),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('imei_scan'),
                  onPressed: () async {
                    final code = await (skuScanner ?? (cx) => scanCode(cx, title: 'امسح IMEI / السيريال'))(ctx);
                    if (code == null || code.trim().isEmpty) return;
                    final cur = parse();
                    if (cur.contains(code.trim())) {
                      toast('الرقم موجود مسبقاً.', error: true);
                      return;
                    }
                    set(() => c.text = [...cur, code.trim()].join('\n'));
                  },
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('مسح بالكاميرا'),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
              FilledButton(key: const Key('imei_save'), onPressed: over ? null : () => Navigator.pop(ctx, true), child: const Text('حفظ')),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) setState(() => l.serials = parse());
  }

  /// تعديل/إضافة SKU للمنتج ← PATCH admin/products/{id}/quick (بالسعر والكمية الحالية من GET admin/products/{id})
  Future<void> _editSku(_PLine l) async {
    if ((l.p['variant'] ?? '').toString().isNotEmpty) {
      toast('هذا منتج بخيارات: عدّل SKU من صفحة المنتج.', error: true);
      return;
    }
    final ctl = TextEditingController(text: (l.p['sku'] ?? '').toString());
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('SKU المنتج'),
        content: TextField(
          key: const Key('sku_field'),
          controller: ctl,
          autofocus: true,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            hintText: 'مثال: RM12-512-SZ',
            helperText: 'أحرف إنجليزية وأرقام و . _ - فقط',
            suffixIcon: IconButton(
              key: const Key('sku_scan'),
              tooltip: 'مسح بالكاميرا',
              icon: const Icon(Icons.qr_code_scanner_rounded, color: Brand.teal),
              onPressed: () async {
                final code = await (skuScanner ?? scanCode)(c);
                if (code != null && code.isNotEmpty) ctl.text = code;
              },
            ),
          ),
          onSubmitted: (x) => Navigator.pop(c, x),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(key: const Key('sku_save'), onPressed: () => Navigator.pop(c, ctl.text), child: const Text('حفظ')),
        ],
      ),
    );
    final sku = v?.trim();
    if (sku == null || !mounted || sku == (l.p['sku'] ?? '').toString()) return;
    if (sku.isEmpty || !RegExp(r'^[A-Za-z0-9._-]{1,60}$').hasMatch(sku)) {
      toast('رمز SKU يقبل أحرفاً إنجليزية وأرقاماً و . _ - فقط.', error: true);
      return;
    }
    final api = apiOf(context);
    final id = l.p['product_id'];
    try {
      final cur = mapOf((await api.get('admin/products/$id'))['product']);
      await api.patch('admin/products/$id/quick', {'price': cur['price'], 'sale_price': cur['sale_price'] ?? '', 'stock_qty': cur['stock_qty'] ?? 0, 'sku': sku});
      if (!mounted) return;
      setState(() => l.p['sku'] = sku);
      toast('تم حفظ SKU.');
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }
}
