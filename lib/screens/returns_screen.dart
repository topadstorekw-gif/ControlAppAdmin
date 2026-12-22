import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'orders_screen.dart';

/// طلبات الإرجاع والاستبدال (مثل لوحة الويب #returns، public/js/dashboard-returns.js):
/// GET admin/returns?status=open|pending|approved|received|completed|rejected|all&page ← {returns, counts, statuses, settings, pages}
/// PUT admin/returns/{id} {status, admin_note, notify}، PUT admin/returns-settings {customer_cancel, returns_enabled, returns_days} (المالك والمدير)
/// تغيير الحالة في الخادم لا يرجّع المخزون ولا المبلغ — يُنبَّه المستخدم في نافذة التحديث.
const returnStatus = {'pending': 'قيد المراجعة', 'approved': 'تمت الموافقة', 'rejected': 'مرفوض', 'received': 'استلمنا المنتج', 'completed': 'مكتمل'};
const _statusColor = {'pending': Brand.amber, 'approved': Brand.blue, 'received': Brand.teal, 'completed': Brand.green, 'rejected': Brand.red};

class ReturnsScreen extends StatefulWidget {
  const ReturnsScreen({super.key});

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen> {
  String status = 'open';
  late final PagedController ctl;

  @override
  void initState() {
    super.initState();
    ctl = PagedController((page) => apiOf(context).get('admin/returns', {'page': page, 'status': status}), key: 'returns');
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  Future<void> _settings() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SettingsSheet(settings: Map<String, dynamic>.from((ctl.meta['settings'] ?? {}) as Map)),
    );
    if (saved == true) ctl.refresh();
  }

  Future<void> _update(Map<String, dynamic> r) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _UpdateSheet(request: r),
    );
    if (saved == true) ctl.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final role = context.watch<Session>().role;
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإرجاع والاستبدال'),
        actions: [
          if (role == 'owner' || role == 'manager')
            ListenableBuilder(
              listenable: ctl,
              builder: (_, _) => IconButton(
                key: const Key('rt_settings'),
                tooltip: 'إعدادات الإلغاء والإرجاع',
                icon: const Icon(Icons.tune_rounded),
                // الإعدادات تأتي مع القائمة: بدونها لا نعرض قيماً غير حقيقية
                onPressed: ctl.meta['settings'] is Map ? _settings : null,
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final c = Map<String, dynamic>.from((ctl.meta['counts'] ?? {}) as Map);
              int n(String k) => (c[k] as num?)?.toInt() ?? 0;
              final loaded = c.isNotEmpty;
              return Column(
                children: [
                  FilterChips(
                    key: const Key('rt_filter'),
                    value: status,
                    options: [
                      ('open', 'مفتوحة', loaded ? n('pending') + n('approved') + n('received') : null),
                      for (final k in ['pending', 'approved', 'received', 'completed', 'rejected']) (k, returnStatus[k]!, loaded ? n(k) : null),
                      ('all', 'الكل', null),
                    ],
                    onChanged: (v) {
                      setState(() => status = v);
                      ctl.refresh();
                    },
                  ),
                  if (ctl.meta['settings'] is Map && ctl.meta['settings']['returns_enabled'] == false)
                    Container(
                      key: const Key('rt_off'),
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                      child: const Text('⚠️ طلبات الإرجاع مطفية، فالعملاء ما يقدرون يطلبون إرجاع الحين.', style: TextStyle(height: 1.5)),
                    ),
                ],
              );
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.assignment_return_outlined,
              itemBuilder: (context, r) => ReturnCard(request: r, onUpdate: () => _update(r)),
            ),
          ),
        ],
      ),
    );
  }
}

class ReturnCard extends StatelessWidget {
  const ReturnCard({super.key, required this.request, required this.onUpdate});

  final Map<String, dynamic> request;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final id = r['id'];
    final cs = Theme.of(context).colorScheme;
    final st = r['status'].toString();
    final c = r['customer'] is Map ? r['customer'] as Map : const {};
    final oid = (r['order_id'] as num?)?.toInt();
    final images = ((r['images'] ?? []) as List).map((e) => '$e').toList();
    final note = (r['note'] ?? '').toString();
    final adminNote = (r['admin_note'] ?? '').toString();
    return Card(
      key: Key('rt_$id'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StatusChip(r['type'].toString(), label: r['type_ar'].toString(), color: r['type'] == 'exchange' ? Brand.blue : Brand.orange, dense: true),
                const SizedBox(width: 6),
                StatusChip(st, label: (r['status_ar'] ?? returnStatus[st] ?? st).toString(), color: _statusColor[st], dense: true),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    Fmt.date(r['created_at']),
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.outline),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              key: Key('rt_order_$id'),
              onTap: oid == null ? null : () => push(context, OrderDetailScreen(orderId: oid)),
              child: Row(
                children: [
                  Icon(Icons.receipt_long_rounded, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'طلب #${r['number'] ?? ''}${(c['name'] ?? '').toString().isEmpty ? '' : ' — ${c['name']}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary),
                    ),
                  ),
                  if (r['order_total'] != null) Text(Fmt.money(r['order_total'] as num?), style: const TextStyle(fontSize: 12.5)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text('السبب: ${r['reason_ar'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
            if (note.isNotEmpty) Text('«$note»', style: const TextStyle(height: 1.5)),
            const SizedBox(height: 4),
            for (final i in ((r['items'] ?? []) as List).cast<Map>()) Text('• ${i['name']} × ${i['qty']}', style: const TextStyle(height: 1.5)),
            if (images.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (n, u) in images.indexed)
                      InkWell(
                        key: Key('rt_img_${id}_$n'),
                        onTap: () => push(context, PhotosView(urls: images, initial: n)),
                        child: NetImage(u, size: 72),
                      ),
                  ],
                ),
              ),
            if (adminNote.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Brand.green.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
                child: Text('ملاحظتك للعميل: $adminNote', style: const TextStyle(height: 1.5)),
              ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(key: Key('rt_edit_$id'), onPressed: onUpdate, icon: const Icon(Icons.edit_note_rounded), label: const Text('رد وتحديث الحالة')),
          ],
        ),
      ),
    );
  }
}

/// صور العميل بحجم كامل مع التكبير
class PhotosView extends StatelessWidget {
  const PhotosView({super.key, required this.urls, this.initial = 0});

  final List<String> urls;
  final int initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
    body: PageView(
      controller: PageController(initialPage: initial),
      children: [
        for (final u in urls)
          InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: Image.network(
                apiOf(context).absolute(u),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 60),
              ),
            ),
          ),
      ],
    ),
  );
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.request});

  final Map<String, dynamic> request;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  late String status = widget.request['status'].toString();
  late final note = TextEditingController(text: (widget.request['admin_note'] ?? '').toString());
  bool notify = true;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final r = await run(apiOf(context).put('admin/returns/${widget.request['id']}', {'status': status, 'admin_note': note.text.trim(), 'notify': notify}));
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final exchange = widget.request['type'] == 'exchange';
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('طلب ${widget.request['type_ar']} للطلب #${widget.request['number'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final e in returnStatus.entries) ChoiceChip(key: Key('rt_st_${e.key}'), label: Text(e.value), selected: status == e.key, onSelected: (_) => setState(() => status = e.key)),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('rt_note'),
            controller: note,
            minLines: 2,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(labelText: 'ملاحظة للعميل (اختياري)', hintText: 'مثال: أرسل المنتج للمحل خلال 3 أيام'),
          ),
          SwitchListTile.adaptive(
            key: const Key('rt_notify'),
            contentPadding: EdgeInsets.zero,
            title: const Text('إشعار العميل'),
            subtitle: const Text('في التطبيق وعلى البريد'),
            value: notify,
            onChanged: (v) => setState(() => notify = v),
          ),
          Container(
            key: const Key('rt_warn'),
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
            child: Text(
              exchange ? '⚠️ تغيير الحالة هنا للمتابعة فقط: ما يغيّر المخزون. إذا رجع المنتج أو طلع بديله، عدّل الكمية من صفحة المنتج.' : '⚠️ تغيير الحالة هنا للمتابعة فقط: ما يرجّع الكمية للمخزون ولا المبلغ للعميل.\n• رجع الطلب كامل: غيّر حالة الطلب نفسه إلى «مسترجع» وترجع كميته.\n• رجع جزء منه: زيد الكمية من صفحة المنتج.',
              style: const TextStyle(height: 1.5, fontSize: 13),
            ),
          ),
          BusyButton(key: const Key('rt_save'), label: 'حفظ', icon: Icons.check_rounded, onPressed: _save),
        ],
      ),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  const _SettingsSheet({required this.settings});

  final Map<String, dynamic> settings;

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late bool cancel = widget.settings['customer_cancel'] != false;
  late bool returns = widget.settings['returns_enabled'] != false;
  late final days = TextEditingController(text: '${widget.settings['returns_days'] ?? 14}');

  @override
  void dispose() {
    days.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final n = int.tryParse(NumInput.norm(days.text.trim()));
    if (n == null || n < 1 || n > 365) {
      toast('مدة الإرجاع من 1 إلى 365 يوم.', error: true);
      return;
    }
    final r = await run(apiOf(context).put('admin/returns-settings', {'customer_cancel': cancel, 'returns_enabled': returns, 'returns_days': n}));
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('إعدادات الإلغاء والإرجاع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        SwitchListTile.adaptive(
          key: const Key('rt_set_cancel'),
          contentPadding: EdgeInsets.zero,
          title: const Text('العميل يقدر يلغي طلبه'),
          subtitle: const Text('قبل التجهيز فقط، والكمية ترجع للمخزون تلقائياً'),
          value: cancel,
          onChanged: (v) => setState(() => cancel = v),
        ),
        SwitchListTile.adaptive(
          key: const Key('rt_set_returns'),
          contentPadding: EdgeInsets.zero,
          title: const Text('العميل يقدر يطلب إرجاع أو استبدال'),
          subtitle: const Text('بعد اكتمال الطلب، وأنت تراجعه هنا'),
          value: returns,
          onChanged: (v) => setState(() => returns = v),
        ),
        TextField(
          key: const Key('rt_set_days'),
          controller: days,
          keyboardType: TextInputType.number,
          inputFormatters: numFmt(TextInputType.number),
          decoration: const InputDecoration(labelText: 'مدة الإرجاع بعد اكتمال الطلب', suffixText: 'يوم'),
        ),
        const SizedBox(height: 16),
        BusyButton(key: const Key('rt_set_save'), label: 'حفظ', icon: Icons.check_rounded, onPressed: _save),
      ],
    ),
  );
}
