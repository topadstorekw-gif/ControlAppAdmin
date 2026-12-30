import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'pos_core.dart';
import 'purchases_screen.dart';
import 'sales_screen.dart';
import 'pos_customers_screen.dart';
import '../orders_screen.dart';
import '../products_screen.dart';

/// إعدادات نقطة البيع: البيع، التقريب، أقل من التكلفة، PIN، المرتجع، العمولات، الهامش، الإيصال، التنبيهات
class PosSettingsScreen extends StatefulWidget {
  const PosSettingsScreen({super.key});

  @override
  State<PosSettingsScreen> createState() => _PosSettingsScreenState();
}

class _PosSettingsScreenState extends State<PosSettingsScreen> with Loader {
  Map<String, dynamic> s = {};
  final ctl = <String, TextEditingController>{};

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await Pos.get(context, 'settings');
    s = mapOf(r['settings']);
    ctl.clear();
    return r;
  }

  Map<String, dynamic> g(String k) => s[k] is Map ? s[k] as Map<String, dynamic> : (s[k] = <String, dynamic>{});

  TextEditingController c(String key, dynamic v) => ctl.putIfAbsent(key, () => TextEditingController(text: v == null ? '' : '$v'));

  Widget sw(String group, String key, String title, {String? sub}) =>
      SwitchListTile(key: Key('ps_${group}_$key'), value: g(group)[key] == true, onChanged: (v) => setState(() => g(group)[key] = v), title: Text(title), subtitle: sub == null ? null : Text(sub));

  Widget num(String group, String key, String label, {String? suffix}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Field(c('$group.$key', g(group)[key]), label, number: true, suffix: suffix),
  );

  Future<void> _save() async {
    double? d(String k) => dbl(ctl[k]?.text ?? '');
    int? i(String k) => int.tryParse(ctl[k]?.text.trim() ?? '');
    final fees = {...g('fees')};
    for (final k in ['knet_pct', 'knet_fixed', 'card_pct', 'card_fixed']) {
      if (ctl.containsKey('fees.$k')) fees[k] = d('fees.$k') ?? 0;
    }
    final margin = {...g('margin')};
    for (final k in ['low', 'mid']) {
      if (ctl.containsKey('margin.$k')) margin[k] = d('margin.$k') ?? margin[k];
    }
    final receipt = {...g('receipt')};
    for (final k in ['header_ar', 'footer_ar', 'phone', 'address_ar', 'policy_ar', 'whatsapp_text']) {
      if (ctl.containsKey('receipt.$k')) receipt[k] = ctl['receipt.$k']!.text;
    }
    final body = {
      'sell': {...g('sell')}..remove('quick'),
      'rounding': g('rounding'),
      'below_cost': s['below_cost'],
      'pin': {...g('pin'), if (ctl.containsKey('pin.idle_minutes')) 'idle_minutes': i('pin.idle_minutes') ?? 10},
      'returns': {...g('returns'), if (ctl.containsKey('returns.days')) 'days': i('returns.days') ?? 14},
      'alerts': {...g('alerts'), if (ctl.containsKey('alerts.discount_pct')) 'discount_pct': d('alerts.discount_pct') ?? 20},
      'fees': fees,
      'margin': margin,
      'receipt': receipt,
      'online_profit': s['online_profit'],
    };
    final r = await Pos.run(context, Pos.put(context, 'settings', body));
    if (r != null && r['settings'] is Map) setState(() => s = mapOf(r['settings']));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات نقطة البيع')),
    bottomNavigationBar: data == null
        ? null
        : SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: BusyButton(key: const Key('ps_save'), label: 'حفظ الإعدادات', icon: Icons.save_rounded, onPressed: _save),
            ),
          ),
    body: body((d) {
      final r = g('rounding');
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 30),
        children: [
          SectionCard(
            title: 'البيع',
            icon: Icons.point_of_sale_rounded,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                sw('sell', 'show_images', 'صور المنتجات في شاشة البيع'),
                sw('sell', 'big_touch', 'أزرار كبيرة (لمس)'),
                sw('sell', 'credit', 'السماح بالبيع الآجل'),
                sw('sell', 'require_customer_credit', 'الآجل يتطلب عميلاً'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('البيع بأقل من التكلفة'),
                      const SizedBox(height: 6),
                      Choice<String>(
                        options: const [('block', 'ممنوع (المشرف يتجاوز)', null), ('warn', 'تنبيه', null), ('allow', 'مسموح', null)],
                        value: s['below_cost']?.toString() ?? 'block',
                        onChanged: (v) => setState(() => s['below_cost'] = v),
                      ),
                      const SizedBox(height: 14),
                      const Text('تقريب الإجمالي'),
                      const SizedBox(height: 6),
                      Choice<String>(
                        options: const [
                          ('none', 'بدون', null),
                          ('0.005', '5 فلس', null),
                          ('0.010', '10 فلس', null),
                          ('0.050', '50 فلس', null),
                          ('0.100', '100 فلس', null),
                          ('0.250', 'ربع', null),
                          ('0.500', 'نصف', null),
                          ('1', 'دينار', null),
                        ],
                        value: r['step']?.toString() ?? 'none',
                        onChanged: (v) => setState(() => r['step'] = v),
                      ),
                      const SizedBox(height: 8),
                      Choice<String>(
                        options: const [('nearest', 'لأقرب قيمة', null), ('down', 'للأسفل دائماً', null)],
                        value: r['mode']?.toString() ?? 'nearest',
                        onChanged: (v) => setState(() => r['mode'] = v),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ),
                ),
                num('returns', 'days', 'مدة المرتجع', suffix: 'يوم'),
              ],
            ),
          ),
          SectionCard(
            title: 'الكاشير والأمان',
            icon: Icons.lock_person_rounded,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                sw('pin', 'required', 'طلب رمز الكاشير (PIN) قبل البيع'),
                num('pin', 'idle_minutes', 'الخروج التلقائي بعد عدم النشاط', suffix: 'دقيقة'),
                ListTile(
                  leading: const Icon(Icons.badge_rounded),
                  title: const Text('الكاشيرية ورموزهم'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => push(context, const CashiersScreen()),
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'تنبيهات المالك',
            icon: Icons.notifications_active_rounded,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                sw('alerts', 'sale_push', 'إشعار لكل بيعة'),
                sw('alerts', 'void', 'تنبيه عند إلغاء فاتورة'),
                sw('alerts', 'below_cost', 'تنبيه عند البيع بأقل من التكلفة'),
                sw('alerts', 'whatsapp', 'التنبيهات على واتساب أيضاً'),
                num('alerts', 'discount_pct', 'تنبيه عند خصم أكبر من', suffix: '%'),
              ],
            ),
          ),
          SectionCard(
            title: 'العمولات والأرباح',
            icon: Icons.percent_rounded,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                num('fees', 'knet_pct', 'عمولة كي نت', suffix: '%'),
                num('fees', 'knet_fixed', 'عمولة كي نت الثابتة', suffix: 'د.ك'),
                num('fees', 'card_pct', 'عمولة البطاقات', suffix: '%'),
                num('fees', 'card_fixed', 'عمولة البطاقات الثابتة', suffix: 'د.ك'),
                sw('fees', 'online_knet', 'احتساب العمولة على طلبات الموقع'),
                num('margin', 'low', 'هامش منخفض (أحمر) أقل من', suffix: '%'),
                num('margin', 'mid', 'هامش متوسط (أصفر) أقل من', suffix: '%'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Choice<String>(
                    options: const [('all', 'أرباح كل الطلبات غير الملغاة', null), ('completed', 'المكتملة فقط', null)],
                    value: s['online_profit']?.toString() ?? 'all',
                    onChanged: (v) => setState(() => s['online_profit'] = v),
                  ),
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'الإيصال',
            icon: Icons.receipt_rounded,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                sw('receipt', 'show_logo', 'الشعار'),
                sw('receipt', 'show_qr', 'رمز QR'),
                sw('receipt', 'show_cashier', 'اسم الكاشير'),
                sw('receipt', 'show_customer', 'بيانات العميل'),
                sw('receipt', 'auto_print', 'طباعة تلقائية بعد الدفع (الويب)'),
                for (final f in [('header_ar', 'نص أعلى الإيصال'), ('footer_ar', 'نص أسفل الإيصال'), ('phone', 'الهاتف'), ('address_ar', 'العنوان'), ('policy_ar', 'سياسة الاسترجاع')])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Field(c('receipt.${f.$1}', g('receipt')[f.$1]), f.$2, lines: f.$1 == 'policy_ar' ? 3 : 1),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Field(c('receipt.whatsapp_text', g('receipt')['whatsapp_text']), 'رسالة الفاتورة على واتساب ({store} {number} {total} {link})', lines: 4),
                ),
              ],
            ),
          ),
        ],
      );
    }),
  );
}

/// الكاشيرية: الاسم، الرمز، الدور (كاشير / مشرف / مدير)
class CashiersScreen extends StatefulWidget {
  const CashiersScreen({super.key});

  @override
  State<CashiersScreen> createState() => _CashiersScreenState();
}

class _CashiersScreenState extends State<CashiersScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'cashiers');

  Future<void> _edit(Map<String, dynamic>? u) async {
    final roles = mapOf(data?['roles']);
    final name = TextEditingController(text: u?['name']?.toString() ?? '');
    final pin = TextEditingController();
    var role = u?['role']?.toString() ?? 'cashier';
    var active = u?['is_active'] != false;
    final ok = await sheet<bool>(
      context,
      title: u == null ? 'كاشير جديد' : 'تعديل ${u['name']}',
      builder: (c, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Field(name, 'الاسم'),
          Field(pin, '${u == null ? 'الرمز' : 'رمز جديد'} (${role == 'cashier' ? '4–6 أرقام' : '6 أرقام'}${u == null ? '' : '، فارغ = بدون تغيير'})', number: true),
          for (final r in roles.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(role == r.key ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: Brand.teal),
              title: Text(r.value.toString()),
              onTap: () => set(() => role = r.key),
            ),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: const Text('نشط')),
          FilledButton(key: const Key('cashier_save'), onPressed: () => Navigator.pop(c, true), child: const Text('حفظ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final r = await Pos.run(
      context,
      Pos.post(context, 'cashiers', {
        'id': ?u?['id'],
        'admin_id': ?u?['admin_id'],
        'name': name.text.trim(),
        if (pin.text.trim().isNotEmpty) 'pin': pin.text.trim(),
        'role': role,
        'is_active': active,
      }),
    );
    if (r != null) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('الكاشيرية'),
      actions: [IconButton(tooltip: 'سجل النشاط', onPressed: () => push(context, const PosActivityScreen()), icon: const Icon(Icons.history_rounded))],
    ),
    floatingActionButton: FloatingActionButton(key: const Key('add_cashier'), onPressed: () => _edit(null), child: const Icon(Icons.person_add_rounded)),
    body: body((d) {
      final list = listOf(d['cashiers']);
      final pin = mapOf(d['pin']);
      return ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 90),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(pin['required'] == true ? 'رمز الكاشير مطلوب قبل البيع.' : 'رمز الكاشير غير مطلوب (يمكن تفعيله من إعدادات نقطة البيع).'),
          ),
          if (list.isEmpty) const EmptyView(icon: Icons.badge_outlined, text: 'لا يوجد كاشيرية'),
          for (final u in list)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ListTile(
                leading: IconBox(Icons.badge_rounded, color: u['is_active'] == false ? Colors.grey : Brand.teal),
                title: Text(u['name'].toString()),
                subtitle: Text('${u['role_label'] ?? u['role']}${u['last_login_at'] != null ? ' · آخر دخول ${Fmt.ago(u['last_login_at'])}' : ''}'),
                trailing: u['is_active'] == false ? const Text('موقوف') : null,
                onTap: () => _edit(u),
              ),
            ),
        ],
      );
    }),
  );
}

/// سجل نشاط نقطة البيع (بيع، إلغاء، تحصيل، دخول الكاشير، رمز خاطئ…)
class PosActivityScreen extends StatefulWidget {
  const PosActivityScreen({super.key});

  @override
  State<PosActivityScreen> createState() => _PosActivityScreenState();
}

class _PosActivityScreenState extends State<PosActivityScreen> {
  bool alerts = false;
  late final ctl = PagedController((page) => Pos.get(context, 'activity', {'page': page, if (alerts) 'alerts': 1}), key: 'activity');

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
    appBar: AppBar(title: const Text('سجل نشاط المحل')),
    body: Column(
      children: [
        FilterChips(
          options: const [('all', 'الكل', null), ('alerts', 'التنبيهات', null)],
          value: alerts ? 'alerts' : 'all',
          onChanged: (v) {
            setState(() => alerts = v == 'alerts');
            ctl.refresh();
          },
        ),
        Expanded(
          child: PagedList(
            controller: ctl,
            itemBuilder: (context, a) => ListTile(
              leading: IconBox(a['alert'] == true ? Icons.warning_amber_rounded : Icons.history_rounded, color: a['alert'] == true ? Brand.red : Brand.teal, size: 34),
              title: Text(a['label'].toString()),
              subtitle: Text('${a['who'] ?? ''} · ${Fmt.date(a['at'])}'),
              onTap: a['ref_type'] == 'sale' && a['ref_id'] != null ? () => push(context, SaleDetailScreen(id: n(a['ref_id']).toInt())) : null,
            ),
          ),
        ),
      ],
    ),
  );
}

/// البحث الشامل في نقطة البيع (فواتير، منتجات، عملاء، موردين، مشتريات، IMEI…)
class PosSearchScreen extends StatefulWidget {
  const PosSearchScreen({super.key});

  @override
  State<PosSearchScreen> createState() => _PosSearchScreenState();
}

class _PosSearchScreenState extends State<PosSearchScreen> {
  List<Map<String, dynamic>> groups = [];
  bool busy = false;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _search(String v) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 350), () async {
      if (v.trim().length < 2) {
        setState(() => groups = []);
        return;
      }
      setState(() => busy = true);
      try {
        final r = await Pos.get(context, 'search', {'q': v.trim()});
        if (mounted) setState(() => groups = listOf(r['groups']));
      } on ApiException catch (e) {
        toast(e.message, error: true);
      } finally {
        if (mounted) setState(() => busy = false);
      }
    });
  }

  /// href من لوحة الويب (#pos/sales/12) ← الشاشة المناسبة في التطبيق
  Widget? _page(String? href) {
    final h = href ?? '';
    final o = RegExp(r'^#(orders|products)/(\d+)').firstMatch(h);
    if (o != null) {
      final id = int.parse(o.group(2)!);
      return o.group(1) == 'orders' ? OrderDetailScreen(orderId: id) : ProductDetailScreen(productId: id);
    }
    final m = RegExp(r'#pos/([a-z-]+)/(\d+)').firstMatch(h);
    if (m == null) return null;
    final id = int.parse(m.group(2)!);
    return switch (m.group(1)) {
      'sales' || 'sale' => SaleDetailScreen(id: id),
      'customers' || 'customer' => PosCustomerScreen(id: id),
      'suppliers' || 'supplier' => SupplierScreen(id: id),
      'purchases' || 'purchase' => PurchaseScreen(id: id),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(
        key: const Key('pos_search'),
        autofocus: true,
        onChanged: _search,
        decoration: const InputDecoration(hintText: 'ابحث في كل شيء: فاتورة، عميل، IMEI، منتج…', border: InputBorder.none, filled: false),
      ),
    ),
    body: busy && groups.isEmpty
        ? const Center(child: CircularProgressIndicator.adaptive())
        : groups.isEmpty
        ? const EmptyView(icon: Icons.manage_search_rounded, text: 'اكتب حرفين على الأقل')
        : ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              for (final g in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(
                    g['label'].toString(),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.teal),
                  ),
                ),
                for (final i in listOf(g['items']))
                  Line(
                    i['title'].toString(),
                    sub: [i['sub'], if (i['at'] != null) Fmt.date(i['at'], time: false)].where((e) => e != null && e.toString().isNotEmpty).join(' · '),
                    amount: i['amount'] == null ? null : money(i['amount']),
                    onTap: _page(i['href']?.toString()) == null ? null : () => push(context, _page(i['href']?.toString())!),
                  ),
              ],
            ],
          ),
  );
}
