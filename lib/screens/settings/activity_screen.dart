import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/l10n.dart';
import '../../core/nav.dart';
import '../../widgets/common.dart';
import 'ip_blocks_screen.dart';

/// النشاط المباشر: الزوار الآن، الزيارات اليوم، آخر الأحداث (يتحدث كل 10 ثوانٍ)
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> with Loader {
  Timer? timer;

  @override
  Future<Map<String, dynamic>> fetch() => apiOf(context).get('admin/activity/live');

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 10), (_) => reload());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('activity')),
        actions: [
          IconButton(key: const Key('act_log'), tooltip: context.tr('activity_log'), icon: const Icon(Icons.history_rounded), onPressed: () => push(context, const ActivityLogScreen())),
          IconButton(key: const Key('act_blocks'), tooltip: context.tr('ip_blocks'), icon: const Icon(Icons.block_rounded), onPressed: () => push(context, const IpBlocksScreen())),
        ],
      ),
      body: body((d) {
        final k = Map<String, dynamic>.from((d['kpis'] ?? {}) as Map);
        final feed = ((d['feed'] ?? []) as List).cast<Map>();
        Widget kpi(String label, dynamic v, IconData icon, Color c) => Expanded(
          child: Card(
            margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Icon(icon, color: c),
                  const SizedBox(height: 4),
                  Text('${v ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
          ),
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 30),
          children: [
            Row(
              children: [
                kpi(ar ? 'زوار الآن' : 'Online now', k['active_visitors'], Icons.circle, Colors.green),
                kpi(ar ? 'عملاء الآن' : 'Customers now', k['active_customers'], Icons.person, Colors.blue),
                kpi(ar ? 'زيارات اليوم' : 'Visits today', k['visits_today'], Icons.travel_explore, Colors.teal),
              ],
            ),
            Row(
              children: [
                kpi(ar ? 'مشاهدات اليوم' : 'Views today', k['views_today'], Icons.visibility_outlined, Colors.indigo),
                kpi(ar ? 'إضافة للسلة' : 'Add to cart', k['cart_today'], Icons.add_shopping_cart, Colors.orange),
                kpi(ar ? 'محاولات محظورة' : 'Blocked', k['blocked_today'], Icons.block, Colors.red),
              ],
            ),
            const SizedBox(height: 8),
            Card(
              margin: const EdgeInsets.all(4),
              child: Column(
                children: [
                  for (final e in feed)
                    ListTile(
                      dense: true,
                      onTap: (e['ip'] ?? '').toString().isEmpty ? null : () => showIpSheet(context, e['ip'].toString(), blocked: e['blocked'] == true, onChanged: reload),
                      leading: Icon(activityIcon(e['group']?.toString()), size: 20),
                      title: Text('${e['type_ar'] ?? e['type']}${(e['label'] ?? '').toString().isNotEmpty ? ' · ${e['label']}' : ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        [e['customer']?['name'], e['ip'], e['device'], Fmt.ago(e['at'], ar: ar)].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
