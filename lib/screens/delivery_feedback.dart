import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'orders_screen.dart';
import 'questions_screen.dart';
import 'returns_screen.dart';
import 'settings/customer_push_screen.dart';

/// «كيف كانت تجربة التوصيل؟» — العميل يقيّم من تطبيق المتجر بعد اكتمال الطلب: 3 ممتازة 😊، 2 عادية 😐، 1 سيئة 😞
const feedbackEmoji = {3: '😊', 2: '😐', 1: '😞'};
const feedbackLabel = {3: 'ممتازة', 2: 'عادية', 1: 'سيئة'};
const _feedbackColor = {3: Brand.green, 2: Brand.amber, 1: Brand.red};

int? _rating(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');

/// بطاقة في صفحة الطلب: التقييم + ملاحظة العميل + الوقت
class DeliveryFeedbackCard extends StatelessWidget {
  const DeliveryFeedbackCard({super.key, required this.fb});

  final Map<String, dynamic> fb;

  @override
  Widget build(BuildContext context) {
    final r = _rating(fb['rating']);
    if (r == null) return const SizedBox.shrink();
    final c = _feedbackColor[r] ?? Brand.slate;
    final note = (fb['note'] ?? '').toString().trim();
    return SectionCard(
      key: const Key('order_feedback'),
      title: 'تقييم التوصيل',
      icon: Icons.delivery_dining_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(fb['emoji']?.toString() ?? feedbackEmoji[r] ?? '', style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تجربة ${fb['label'] ?? feedbackLabel[r] ?? ''}',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: c),
                    ),
                    if (fb['at'] != null) Text(Fmt.date(fb['at']), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
                  ],
                ),
              ),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
              child: SelectableText('«$note»', key: const Key('order_feedback_note')),
            ),
          ],
        ],
      ),
    );
  }
}

/// ملخص آخر 30 يوماً: 😊 ممتازة / 😐 عادية / 😞 سيئة مع النسبة — ضغطة على أي واحد تفتح الطلبات المقيّمة به
class FeedbackSummary extends StatelessWidget {
  const FeedbackSummary({super.key, required this.summary, this.selected = 0, this.onPick});

  final Map summary;
  final int selected;
  final ValueChanged<int>? onPick;

  @override
  Widget build(BuildContext context) {
    final total = (summary['total'] as num?)?.toInt() ?? 0;
    if (total == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    int cnt(int k) => ((summary['$k'] ?? summary[k]) as num?)?.toInt() ?? 0;
    return Card(
      key: const Key('feedback_summary'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('تجربة التوصيل · آخر ${summary['days'] ?? 30} يوماً · $total تقييم', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final k in const [3, 2, 1])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: InkWell(
                        key: Key('fb_sum_$k'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: onPick == null ? null : () => onPick!(k),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _feedbackColor[k]!.withValues(alpha: selected == k ? .22 : .09),
                            border: Border.all(color: selected == k ? _feedbackColor[k]! : Colors.transparent, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text('${feedbackEmoji[k]} ${cnt(k)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              Text('${feedbackLabel[k]} ${(cnt(k) * 100 / total).round()}%', style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// صفحة «تقييم التوصيل»: الملخص + الطلبات المكتملة اللي قيّمها العملاء (الخادم لا يفلتر بالتقييم: نجمع آخر صفحات الطلبات المكتملة)
class DeliveryFeedbackScreen extends StatefulWidget {
  const DeliveryFeedbackScreen({super.key, this.rating = 0});

  /// 0 = الكل، 3/2/1 = تقييم معيّن
  final int rating;

  @override
  State<DeliveryFeedbackScreen> createState() => _DeliveryFeedbackScreenState();
}

class _DeliveryFeedbackScreenState extends State<DeliveryFeedbackScreen> with Loader {
  late int rating = widget.rating;

  static const maxPages = 8; // 8 × 25 = آخر 200 طلب مكتمل

  @override
  Future<Map<String, dynamic>> fetch() async {
    final api = apiOf(context);
    final first = await api.get('admin/orders', {'status': 'completed', 'page': 1});
    final pages = ((first['pages'] as num?)?.toInt() ?? 1).clamp(1, maxPages);
    final rest = await Future.wait([
      for (var p = 2; p <= pages; p++) api.get('admin/orders', {'status': 'completed', 'page': p}),
    ]);
    final rated = <Map<String, dynamic>>[];
    for (final r in [first, ...rest]) {
      for (final o in ((r['orders'] ?? []) as List).whereType<Map>()) {
        if (_rating(o['delivery_rating']) != null && o['kind'] != 'pos') rated.add(Map<String, dynamic>.from(o));
      }
    }
    return {'summary': first['delivery_feedback'], 'orders': rated};
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تقييم التوصيل')),
      body: body((d) {
        final all = (d['orders'] as List).cast<Map<String, dynamic>>();
        final list = rating == 0 ? all : all.where((o) => _rating(o['delivery_rating']) == rating).toList();
        int cnt(int k) => all.where((o) => _rating(o['delivery_rating']) == k).length;
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 30),
            children: [
              if (d['summary'] is Map) FeedbackSummary(summary: d['summary'] as Map, selected: rating, onPick: (k) => setState(() => rating = rating == k ? 0 : k)),
              FilterChips(
                key: const Key('fb_filter'),
                value: '$rating',
                options: [
                  ('0', 'الكل', all.length),
                  for (final k in const [3, 2, 1]) ('$k', '${feedbackEmoji[k]} ${feedbackLabel[k]}', cnt(k)),
                ],
                onChanged: (v) => setState(() => rating = int.parse(v)),
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 50),
                  child: EmptyView(icon: Icons.sentiment_satisfied_alt_rounded, text: 'لا توجد تقييمات توصيل في آخر الطلبات المكتملة'),
                )
              else
                for (final o in list) OrderTile(key: Key('fb_order_${o['id']}'), order: o, onChanged: reload),
            ],
          ),
        );
      }),
    );
  }
}

/// «قيّم طلبك»: إشعار تلقائي لعميل التطبيق بعد اكتمال طلبه يطلب تقييم المنتجات (PUT admin/app-push/settings {review_request, review_hours})
class ReviewPushScreen extends StatefulWidget {
  const ReviewPushScreen({super.key});

  @override
  State<ReviewPushScreen> createState() => _ReviewPushScreenState();
}

class _ReviewPushScreenState extends State<ReviewPushScreen> with Loader {
  bool? on;
  final hours = TextEditingController();
  bool saving = false;

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/app-push');
    final st = Map<String, dynamic>.from((r['settings'] ?? {}) as Map);
    on = st['review_request'] != false;
    hours.text = '${(st['review_hours'] as num?)?.toInt() ?? 24}';
    return st;
  }

  @override
  void dispose() {
    hours.dispose();
    super.dispose();
  }

  Future<void> _save(Map<String, dynamic> st) async {
    final h = int.tryParse(NumInput.norm(hours.text.trim()));
    if (h == null || h < 1 || h > 168) {
      toast('المدة من 1 إلى 168 ساعة.', error: true);
      return;
    }
    setState(() => saving = true);
    // الخادم يطلب enabled و order_status مع كل حفظ: نرسل القيم الحالية كما هي
    final r = await run(apiOf(context).put('admin/app-push/settings', {'enabled': st['enabled'] == true, 'order_status': st['order_status'] == true, 'review_request': on == true, 'review_hours': h}));
    if (!mounted) return;
    setState(() => saving = false);
    if (r != null) reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('قيّم طلبك')),
      body: body((st) {
        final h = int.tryParse(hours.text) ?? 24;
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              title: 'إشعار «قيّم طلبك»',
              icon: Icons.star_rate_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'بعد ما يكتمل طلب عميل التطبيق، يوصله إشعار يطلب منه يقيّم المنتجات. إشعار واحد لكل طلب، بين 10 الصبح و10 الليل، '
                    'وفقط إذا فيه منتج بالطلب ما قيّمه للحين.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5),
                  ),
                  if (st['enabled'] != true)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('⚠️ إشعارات تطبيق العملاء متوقفة من الإعدادات، فهذا الإشعار ما يوصل لين تشغّلها.', style: TextStyle(color: Brand.red.withValues(alpha: .9))),
                    ),
                  SwitchListTile(
                    key: const Key('rp_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('مفعّل', style: TextStyle(fontWeight: FontWeight.w700)),
                    value: on == true,
                    onChanged: (v) => setState(() => on = v),
                  ),
                  const Text('يوصل بعد كم ساعة من اكتمال الطلب؟', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final x in const [6, 12, 24, 48, 72])
                        ChoiceChip(
                          key: Key('rp_h_$x'),
                          label: Text(x < 24 ? '$x ساعات' : (x == 24 ? 'يوم' : (x == 48 ? 'يومين' : '3 أيام'))),
                          selected: h == x,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => hours.text = '$x'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('rp_hours'),
                    controller: hours,
                    keyboardType: TextInputType.number,
                    inputFormatters: [NumInput()],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'عدد الساعات (1 – 168)', suffixText: 'ساعة'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: BusyButton(key: const Key('rp_save'), label: 'حفظ', icon: Icons.check_rounded, onPressed: saving ? null : () => _save(st)),
            ),
          ],
        );
      }),
    );
  }
}

/// بطاقة «المتجر» في الرئيسية: مربعات اختصار مثل «إدارة المحل»
class StoreShortcuts extends StatefulWidget {
  const StoreShortcuts({super.key, this.onReturn});

  final VoidCallback? onReturn;

  @override
  State<StoreShortcuts> createState() => _StoreShortcutsState();
}

class _StoreShortcutsState extends State<StoreShortcuts> {
  /// أسئلة المنتجات بانتظار الرد (رقم على مربع «أسئلة المنتجات»)
  int pendingQuestions = 0;

  /// طلبات إرجاع/استبدال بانتظار المراجعة
  int pendingReturns = 0;

  @override
  void initState() {
    super.initState();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    _loadReturns();
    try {
      final r = await apiOf(context).get('admin/questions', {'status': 'pending', 'page': 1});
      final n = ((r['counts'] ?? {}) as Map)['pending'];
      if (mounted) setState(() => pendingQuestions = n is num ? n.toInt() : 0);
    } catch (_) {}
  }

  Future<void> _loadReturns() async {
    try {
      final r = await apiOf(context).get('admin/returns', {'status': 'pending', 'page': 1});
      final n = ((r['counts'] ?? {}) as Map)['pending'];
      if (mounted) setState(() => pendingReturns = n is num ? n.toInt() : 0);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final onReturn = widget.onReturn;
    final s = context.watch<Session>();
    final manage = s.role == 'owner' || s.role == 'manager';
    final cs = Theme.of(context).colorScheme;
    final counts = {'questions': pendingQuestions, 'returns': pendingReturns};
    final items = <(String, Widget, String, Color, Widget Function())>[
      ('feedback', const Text('😊', style: TextStyle(fontSize: 22)), 'تقييم التوصيل', Brand.green, () => const DeliveryFeedbackScreen()),
      ('feedback_bad', const Text('😞', style: TextStyle(fontSize: 22)), 'توصيل سيئ', Brand.red, () => const DeliveryFeedbackScreen(rating: 1)),
      if (manage) ('review_push', const Icon(Icons.star_rate_rounded, color: Brand.amber, size: 26), 'قيّم طلبك', Brand.amber, () => const ReviewPushScreen()),
      if (manage) ('customer_push', const Icon(Icons.campaign_rounded, color: Brand.blue, size: 24), 'إشعارات العملاء', Brand.blue, () => const CustomerPushScreen()),
      ('questions', const Icon(Icons.forum_rounded, color: Brand.teal, size: 24), 'أسئلة المنتجات', Brand.teal, () => const QuestionsScreen()),
      ('returns', const Icon(Icons.assignment_return_rounded, color: Brand.orange, size: 24), 'الإرجاع', Brand.orange, () => const ReturnsScreen()),
    ];
    return Card(
      key: const Key('store_shortcuts'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Icon(Icons.shopping_bag_rounded, size: 20, color: Brand.teal),
                  SizedBox(width: 6),
                  Text('المتجر', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ],
              ),
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.05,
              children: [
                for (final (key, icon, label, color, page) in items)
                  InkWell(
                    key: Key('ss_$key'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () async {
                      await push(context, page());
                      onReturn?.call();
                      _loadCounts();
                    },
                    child: Column(
                      children: [
                        const SizedBox(height: 6),
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: color.withValues(alpha: .13), borderRadius: BorderRadius.circular(14)),
                          child: (counts[key] ?? 0) > 0 ? Badge(key: Key('ss_${key}_count'), label: Text('${counts[key]}'), offset: const Offset(10, -10), child: icon) : icon,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.2, color: cs.onSurface),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// «🛵 المندوب طالع لك» في صفحة الطلب: إشعار لتطبيق العميل لحظة خروج المندوب ← POST admin/orders/{id}/courier-out
/// (يظهر لطلب التوصيل المفتوح فقط، مثل لوحة الويب #orCourier؛ الإرسال لغير الموظف staff)
class CourierOutCard extends StatefulWidget {
  const CourierOutCard({super.key, required this.order, required this.onSent});

  final Map<String, dynamic> order;
  final void Function(Map<String, dynamic> r) onSent;

  static bool visible(Map<String, dynamic> o) => o['courier_out'] is Map && o['courier_out']['pickup'] != true && !const ['cancelled', 'refunded', 'completed'].contains(o['status']);

  @override
  State<CourierOutCard> createState() => _CourierOutCardState();
}

class _CourierOutCardState extends State<CourierOutCard> {
  bool busy = false;

  Future<void> _send() async {
    setState(() => busy = true);
    try {
      final r = await apiOf(context).post('admin/orders/${widget.order['id']}/courier-out', {});
      toast(r['message']?.toString() ?? 'تم الإرسال', error: r['ok'] == false);
      widget.onSent(r);
    } on ApiException catch (e) {
      toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Map<String, dynamic>.from(widget.order['courier_out'] as Map);
    final cs = Theme.of(context).colorScheme;
    final ready = c['ready'] == true;
    final devices = (c['devices'] as num?)?.toInt() ?? 0;
    final sent = c['sent_at'];
    final canSend = context.read<Session>().role != 'staff' && ready && devices > 0;
    final hint = !ready
        ? 'إشعارات التطبيق غير مفعّلة — فعّلها من «إشعارات التطبيق».'
        : devices == 0
        ? 'العميل لا يستخدم تطبيق المتجر، فلا يمكن إرسال الإشعار له.'
        : 'اضغط عند خروج المندوب ليصل العميل إشعار على جواله: «طلبك في الطريق إليك الآن».';
    return SectionCard(
      key: const Key('courier_out'),
      title: '🛵 المندوب طالع لك',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sent != null && ready && devices > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '✓ أُرسل ${Fmt.date(sent)}',
                key: const Key('courier_sent'),
                style: const TextStyle(color: Brand.green, fontWeight: FontWeight.w800),
              ),
            ),
          Text(
            hint,
            key: const Key('courier_hint'),
            style: TextStyle(color: cs.outline, height: 1.5),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const Key('courier_send'),
            onPressed: canSend && !busy ? _send : null,
            icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.delivery_dining_rounded),
            label: Text(sent != null ? 'إرسال مرة ثانية' : 'إرسال «المندوب طالع لك»'),
          ),
        ],
      ),
    );
  }
}
