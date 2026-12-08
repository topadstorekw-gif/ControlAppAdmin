import 'package:material_ui/material_ui.dart';

import '../../core/l10n.dart';
import '../../widgets/common.dart';

/// تحديث قاعدة البيانات بعد رفع نسخة جديدة من المتجر (المالك) — نفس زر «تحديث الآن» في لوحة الويب
class SystemScreen extends StatefulWidget {
  const SystemScreen({super.key});

  @override
  State<SystemScreen> createState() => _SystemScreenState();
}

class _SystemScreenState extends State<SystemScreen> with Loader {
  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/system/status');

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('system'))),
      body: body((d) {
        final pending = ((d['pending'] ?? []) as List).cast<String>();
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            SectionCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(pending.isEmpty ? Icons.verified_rounded : Icons.system_update_rounded, size: 56, color: pending.isEmpty ? Colors.green : Colors.orange),
                  const SizedBox(height: 10),
                  Text(
                    pending.isEmpty ? (ar ? 'قاعدة البيانات محدّثة.' : 'Database is up to date.') : (ar ? 'يوجد ${pending.length} تحديث لقاعدة البيانات:' : '${pending.length} pending updates:'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  for (final p in pending) Text(p, textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11.5)),
                  if (pending.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    BusyButton(
                      label: ar ? 'تحديث الآن' : 'Update now',
                      icon: Icons.play_arrow_rounded,
                      onPressed: () async {
                        if (await confirm(context, ar ? 'تشغيل تحديث قاعدة البيانات الآن؟' : 'Run database update now?') && context.mounted) {
                          if (await run(apiOf(context).post('admin/system/migrate')) != null) reload();
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
