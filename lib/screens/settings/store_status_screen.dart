import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/session.dart';
import '../../core/sync.dart';
import '../../widgets/common.dart';

/// فتح وإغلاق المتجر ووضع الصيانة وإيقاف الشراء
class StoreStatusScreen extends StatefulWidget {
  const StoreStatusScreen({super.key});

  @override
  State<StoreStatusScreen> createState() => _StoreStatusScreenState();
}

class _StoreStatusScreenState extends State<StoreStatusScreen> with Loader {
  final siteMsg = TextEditingController();
  final buyMsg = TextEditingController();
  bool site = true;
  bool buy = true;

  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await apiOf(context).get('admin/settings');
    final st = Map<String, dynamic>.from((r['store_status'] ?? {}) as Map);
    site = st['site_enabled'] != false;
    buy = st['purchase_enabled'] != false;
    siteMsg.text = (st['site_message'] ?? '').toString();
    buyMsg.text = (st['purchase_message'] ?? '').toString();
    return r;
  }

  Future<void> _save({bool? siteV, bool? buyV}) async {
    final r = await run(
      apiOf(context).put('store-status', {'site_enabled': siteV ?? site, 'site_message': siteMsg.text.trim(), 'purchase_enabled': buyV ?? buy, 'purchase_message': buyMsg.text.trim()}),
    );
    if (r != null && mounted) {
      final st = Map<String, dynamic>.from(r['store_status'] as Map);
      setState(() {
        site = st['site_enabled'] != false;
        buy = st['purchase_enabled'] != false;
      });
      context.read<SyncState>().sync();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = context.watch<Session>().can('store_status_edit');
    final color = !site ? const Color(0xFFDC2626) : (!buy ? const Color(0xFFD97706) : const Color(0xFF16A34A));
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('store_status'))),
      body: body(
        (_) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 30),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  Icon(!site ? Icons.construction_rounded : (!buy ? Icons.remove_shopping_cart_rounded : Icons.storefront_rounded), size: 56, color: color),
                  const SizedBox(height: 10),
                  Text(
                    !site ? context.tr('store_closed') : (!buy ? context.tr('purchase_off') : context.tr('store_open')),
                    key: const Key('status_label'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
                  ),
                ],
              ),
            ),
            if (!canEdit) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(context.tr('read_only'))),
            SectionCard(
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    key: const Key('site_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('site_enabled'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(context.tr('site_enabled_sub')),
                    value: site,
                    onChanged: !canEdit
                        ? null
                        : (v) async {
                            if (!v && !await confirm(context, context.l.isAr ? 'إغلاق المتجر للزوار وتفعيل وضع الصيانة؟' : 'Close the store and enable maintenance mode?', danger: true)) return;
                            _save(siteV: v);
                          },
                  ),
                  TextField(
                    controller: siteMsg,
                    enabled: canEdit,
                    maxLines: 2,
                    maxLength: 300,
                    decoration: InputDecoration(labelText: context.tr('site_message')),
                  ),
                ],
              ),
            ),
            SectionCard(
              child: Column(
                children: [
                  SwitchListTile.adaptive(
                    key: const Key('buy_switch'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.tr('purchase_enabled'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(context.tr('purchase_enabled_sub')),
                    value: buy,
                    onChanged: !canEdit ? null : (v) => _save(buyV: v),
                  ),
                  TextField(
                    controller: buyMsg,
                    enabled: canEdit,
                    maxLines: 2,
                    maxLength: 300,
                    decoration: InputDecoration(labelText: context.tr('purchase_message')),
                  ),
                ],
              ),
            ),
            if (canEdit)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: BusyButton(label: context.tr('save'), icon: Icons.check_rounded, onPressed: () => _save()),
              ),
          ],
        ),
      ),
    );
  }
}
