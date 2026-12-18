import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'products_screen.dart';

/// أسئلة المنتجات (مثل لوحة الويب #questions، public/js/dashboard-questions.js):
/// GET admin/questions?status=pending|published|hidden|all&q&page ← {questions, counts, pages, enabled}
/// PUT admin/questions/{id} {answer} (الرد ينشر السؤال ويوصل العميل إشعار) أو {status: hidden|published}، DELETE admin/questions/{id}
const questionStatus = {'pending': 'بانتظار الرد', 'published': 'منشور', 'hidden': 'مخفي'};
const _questionColor = {'pending': Brand.amber, 'published': Brand.green, 'hidden': Brand.slate};

class QuestionsScreen extends StatefulWidget {
  const QuestionsScreen({super.key});

  @override
  State<QuestionsScreen> createState() => _QuestionsScreenState();
}

class _QuestionsScreenState extends State<QuestionsScreen> {
  String status = 'pending';
  String q = '';
  late final PagedController ctl;

  @override
  void initState() {
    super.initState();
    ctl = PagedController((page) => apiOf(context).get('admin/questions', {'page': page, 'status': status, 'q': q}), key: 'questions');
  }

  Future<void> _after(Map<String, dynamic>? r) async {
    if (r != null) await ctl.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أسئلة المنتجات')),
      body: Column(
        children: [
          SearchField(
            hint: 'ابحث في السؤال أو اسم المنتج',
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
              return Column(
                children: [
                  FilterChips(
                    key: const Key('qa_filter'),
                    value: status,
                    options: [
                      ('pending', questionStatus['pending']!, n('pending')),
                      ('published', questionStatus['published']!, n('published')),
                      ('hidden', questionStatus['hidden']!, n('hidden')),
                      ('all', 'الكل', null),
                    ],
                    onChanged: (v) {
                      setState(() => status = v);
                      ctl.refresh();
                    },
                  ),
                  if (ctl.meta['enabled'] == false)
                    Container(
                      key: const Key('qa_off'),
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                      child: const Text('⚠️ الأسئلة مطفية في المتجر، فالعملاء ما يقدرون يسألون الحين. تشغيلها من لوحة الويب.', style: TextStyle(height: 1.5)),
                    ),
                ],
              );
            },
          ),
          Expanded(
            child: PagedList(
              controller: ctl,
              emptyIcon: Icons.forum_outlined,
              itemBuilder: (context, r) => QuestionCard(question: r, onDone: _after),
            ),
          ),
        ],
      ),
    );
  }
}

/// نافذة كتابة الجواب: فارغ = لا شيء
Future<String?> answerDialog(BuildContext context, {String initial = ''}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(initial.isEmpty ? 'رد ونشر' : 'تعديل الجواب'),
      content: TextField(
        key: const Key('qa_answer'),
        controller: ctl,
        autofocus: true,
        minLines: 3,
        maxLines: 6,
        maxLength: 2000,
        decoration: const InputDecoration(hintText: 'اكتب الجواب — يُنشر مع السؤال في صفحة المنتج ويوصل العميل إشعار'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        FilledButton(
          key: const Key('qa_answer_ok'),
          onPressed: () {
            if (ctl.text.trim().isEmpty) {
              toast('اكتب الجواب أولاً.', error: true);
              return;
            }
            Navigator.pop(c, ctl.text.trim());
          },
          child: Text(initial.isEmpty ? 'رد ونشر' : 'حفظ الجواب'),
        ),
      ],
    ),
  );
}

class QuestionCard extends StatelessWidget {
  const QuestionCard({super.key, required this.question, required this.onDone});

  final Map<String, dynamic> question;
  final Future<void> Function(Map<String, dynamic>?) onDone;

  @override
  Widget build(BuildContext context) {
    final r = question;
    final id = r['id'];
    final api = apiOf(context);
    final cs = Theme.of(context).colorScheme;
    final st = (r['status'] ?? 'pending').toString();
    final answer = (r['answer'] ?? '').toString();
    final pid = (r['product_id'] as num?)?.toInt();
    final customer = (r['customer'] ?? '').toString();
    return Card(
      key: Key('qa_$id'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                StatusChip(st, label: questionStatus[st] ?? st, color: _questionColor[st], dense: true),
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
              key: Key('qa_product_$id'),
              onTap: pid == null ? null : () => push(context, ProductDetailScreen(productId: pid)),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      (r['product'] ?? '').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: cs.primary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text('س: ${r['question'] ?? ''}', style: const TextStyle(fontSize: 15, height: 1.5)),
            const SizedBox(height: 4),
            Text('يظهر باسم: ${r['name'] ?? ''}${customer.isEmpty ? '' : ' · العميل: $customer'}', style: TextStyle(fontSize: 12, color: cs.outline)),
            if (answer.isNotEmpty)
              Container(
                key: Key('qa_reply_$id'),
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Brand.green.withValues(alpha: .10), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'جواب المتجر · ${Fmt.date(r['answered_at'])}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Brand.green),
                    ),
                    const SizedBox(height: 4),
                    Text(answer, style: const TextStyle(height: 1.5)),
                  ],
                ),
              ),
            const Divider(height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: [
                FilledButton.tonalIcon(
                  key: Key('qa_answer_btn_$id'),
                  onPressed: () async {
                    final a = await answerDialog(context, initial: answer);
                    if (a == null) return;
                    onDone(await run(api.put('admin/questions/$id', {'answer': a})));
                  },
                  icon: Icon(answer.isEmpty ? Icons.reply_rounded : Icons.edit_rounded),
                  label: Text(answer.isEmpty ? 'رد ونشر' : 'تعديل الجواب'),
                ),
                if (st != 'hidden') OutlinedButton(key: Key('qa_hide_$id'), onPressed: () async => onDone(await run(api.put('admin/questions/$id', {'status': 'hidden'}))), child: const Text('إخفاء')),
                if (st == 'hidden' && answer.isNotEmpty)
                  OutlinedButton(key: Key('qa_show_$id'), onPressed: () async => onDone(await run(api.put('admin/questions/$id', {'status': 'published'}))), child: const Text('إظهار')),
                IconButton(
                  key: Key('qa_delete_$id'),
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  onPressed: () async {
                    if (await confirm(context, 'حذف هذا السؤال نهائياً؟', ok: 'حذف', danger: true)) onDone(await run(api.delete('admin/questions/$id')));
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
