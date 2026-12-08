import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/session.dart';
import '../core/sync.dart';
import '../widgets/common.dart';
import 'orders_screen.dart';
import 'products_screen.dart';

class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  String status = 'pending';
  String q = '';
  late final PagedController ctl;

  @override
  void initState() {
    super.initState();
    ctl = PagedController((page) => apiOf(context).get('admin/reviews', {'page': page, 'status': status, 'q': q}), key: 'reviews');
  }

  Future<void> _after(Map<String, dynamic>? r) async {
    if (r == null) return;
    await ctl.refresh();
    if (mounted) context.read<SyncState>().sync();
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.watch<Session>().can('reviews_manage');
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('reviews'))),
      body: Column(
        children: [
          SearchField(
            hint: context.tr('search'),
            onChanged: (v) {
              q = v;
              ctl.refresh();
            },
          ),
          ListenableBuilder(
            listenable: ctl,
            builder: (context, _) {
              final c = Map<String, dynamic>.from((ctl.meta['counts'] ?? {}) as Map);
              int? n(String k) => (c[k] as num?)?.toInt();
              return FilterChips(
                value: status,
                options: [
                  ('pending', context.tr('pending'), n('pending')),
                  ('approved', context.tr('approved'), n('approved')),
                  ('rejected', context.tr('rejected'), n('rejected')),
                  ('all', context.tr('all'), n('all')),
                ],
                onChanged: (v) {
                  setState(() => status = v);
                  ctl.refresh();
                },
              );
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.star_outline_rounded,
              itemBuilder: (context, r) => _ReviewCard(review: r, canManage: canManage, onDone: _after),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review, required this.canManage, required this.onDone});

  final Map<String, dynamic> review;
  final bool canManage;
  final Future<void> Function(Map<String, dynamic>?) onDone;

  @override
  Widget build(BuildContext context) {
    final r = review;
    final ar = context.l.isAr;
    final api = apiOf(context);
    final rating = (r['rating'] as num?)?.toInt() ?? 0;
    final product = Map<String, dynamic>.from((r['product'] ?? {}) as Map);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: product['id'] == null ? null : () => push(context, ProductDetailScreen(productId: (product['id'] as num).toInt())),
              child: Row(
                children: [
                  NetImage(product['image']?.toString(), size: 40),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      product['name']?.toString() ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  StatusChip(r['status'].toString(), label: context.tr(r['status'].toString()), dense: true),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 1; i <= 5; i++) Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF59E0B), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${r['customer_name'] ?? r['author'] ?? ''} · ${Fmt.ago(r['created_at'], ar: ar)}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            if ((r['title'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(r['title'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            if ((r['body'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(r['body'].toString())),
            if (r['order'] is Map)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => push(context, OrderDetailScreen(orderId: (r['order']['id'] as num).toInt())),
                  icon: const Icon(Icons.verified_rounded, size: 16, color: Colors.green),
                  label: Text('${ar ? 'مشترٍ مؤكد' : 'Verified buyer'} · #${r['order']['number']}'),
                ),
              ),
            if ((r['reject_reason'] ?? '').toString().isNotEmpty) Text('${context.tr('reject_reason')}: ${r['reject_reason']}', style: const TextStyle(color: Colors.red, fontSize: 12.5)),
            if ((r['reply'] ?? '').toString().isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .5), borderRadius: BorderRadius.circular(12)),
                child: Text('↩︎ ${r['reply']}'),
              ),
            if (canManage) ...[
              const Divider(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.end,
                children: [
                  if (r['status'] != 'approved')
                    FilledButton.tonalIcon(
                      onPressed: () async => onDone(await run(api.post('admin/reviews/${r['id']}/status', {'status': 'approved'}))),
                      icon: const Icon(Icons.check_rounded),
                      label: Text(context.tr('approve')),
                    ),
                  if (r['status'] != 'rejected')
                    OutlinedButton.icon(
                      onPressed: () async {
                        final reason = await promptText(context, context.tr('reject_reason'));
                        if (reason == null) return;
                        onDone(await run(api.post('admin/reviews/${r['id']}/status', {'status': 'rejected', 'reason': reason})));
                      },
                      icon: const Icon(Icons.close_rounded),
                      label: Text(context.tr('reject')),
                    ),
                  IconButton(
                    tooltip: context.tr('reply'),
                    icon: const Icon(Icons.reply_rounded),
                    onPressed: () async {
                      final reply = await promptText(context, context.tr('reply'), initial: (r['reply'] ?? '').toString(), maxLines: 4);
                      if (reply == null) return;
                      onDone(await run(api.post('admin/reviews/${r['id']}/reply', {'reply': reply})));
                    },
                  ),
                  IconButton(
                    tooltip: context.tr('delete'),
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                    onPressed: () async {
                      if (await confirm(context, '${context.tr('delete')}؟', danger: true)) onDone(await run(api.delete('admin/reviews/${r['id']}')));
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
