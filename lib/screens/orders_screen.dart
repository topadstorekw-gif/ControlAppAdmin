import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'customer_info_screen.dart';
import 'customers_screen.dart';
import 'delivery_feedback.dart';
import 'home_shell.dart';
import 'order_edit_screen.dart';
import 'order_origin.dart';
import 'pos/sales_screen.dart';
import 'pos/scan_screen.dart';
import 'pos/used_screen.dart' show warrantyText;
import 'pos/sell_screen.dart';
import 'shipment.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, this.initialPay = '', this.initialStatus = '', this.todayOnly = false, this.title});

  /// فلتر الحالة عند الفتح (new = الطلبات الجديدة) — من مربع «طلبات جديدة» في الرئيسية
  final String initialStatus;

  /// فلتر الدفع عند الفتح (due = المستحقة) — من مربع «المستحق» في الرئيسية
  final String initialPay;

  /// طلبات وفواتير اليوم فقط (بتوقيت الكويت) — من مربع «مبيعات اليوم»
  final bool todayOnly;
  final String? title;

  /// فلتر «بانتظار التجهيز»: جديد + قيد التجهيز + معلّق (يُفلتر في التطبيق، الخادم يقبل حالة واحدة)
  static const open = 'open';
  static const openStatuses = {'new', 'processing', 'on_hold'};

  /// مدفوع بالكامل أم مستحق على العميل (طلبات المتجر وفواتير المحل)
  static bool isPaid(Map o) => o['payment_status'] == 'paid';
  static bool isDue(Map o) => !isPaid(o) && !const ['cancelled', 'refunded'].contains(o['status']);

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late String status = widget.initialStatus;
  String channel = '';
  late String pay = widget.initialPay;
  String q = '';
  late final PagedController ctl;
  int _seen = 0;
  int _srv = 1; // صفحة الخادم التالية عند فلتر الدفع (الفلترة في التطبيق)

  @override
  void initState() {
    super.initState();
    ctl = PagedController(_load, key: 'orders');
  }

  Map<String, dynamic> _query(int page) => {'page': page, 'status': status == OrdersScreen.open ? '' : status, 'q': q, 'channel': channel, 'pay': pay, 'with_pos': 1};

  static bool isPaid(Map o) => OrdersScreen.isPaid(o);
  static bool isDue(Map o) => OrdersScreen.isDue(o);

  /// تاريخ الطلب بتوقيت الكويت (الخادم يحفظ UTC)
  static DateTime? kuwaitDay(Object? v) {
    final raw = v?.toString() ?? '';
    if (raw.isEmpty) return null;
    final t = DateTime.tryParse(raw.contains('T') || raw.endsWith('Z') ? raw : '${raw.replaceFirst(' ', 'T')}Z');
    if (t == null) return null;
    final k = t.toUtc().add(const Duration(hours: 3));
    return DateTime.utc(k.year, k.month, k.day);
  }

  static DateTime todayKuwait() {
    final k = DateTime.now().toUtc().add(const Duration(hours: 3));
    return DateTime.utc(k.year, k.month, k.day);
  }

  Future<Map<String, dynamic>> _load(int page) async {
    final api = apiOf(context);
    final openOnly = status == OrdersScreen.open;
    if (pay.isEmpty && !widget.todayOnly && !openOnly) return api.get('admin/orders', _query(page));
    // الخادم لا يدعم فلتر الدفع ولا التاريخ: نجمع صفحات حتى 15 نتيجة (الأحدث أولاً)
    if (page == 1) _srv = 1;
    final day = todayKuwait();
    final out = <Map<String, dynamic>>[];
    Map<String, dynamic> r = {};
    var pages = 1;
    var older = false; // وصلنا لطلبات قبل اليوم
    for (var i = 0; i < (openOnly ? 12 : 6) && out.length < 15 && !older; i++) {
      r = await api.get('admin/orders', _query(_srv));
      pages = (r['pages'] as num?)?.toInt() ?? 1;
      for (final e in ((r['orders'] ?? []) as List).whereType<Map>()) {
        if (widget.todayOnly) {
          final d = kuwaitDay(e['created_at']);
          if (d != null && d.isBefore(day)) {
            older = true;
            continue;
          }
        }
        if (pay.isNotEmpty && !(pay == 'paid' ? isPaid(e) : isDue(e))) continue;
        if (openOnly && !OrdersScreen.openStatuses.contains(e['status'])) continue;
        out.add(Map<String, dynamic>.from(e));
      }
      _srv++;
      if (_srv > pages) break;
    }
    final done = older || _srv > pages;
    return {...r, 'orders': out, 'page': page, 'pages': done ? page : page + 1};
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final v = context.watch<SyncState>().version;
    if (v != _seen) {
      _seen = v;
      if (ctl.page > 0) ctl.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? context.tr('orders'))),
      // طلب جديد = بيع جديد في نقطة البيع
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new_order_pos'),
        heroTag: 'new-order',
        onPressed: () async {
          await push(context, const SellScreen());
          ctl.refresh();
        },
        icon: const Icon(Icons.point_of_sale_rounded),
        label: Text(context.l.isAr ? 'طلب جديد' : 'New order'),
      ),
      body: Column(
        children: [
          SearchField(
            hint: context.tr('search_orders'),
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final counts = Map<String, dynamic>.from((ctl.meta['counts'] ?? {}) as Map);
              return FilterChips(
                value: status,
                options: [
                  ('', context.tr('all'), (counts['all'] as num?)?.toInt()),
                  (
                    OrdersScreen.open,
                    context.l.isAr ? 'بانتظار التجهيز' : 'To fulfil',
                    counts.isEmpty ? null : OrdersScreen.openStatuses.fold<int>(0, (a, k) => a + ((counts[k] as num?)?.toInt() ?? 0)),
                  ),
                  for (final st in Fmt.statuses) (st, context.l.status(st), (counts[st] as num?)?.toInt()),
                ],
                onChanged: (v) {
                  setState(() => status = v);
                  ctl.refresh();
                },
              );
            },
          ),
          // مصدر الطلب: أندرويد/آيفون أو القناة (جوجل، إنستغرام، واتساب…) — من المتجر الأحدث فقط
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final chans = ctl.meta['channels'];
              if (chans is! List) return const SizedBox.shrink();
              final ar = context.l.isAr;
              return FilterChips(
                key: const Key('channel_filter'),
                value: channel,
                options: [
                  ('', ar ? 'كل المصادر' : 'All sources', null),
                  ('store', ar ? 'المتجر' : 'Store', null),
                  ('android', ar ? 'أندرويد' : 'Android', null),
                  ('ios', ar ? 'آيفون' : 'iPhone', null),
                  ('pos', ar ? 'نقطة البيع' : 'POS', null),
                  for (final c in chans.whereType<Map>())
                    if (!const ['android', 'ios', 'pos', 'store'].contains(c['code'])) (c['code'].toString(), c['label'].toString(), (c['count'] as num?)?.toInt()),
                ],
                onChanged: (v) {
                  setState(() => channel = v);
                  ctl.refresh();
                },
              );
            },
          ),
          // «تجربة التوصيل» آخر 30 يوماً — ضغطة تفتح الطلبات المقيّمة
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final fb = ctl.meta['delivery_feedback'];
              if (fb is! Map || ((fb['total'] as num?) ?? 0) == 0) return const SizedBox.shrink();
              return FeedbackSummary(
                summary: fb,
                onPick: (k) => push(context, DeliveryFeedbackScreen(rating: k)),
              );
            },
          ),
          // الدفع: مدفوعة أو مستحقة على العميل
          FilterChips(
            key: const Key('pay_filter'),
            value: pay,
            options: [
              ('', context.l.isAr ? 'كل الحالات' : 'Any payment', null),
              ('paid', context.l.isAr ? 'مدفوعة' : 'Paid', null),
              ('due', context.l.isAr ? 'غير مدفوعة (مستحقة)' : 'Unpaid (due)', null),
            ],
            onChanged: (v) {
              setState(() => pay = v);
              ctl.refresh();
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.receipt_long_outlined,
              itemBuilder: (context, o) => OrderTile(order: o, onChanged: ctl.refresh),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderTile extends StatelessWidget {
  const OrderTile({super.key, required this.order, this.onChanged});

  final Map<String, dynamic> order;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final ar = context.l.isAr;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          final id = (o['id'] as num).toInt();
          await push(context, o['kind'] == 'pos' ? SaleDetailScreen(id: id) : OrderDetailScreen(orderId: id));
          onChanged?.call();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              NetImage(o['image']?.toString(), size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text('#${o['number']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                              StatusChip(o['status'].toString(), dense: true),
                            ],
                          ),
                        ),
                        Text(
                          Fmt.ago(o['created_at'], ar: ar),
                          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(child: Text('${Fmt.countryFlag(o['country']?.toString())} ${o['customer'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis)),
                        ChannelBadge(order: o),
                        // تقييم التوصيل من العميل (😊/😐/😞)
                        if (feedbackEmoji[(o['delivery_rating'] as num?)?.toInt()] != null)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(start: 6),
                            child: Text(feedbackEmoji[(o['delivery_rating'] as num).toInt()]!, key: Key('order_fb_${o['id']}'), style: const TextStyle(fontSize: 16)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${o['first'] ?? ''}${(o['more'] ?? 0) > 0 ? ' +${o['more']}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              Fmt.money(o['total'] as num?, ar: ar),
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            _PayTag(order: o),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شارة الدفع في قائمة الطلبات: مدفوع / مستحق (المتبقي لفواتير المحل)
class _PayTag extends StatelessWidget {
  const _PayTag({required this.order});

  final Map<String, dynamic> order;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final paid = _OrdersScreenState.isPaid(order);
    if (!paid && !_OrdersScreenState.isDue(order)) return const SizedBox.shrink();
    final left = order['left'] as num?;
    final text = paid ? (ar ? 'مدفوع' : 'Paid') : (left != null && left > 0 ? '${ar ? 'متبقي' : 'Due'} ${Fmt.money(left, ar: ar)}' : (ar ? 'غير مدفوع' : 'Unpaid'));
    final c = paid ? Brand.green : Brand.red;
    return Container(
      margin: const EdgeInsets.only(top: 3),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)),
      child: Text(
        text,
        style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final int orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> with Loader {
  /// الطلب انحذف (404): مثلاً إشعار قديم لطلب حُذف من لوحة التحكم ← رسالة واضحة بدل الخطأ
  bool gone = false;

  @override
  Future<Map<String, dynamic>> fetch() async {
    try {
      return Map<String, dynamic>.from((await apiOf(context).get('admin/orders/${widget.orderId}'))['order'] as Map);
    } on ApiException catch (e) {
      if (e.status == 404) {
        gone = true;
        if (mounted) context.read<SyncState>().sync();
      }
      rethrow;
    }
  }

  Widget _goneView() => Center(
    key: const Key('order_gone'),
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.delete_sweep_rounded, size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 12),
          const Text('هذا الطلب انحذف', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            'الطلب محذوف من لوحة التحكم فما يمكن فتحه.\nإذا سويت طلب جديد بداله تلقاه في قائمة الطلبات.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.outline, height: 1.6),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('order_gone_list'),
            onPressed: () {
              final nav = Navigator.of(context);
              if (nav.canPop()) {
                nav.pop();
              } else {
                nav.pushReplacement(MaterialPageRoute(builder: (_) => const OrdersScreen()));
              }
            },
            icon: const Icon(Icons.receipt_long_rounded),
            label: const Text('قائمة الطلبات'),
          ),
        ],
      ),
    ),
  );

  void _apply(Map<String, dynamic>? r) {
    if (r?['order'] is Map) setState(() => data = Map<String, dynamic>.from(r!['order'] as Map));
    context.read<SyncState>().sync();
  }

  Future<void> _changeStatus() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StatusSheet(current: data!['status'].toString(), orderId: widget.orderId, order: data),
    );
    if (r != null) _apply(r);
  }

  /// أجرة المندوب/شركة الشحن لهذا الطلب فقط (null = غير محسوبة)
  Future<void> _saveDeliveryCost(num? v) async {
    try {
      final r = await apiOf(context).put('admin/orders/${widget.orderId}/delivery-cost', {'delivery_cost': v});
      if (!mounted) return;
      setState(() => data!['delivery_cost'] = {...Map<String, dynamic>.from((data!['delivery_cost'] ?? {}) as Map), ...Map<String, dynamic>.from((r['delivery_cost'] ?? {}) as Map)});
      toast(r['message']?.toString() ?? 'تم الحفظ');
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  /// IMEI / السيريال لمنتج في الطلب ← PUT admin/orders/{id}/serials {items:[{id, serials}]} (يظهر للعميل في الطلب والفاتورة مع الضمان)
  Future<void> _editSerials(Map item, List<String> current) async {
    final r = await editImeiList(context, title: '${item['name']}', qty: (item['qty'] as num? ?? 1).toInt(), initial: current);
    if (r == null || !mounted) return;
    try {
      final res = await apiOf(context).put('admin/orders/${widget.orderId}/serials', {
        'items': [
          {'id': item['id'], 'serials': r},
        ],
      });
      toast(res['message']?.toString() ?? 'تم الحفظ');
      _apply(res);
    } on ApiException catch (e) {
      toast(e.message, error: true);
    }
  }

  Future<void> _editShipment() async {
    final r = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ShipmentSheet(order: data!, orderId: widget.orderId),
    );
    if (r != null) _apply(r);
  }

  /// تحت كل منتج: أرقام IMEI + الضمان (المدة، من/إلى) + زر إضافة/تعديل IMEI
  Widget _itemSerials(Map i, Map? x, bool canEdit) {
    final sn = ((x?['serials'] ?? []) as List).map((e) => e.toString()).toList();
    final wm = (x?['warranty_months'] as num? ?? 0).toInt();
    if (sn.isEmpty && wm == 0 && !canEdit) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final v in sn)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Brand.teal.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
              child: Text(
                'IMEI $v',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 11.5, color: Brand.teal, fontWeight: FontWeight.w700),
              ),
            ),
          if (wm > 0)
            Container(
              key: Key('oi_warranty_${i['id']}'),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Brand.purple.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
              child: Text(
                '🛡️ ضمان ${warrantyText(wm)}${x?['warranty_until'] != null ? ' · ${x!['warranty_start']} ← ${x['warranty_until']}' : ''}',
                style: const TextStyle(fontSize: 11.5, color: Brand.purple, fontWeight: FontWeight.w700),
              ),
            ),
          if (canEdit)
            InkWell(
              key: Key('oi_imei_${i['id']}'),
              borderRadius: BorderRadius.circular(6),
              onTap: () => _editSerials(i, sn),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: Brand.teal.withValues(alpha: .5)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.qr_code_scanner_rounded, size: 13, color: Brand.teal),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        sn.isEmpty ? '+ IMEI' : 'تعديل IMEI',
                        style: const TextStyle(fontSize: 11.5, color: Brand.teal, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _pdfBusy = false;

  /// الفاتورة PDF بالتوكن: طباعة (AirPrint) أو مشاركة (واتساب، بريد، الملفات)
  Future<void> _invoice({required bool print}) async {
    if (_pdfBusy) return;
    setState(() => _pdfBusy = true);
    final ar = context.l.isAr;
    final number = data?['number']?.toString() ?? '${widget.orderId}';
    final failed = context.tr('invoice_failed');
    try {
      final bytes = await apiOf(context).getBytes('admin/orders/${widget.orderId}/invoice.pdf');
      final name = 'invoice-$number.pdf';
      if (print) {
        await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$name');
        await file.writeAsBytes(bytes, flush: true);
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'application/pdf', name: name)],
            subject: ar ? 'فاتورة الطلب #$number' : 'Invoice #$number',
            sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        // لا نترك نسخة الفاتورة (بيانات العميل) في الجهاز بعد المشاركة
        if (await file.exists()) await file.delete();
      }
    } on ApiException catch (e) {
      toast('$failed\n${e.message}', error: true);
    } catch (e) {
      toast('$failed\n$e', error: true);
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  Future<void> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(data == null ? context.tr('order') : '#${data!['number']}'),
        actions: [
          if (data != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'invoice':
                    _open(data!['view_url'].toString());
                  case 'print':
                    _invoice(print: true);
                  case 'share':
                    _invoice(print: false);
                  case 'email':
                    _apply(await run(apiOf(context).post('admin/orders/${widget.orderId}/email', {'kind': 'placed'})));
                  case 'edit':
                    final id = await push<int>(context, OrderEditScreen(order: data));
                    if (id != null) reload();
                  case 'delete':
                    if (await confirm(context, context.tr('delete_order_q'), ok: context.tr('delete'), danger: true) && context.mounted) {
                      final r = await run(apiOf(context).delete('admin/orders/${widget.orderId}', {'restock': true}));
                      if (r != null && context.mounted) {
                        context.read<SyncState>().bump();
                        Navigator.pop(context);
                      }
                    }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'print',
                  child: ListTile(leading: const Icon(Icons.print_rounded), title: Text(context.tr('print_invoice'))),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: ListTile(leading: const Icon(Icons.ios_share_rounded), title: Text(context.tr('share_invoice'))),
                ),
                PopupMenuItem(
                  value: 'invoice',
                  child: ListTile(leading: const Icon(Icons.receipt_outlined), title: Text(context.tr('open_invoice'))),
                ),
                PopupMenuItem(
                  value: 'email',
                  child: ListTile(leading: const Icon(Icons.forward_to_inbox_outlined), title: Text(context.tr('resend_email'))),
                ),
                if (s.can('orders_edit'))
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(leading: const Icon(Icons.edit_outlined), title: Text(context.tr('edit'))),
                  ),
                if (s.can('orders_delete'))
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: const Icon(Icons.delete_outline, color: Colors.red),
                      title: Text(context.tr('delete')),
                    ),
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: data == null || !s.can('orders_status')
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(key: const Key('change_status'), onPressed: _changeStatus, icon: const Icon(Icons.sync_alt_rounded), label: Text(context.tr('change_status'))),
              ),
            ),
      body: gone && data == null
          ? _goneView()
          : body((o) {
              final c = Map<String, dynamic>.from((o['customer'] ?? {}) as Map);
              final addr = Map<String, dynamic>.from((o['address'] ?? {}) as Map);
              final phone = (c['phone'] ?? '').toString();
              final items = ((o['edit_items'] ?? o['items'] ?? []) as List).cast<Map>();
              // IMEI والضمان لكل منتج من order.items (نفس id في edit_items)
              final extra = {for (final x in ((o['items'] ?? []) as List).whereType<Map>()) '${x['id']}': x};
              final canSerials = s.can('orders_status');
              final addrText = [
                addr['country_name'],
                addr['governorate'],
                addr['city'],
                addr['area'],
                if (addr['block'] != null) '${ar ? 'قطعة' : 'Block'} ${addr['block']}',
                if (addr['street'] != null) '${ar ? 'شارع' : 'St.'} ${addr['street']}',
                if (addr['avenue'] != null) '${ar ? 'جادة' : 'Ave'} ${addr['avenue']}',
                if (addr['building'] != null) '${ar ? 'منزل' : 'Bldg'} ${addr['building']}',
              ].where((e) => e != null && e.toString().isNotEmpty).join('، ');
              return ListView(
                padding: const EdgeInsets.only(top: 6, bottom: 24),
                children: [
                  if (_pdfBusy) const LinearProgressIndicator(minHeight: 2),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('print_invoice'),
                            onPressed: _pdfBusy ? null : () => _invoice(print: true),
                            icon: const Icon(Icons.print_rounded),
                            label: Text(context.tr('print_invoice'), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            key: const Key('share_invoice'),
                            onPressed: _pdfBusy ? null : () => _invoice(print: false),
                            icon: const Icon(Icons.ios_share_rounded),
                            label: Text(ar ? 'مشاركة PDF' : 'Share PDF', maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final w in ((o['invoice_warnings'] ?? []) as List))
                    Container(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: const Color(0xFFFFF1DB), borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Color(0xFFB25E00), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(w.toString(), style: const TextStyle(color: Color(0xFF7A4100), fontSize: 12.5)),
                          ),
                        ],
                      ),
                    ),
                  Card(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Icon(Fmt.statusIcon(o['status'].toString()), color: Fmt.statusColor(o['status'].toString()), size: 36),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StatusChip(o['status'].toString()),
                                const SizedBox(height: 6),
                                Text(
                                  Fmt.date(o['created_at'], ar: ar),
                                  style: TextStyle(color: Theme.of(context).colorScheme.outline),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            Fmt.money(o['total'] as num?, ar: ar),
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (CourierOutCard.visible(o)) CourierOutCard(order: o, onSent: _apply),
                  if (o['shipment'] is Map || const ['processing', 'shipped', 'completed'].contains(o['status']) || o['carriers'] is List)
                    ShipmentCard(order: o, onEdit: _editShipment, canEdit: s.can('orders_status')),
                  if (o['delivery_cost'] is Map) _DeliveryCostCard(dc: Map<String, dynamic>.from(o['delivery_cost'] as Map), onSave: _saveDeliveryCost),
                  if (o['origin'] is Map) OriginCard(origin: Map<String, dynamic>.from(o['origin'] as Map)),
                  if (o['delivery_feedback'] is Map && o['delivery_feedback']['rating'] != null) DeliveryFeedbackCard(fb: Map<String, dynamic>.from(o['delivery_feedback'] as Map)),
                  SectionCard(
                    title: context.tr('customer'),
                    icon: Icons.person_outline_rounded,
                    trailing: o['account'] is Map
                        ? TextButton(
                            onPressed: () => push(context, CustomerDetailScreen(customerId: (o['account']['id'] as num).toInt())),
                            child: Text(context.tr('view_all')),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        KV(context.tr('customer'), c['name']?.toString() ?? '—'),
                        KV(ar ? 'الجوال' : 'Phone', phone.isEmpty ? '—' : phone),
                        if ((c['email'] ?? '').toString().isNotEmpty) KV(context.tr('email'), c['email'].toString()),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (phone.isNotEmpty) ActionChip(avatar: const Icon(Icons.call_rounded, size: 18), label: Text(context.tr('call')), onPressed: () => _open('tel:$phone')),
                            if (phone.isNotEmpty)
                              ActionChip(
                                avatar: const Icon(Icons.chat_rounded, size: 18),
                                label: Text(context.tr('whatsapp')),
                                onPressed: () => _open('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'),
                              ),
                            if ((c['email'] ?? '').toString().isNotEmpty)
                              ActionChip(avatar: const Icon(Icons.email_outlined, size: 18), label: Text(context.tr('email')), onPressed: () => _open('mailto:${c['email']}')),
                            ActionChip(
                              key: const Key('od_info'),
                              avatar: const Icon(Icons.fingerprint_rounded, size: 18),
                              label: Text(ar ? 'معلومات العميل' : 'Customer info'),
                              onPressed: () => push(context, CustomerInfoScreen(orderId: widget.orderId)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SectionCard(
                    title: context.tr('address'),
                    icon: Icons.location_on_outlined,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SelectableText(addrText.isEmpty ? '—' : addrText),
                        if (o['delivery'] is Map) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.local_shipping_outlined, size: 18),
                              const SizedBox(width: 6),
                              Expanded(child: Text([o['delivery']['label'], o['delivery']['eta']].where((e) => e != null && e.toString().isNotEmpty).join(' · '))),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  SectionCard(
                    title: '${context.tr('items')} (${items.length})',
                    icon: Icons.shopping_bag_outlined,
                    child: Column(
                      children: [
                        for (final i in items)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                NetImage(i['image']?.toString(), size: 48),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        i['name'].toString(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        [
                                          if ((i['variant'] ?? '').toString().isNotEmpty) i['variant'],
                                          if ((i['sku'] ?? '').toString().isNotEmpty) i['sku'],
                                          '${Fmt.money(i['price'] as num?, ar: ar)} × ${i['qty']}',
                                        ].join(' · '),
                                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                                      ),
                                      if (isExternal(i))
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: ExternalChip(key: Key('oi_ext_${i['id']}')),
                                        )
                                      else if (i['stock'] != null)
                                        Text('${context.tr('stock')}: ${i['stock']}', style: TextStyle(fontSize: 11.5, color: Fmt.statusColor((i['stock'] as num) > 0 ? 'completed' : 'cancelled'))),
                                      _itemSerials(i, extra['${i['id']}'], canSerials),
                                    ],
                                  ),
                                ),
                                Text(
                                  Fmt.money(i['total'] as num?, ar: ar),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        const Divider(),
                        KV(context.tr('subtotal'), Fmt.money(o['subtotal'] as num?, ar: ar)),
                        if (((o['discount'] as num?) ?? 0) > 0) KV(context.tr('discount'), '- ${Fmt.money(o['discount'] as num?, ar: ar)}'),
                        KV(context.tr('shipping_fee'), Fmt.money(o['shipping_fee'] as num?, ar: ar)),
                        KV(context.tr('total'), Fmt.money(o['total'] as num?, ar: ar), bold: true),
                        KV(
                          context.tr('payment'),
                          '${o['payment_label'] ?? o['payment_method']} · ${o['payment_status_ar'] ?? context.l.status(o['payment_status'].toString())}',
                          valueColor: Fmt.statusColor(o['payment_status'].toString()),
                        ),
                      ],
                    ),
                  ),
                  if ((o['notes'] ?? '').toString().isNotEmpty) SectionCard(title: context.tr('customer_notes'), icon: Icons.sticky_note_2_outlined, child: SelectableText(o['notes'].toString())),
                  if ((o['admin_notes'] ?? '').toString().isNotEmpty)
                    SectionCard(title: context.tr('admin_notes'), icon: Icons.admin_panel_settings_outlined, child: SelectableText(o['admin_notes'].toString())),
                  SectionCard(
                    title: context.tr('timeline'),
                    icon: Icons.history_rounded,
                    child: Column(
                      children: [
                        for (final h in ((o['timeline'] ?? []) as List).cast<Map>().reversed)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: Icon(Fmt.statusIcon(h['to'].toString()), color: Fmt.statusColor(h['to'].toString())),
                            title: Text(context.l.status(h['to'].toString()), style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text([Fmt.date(h['at'], ar: ar), if (h['admin'] != null) h['admin'], if ((h['note'] ?? '').toString().isNotEmpty) '«${h['note']}»'].join(' · ')),
                          ),
                      ],
                    ),
                  ),
                  if (((o['emails'] ?? []) as List).isNotEmpty)
                    SectionCard(
                      title: ar ? 'الرسائل المرسلة للعميل' : 'Messages sent',
                      icon: Icons.mark_email_read_outlined,
                      child: Column(
                        children: [
                          for (final e in ((o['emails'] ?? []) as List).cast<Map>().take(10))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              leading: Icon(e['ok'] == false ? Icons.error_outline : Icons.check_circle_outline, color: e['ok'] == false ? Colors.red : Colors.green),
                              title: Text('${_channel(e['channel']?.toString(), ar)} · ${_kind(e['kind']?.toString(), ar)}'),
                              subtitle: Text([Fmt.date(e['at'], ar: ar), if (e['error'] != null) e['error']].join(' · ')),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            }),
    );
  }
}

String _channel(String? c, bool ar) => switch (c) {
  'email' => ar ? 'بريد' : 'Email',
  'whatsapp' => ar ? 'واتساب' : 'WhatsApp',
  _ => c ?? '',
};

String _kind(String? k, bool ar) => switch (k) {
  'placed' => ar ? 'تأكيد الطلب والفاتورة' : 'Order confirmation',
  'status' => ar ? 'تحديث الحالة' : 'Status update',
  'updated' => ar ? 'تعديل الطلب' : 'Order updated',
  'admin_new' || 'merchant' => ar ? 'إشعار المتجر (طلب جديد)' : 'Store alert (new order)',
  'invoice' => ar ? 'الفاتورة PDF' : 'Invoice PDF',
  _ => k ?? '',
};

class StatusSheet extends StatefulWidget {
  const StatusSheet({super.key, required this.current, required this.orderId, this.order});

  final String current;
  final int orderId;
  final Map<String, dynamic>? order;

  @override
  State<StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<StatusSheet> {
  late String status;
  final note = TextEditingController();
  bool notify = true;
  late final ship = ShipmentForm(widget.order?['shipment'] as Map?);

  @override
  void dispose() {
    ship.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    status = widget.current;
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.tr('new_status'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final st in Fmt.statuses)
                ChoiceChip(
                  key: Key('status_$st'),
                  avatar: Icon(Fmt.statusIcon(st), size: 18, color: Fmt.statusColor(st)),
                  label: Text(context.l.status(st)),
                  selected: status == st,
                  onSelected: (_) => setState(() => status = st),
                ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: status == 'shipped' && widget.current != 'shipped'
                ? Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(context.l.isAr ? 'الشحن ورقم التتبع (اختياري)' : 'Shipping & tracking (optional)', style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        ShipmentFields(form: ship, carriers: carriersOf(widget.order), optional: true),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: note,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(labelText: context.tr('note_customer')),
          ),
          SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, value: notify, onChanged: (v) => setState(() => notify = v), title: Text(context.tr('notify_customer'))),
          const SizedBox(height: 8),
          BusyButton(
            key: const Key('save_status'),
            label: context.tr('save'),
            icon: Icons.check_rounded,
            onPressed: status == widget.current
                ? null
                : () async {
                    final r = await run(
                      apiOf(context).post('admin/orders/${widget.orderId}/status', {
                        'status': status,
                        'note': note.text.trim(),
                        'notify': notify,
                        if (status == 'shipped' && ship.toJson() != null) 'shipment': ship.toJson(),
                      }),
                    );
                    if (r != null && context.mounted) Navigator.pop(context, r);
                  },
          ),
        ],
      ),
    ),
  );
}

/// أجرة التوصيل عليك (المالك والمدير): الرسوم من العميل − أجرة المندوب/الشحن = الصافي
class _DeliveryCostCard extends StatelessWidget {
  const _DeliveryCostCard({required this.dc, required this.onSave});

  final Map<String, dynamic> dc;
  final Future<void> Function(num?) onSave;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final v = dc['value'] as num?;
    final net = dc['net'] as num?;
    final def = dc['default'] as num?;
    return SectionCard(
      key: const Key('delivery_cost_card'),
      title: 'أجرة التوصيل عليك',
      icon: Icons.delivery_dining_rounded,
      trailing: TextButton(
        key: const Key('dcost_edit'),
        onPressed: () async {
          final t = await promptText(
            context,
            'أجرة المندوب / الشحن لهذا الطلب',
            initial: v == null ? '' : '$v',
            hint: 'فارغ = غير محسوبة',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
          );
          if (t == null) return;
          final x = num.tryParse(t.trim().replaceAll(',', '.'));
          if (t.trim().isNotEmpty && x == null) return;
          await onSave(t.trim().isEmpty ? null : x);
        },
        child: const Text('تعديل'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KV('رسوم التوصيل من العميل', Fmt.money(dc['fee'] as num?, ar: ar)),
          if (v == null)
            const KV('الأجرة', 'غير محسوبة (لا تدخل الأرباح)')
          else ...[
            KV('أجرة المندوب/الشحن', '- ${Fmt.money(v, ar: ar)}', valueColor: Brand.red),
            KV('صافي التوصيل', Fmt.money(net, ar: ar), bold: true, valueColor: (net ?? 0) < 0 ? Brand.red : Brand.green),
          ],
          if (def != null && def != v)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const Key('dcost_default'),
                onPressed: () => onSave(def),
                child: Text('استخدم الأجرة من الإعدادات (${Fmt.money(def, ar: ar)})'),
              ),
            ),
          const Text('لا تظهر للعميل — تنخصم من الأرباح.', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
