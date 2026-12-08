import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../widgets/common.dart';

/// إرسال إشعارات لعملاء تطبيق المتجر (أندرويد وآيفون) الآن أو بجدولة، وسجل الإشعارات
class CustomerPushScreen extends StatefulWidget {
  const CustomerPushScreen({super.key});

  @override
  State<CustomerPushScreen> createState() => _CustomerPushScreenState();
}

class _CustomerPushScreenState extends State<CustomerPushScreen> with Loader {
  final title = TextEditingController();
  final bodyCtl = TextEditingController();
  final link = TextEditingController();
  final image = TextEditingController();
  String target = 'all';
  DateTime? sendAt;

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/app-push');

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 60)), initialDate: now);
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (t == null) return;
    setState(() => sendAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('customer_push'))),
      body: body((d) {
        final dev = Map<String, dynamic>.from((d['devices'] ?? {}) as Map);
        final list = ((d['notifications'] ?? []) as List).cast<Map>();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            if (d['ready'] != true)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  ar
                      ? 'إشعارات تطبيق العملاء غير مفعّلة بعد (Firebase). تُضبط من لوحة الويب ← إشعارات التطبيق.'
                      : 'Customer app push (Firebase) is not configured yet. Set it up in the web dashboard.',
                  style: const TextStyle(color: Colors.orange),
                ),
              ),
            SectionCard(
              title: ar ? 'إشعار جديد' : 'New notification',
              icon: Icons.campaign_rounded,
              trailing: Text('📱 ${dev['ios'] ?? 0} · 🤖 ${dev['android'] ?? 0}', style: const TextStyle(fontSize: 12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: title,
                    maxLength: 120,
                    decoration: InputDecoration(labelText: ar ? 'العنوان' : 'Title'),
                  ),
                  TextField(
                    controller: bodyCtl,
                    maxLength: 500,
                    maxLines: 3,
                    decoration: InputDecoration(labelText: ar ? 'النص' : 'Message'),
                  ),
                  TextField(
                    controller: link,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'رابط (اختياري) مثل /deals أو /p/...' : 'Link (optional) e.g. /deals'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: image,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: ar ? 'رابط صورة (اختياري)' : 'Image URL (optional)'),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'all', label: Text(context.tr('all'))),
                      const ButtonSegment(value: 'ios', label: Text('iOS')),
                      const ButtonSegment(value: 'android', label: Text('Android')),
                    ],
                    selected: {target},
                    onSelectionChanged: (v) => setState(() => target = v.first),
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule_rounded),
                    title: Text(sendAt == null ? (ar ? 'إرسال الآن' : 'Send now') : Fmt.date(sendAt!.toUtc().toIso8601String(), ar: ar)),
                    trailing: sendAt == null
                        ? TextButton(onPressed: _pickTime, child: Text(ar ? 'جدولة' : 'Schedule'))
                        : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => sendAt = null)),
                  ),
                  BusyButton(
                    label: sendAt == null ? (ar ? 'إرسال' : 'Send') : (ar ? 'جدولة الإشعار' : 'Schedule'),
                    icon: Icons.send_rounded,
                    onPressed: () async {
                      if (title.text.trim().isEmpty || bodyCtl.text.trim().isEmpty) return;
                      if (sendAt == null && !await confirm(context, ar ? 'إرسال الإشعار لكل العملاء الآن؟' : 'Send to all customers now?')) return;
                      if (!context.mounted) return;
                      final r = await run(
                        apiOf(context).post('admin/app-push', {
                          'title': title.text.trim(),
                          'body': bodyCtl.text.trim(),
                          'link': link.text.trim(),
                          'image': image.text.trim(),
                          'target': target,
                          if (sendAt != null) 'send_at': sendAt!.toUtc().toIso8601String(),
                        }),
                      );
                      if (r != null) {
                        title.clear();
                        bodyCtl.clear();
                        link.clear();
                        image.clear();
                        setState(() => sendAt = null);
                        reload();
                      }
                    },
                  ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'السجل' : 'History',
              icon: Icons.history_rounded,
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: list.isEmpty
                  ? Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('empty')))
                  : Column(
                      children: [
                        for (final n in list)
                          ListTile(
                            title: Text(n['title'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              '${n['body']}\n${n['status']} · ${n['success'] ?? 0}/${n['total'] ?? 0} · ${Fmt.date(n['scheduled_at'] ?? n['sent_at'] ?? n['created_at'], ar: ar)}',
                              maxLines: 3,
                            ),
                            isThreeLine: true,
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) async {
                                final api = apiOf(context);
                                final r = v == 'cancel' ? await run(api.post('admin/app-push/${n['id']}/cancel')) : await run(api.delete('admin/app-push/${n['id']}'));
                                if (r != null) reload();
                              },
                              itemBuilder: (_) => [
                                if (n['status'] == 'scheduled') PopupMenuItem(value: 'cancel', child: Text(ar ? 'إلغاء الجدولة' : 'Cancel')),
                                PopupMenuItem(value: 'delete', child: Text(context.tr('delete'))),
                              ],
                            ),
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
