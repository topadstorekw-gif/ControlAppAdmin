import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../widgets/common.dart';

/// النسخ الاحتياطي (المالك): عرض النسخ وإنشاء نسخة جديدة
class BackupsScreen extends StatefulWidget {
  const BackupsScreen({super.key});

  @override
  State<BackupsScreen> createState() => _BackupsScreenState();
}

class _BackupsScreenState extends State<BackupsScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/backups');

  static String size(num? b) {
    final v = (b ?? 0).toDouble();
    if (v > 1 << 30) return '${(v / (1 << 30)).toStringAsFixed(1)} GB';
    if (v > 1 << 20) return '${(v / (1 << 20)).toStringAsFixed(1)} MB';
    return '${(v / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('backups'))),
      body: body((d) {
        final list = ((d['backups'] ?? []) as List).cast<Map>();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ar
                        ? 'النسخة تشمل قاعدة البيانات والصور المرفوعة (${size(d['uploads_size'] as num?)}). المساحة المتاحة: ${size(d['free_space'] as num?)}'
                        : 'Includes database and uploads (${size(d['uploads_size'] as num?)}). Free space: ${size(d['free_space'] as num?)}',
                  ),
                  const SizedBox(height: 12),
                  BusyButton(
                    label: ar ? 'إنشاء نسخة احتياطية الآن' : 'Create backup now',
                    icon: Icons.backup_rounded,
                    onPressed: () async {
                      final pw = await promptText(context, ar ? 'كلمة مرور لتشفير النسخة (اختياري)' : 'Encryption password (optional)');
                      if (pw == null || !context.mounted) return;
                      final r = await run(apiOf(context).post('admin/backups', {if (pw.isNotEmpty) 'password': pw}));
                      if (r != null) setState(() => data = r);
                    },
                  ),
                ],
              ),
            ),
            SectionCard(
              title: ar ? 'النسخ المحفوظة على السيرفر' : 'Saved backups',
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 6),
              child: list.isEmpty
                  ? Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('empty')))
                  : Column(
                      children: [
                        for (final b in list)
                          ListTile(
                            leading: Icon(b['encrypted'] == true ? Icons.lock_rounded : Icons.archive_outlined),
                            title: Text(b['name'].toString(), style: const TextStyle(fontSize: 13)),
                            subtitle: Text('${size(b['size'] as num?)} · ${Fmt.date(b['created_at'], ar: ar)}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () async {
                                if (await confirm(context, '${context.tr('delete')} ${b['name']}؟', danger: true) && context.mounted) {
                                  if (await run(apiOf(context).delete('admin/backups/${b['name']}')) != null) reload();
                                }
                              },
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
