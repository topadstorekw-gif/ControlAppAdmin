import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// شركات الشحن (احتياطي إن لم يرسلها الخادم في `carriers`)
const _fallbackCarriers = [
  {'code': 'courier', 'name': 'مندوب المتجر', 'auto_url': false},
  {'code': 'dhl', 'name': 'DHL', 'auto_url': true},
  {'code': 'aramex', 'name': 'أرامكس', 'auto_url': true},
  {'code': 'arabex', 'name': 'ارابكس', 'auto_url': false},
  {'code': 'fedex', 'name': 'فيديكس', 'auto_url': true},
  {'code': 'other', 'name': 'شركة شحن أخرى', 'auto_url': false},
];

IconData carrierIcon(String? c) => switch (c) {
  'courier' => Icons.delivery_dining_rounded,
  'other' => Icons.local_shipping_rounded,
  _ => Icons.flight_takeoff_rounded,
};

List<Map<String, dynamic>> carriersOf(Map<String, dynamic>? order) {
  final l = order?['carriers'];
  return [for (final c in (l is List && l.isNotEmpty ? l : _fallbackCarriers)) Map<String, dynamic>.from(c as Map)];
}

/// حقول معلومات الشحن (الشركة، الاسم، رقم التتبع، الرابط) — في تغيير الحالة إلى «تم الشحن» وفي بطاقة الشحن
class ShipmentForm {
  ShipmentForm([Map? s]) {
    carrier = s?['carrier']?.toString();
    name.text = carrier == 'other' ? (s?['carrier_name'] ?? '').toString() : '';
    number.text = (s?['tracking_number'] ?? '').toString();
    url.text = (s?['tracking_url_manual'] ?? '').toString();
  }

  String? carrier;
  final name = TextEditingController();
  final number = TextEditingController();
  final url = TextEditingController();

  Map<String, dynamic>? toJson() => carrier == null
      ? null
      : {
          'carrier': carrier,
          if (carrier == 'other') 'name': name.text.trim(),
          if (carrier != 'courier') 'number': number.text.trim(),
          if (carrier != 'courier' && url.text.trim().isNotEmpty) 'url': url.text.trim(),
        };

  void dispose() {
    name.dispose();
    number.dispose();
    url.dispose();
  }
}

class ShipmentFields extends StatefulWidget {
  const ShipmentFields({super.key, required this.form, required this.carriers, this.optional = false});

  final ShipmentForm form;
  final List<Map<String, dynamic>> carriers;
  final bool optional; // في تغيير الحالة: يمكن عدم اختيار شركة

  @override
  State<ShipmentFields> createState() => _ShipmentFieldsState();
}

class _ShipmentFieldsState extends State<ShipmentFields> {
  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final f = widget.form;
    final c = widget.carriers.where((e) => e['code'] == f.carrier).firstOrNull;
    final auto = c?['auto_url'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final x in widget.carriers)
              ChoiceChip(
                key: Key('carrier_${x['code']}'),
                avatar: Icon(carrierIcon(x['code']?.toString()), size: 18),
                label: Text(x['name'].toString()),
                selected: f.carrier == x['code'],
                onSelected: (sel) => setState(() => f.carrier = sel ? x['code'].toString() : (widget.optional ? null : f.carrier)),
              ),
          ],
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: f.carrier == null || f.carrier == 'courier'
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (f.carrier == 'other') ...[
                        TextField(
                          key: const Key('carrier_name'),
                          controller: f.name,
                          maxLength: 60,
                          decoration: InputDecoration(labelText: ar ? 'اسم شركة الشحن' : 'Carrier name', counterText: ''),
                        ),
                        const SizedBox(height: 10),
                      ],
                      TextField(
                        key: const Key('tracking_number'),
                        controller: f.number,
                        maxLength: 80,
                        textDirection: TextDirection.ltr,
                        autocorrect: false,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(labelText: ar ? 'رقم التتبع' : 'Tracking number', counterText: '', prefixIcon: const Icon(Icons.qr_code_2_rounded)),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('tracking_url'),
                        controller: f.url,
                        maxLength: 500,
                        keyboardType: TextInputType.url,
                        textDirection: TextDirection.ltr,
                        autocorrect: false,
                        decoration: InputDecoration(
                          labelText: ar ? 'رابط التتبع (اختياري)' : 'Tracking link (optional)',
                          counterText: '',
                          prefixIcon: const Icon(Icons.link_rounded),
                          helperText: auto
                              ? (ar ? 'يُنشأ الرابط تلقائياً من رقم التتبع — اكتب رابطاً فقط لتغييره' : 'Built automatically from the number')
                              : (ar ? 'هذه الشركة بدون رابط تلقائي: الصق رابط التتبع هنا' : 'Paste the tracking link here'),
                          helperMaxLines: 2,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// بطاقة «الشحن والتتبع» في تفاصيل الطلب
class ShipmentCard extends StatelessWidget {
  const ShipmentCard({super.key, required this.order, required this.onEdit, required this.canEdit});

  final Map<String, dynamic> order;
  final VoidCallback onEdit;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final s = order['shipment'] is Map ? Map<String, dynamic>.from(order['shipment'] as Map) : null;
    final cs = Theme.of(context).colorScheme;
    final url = s?['tracking_url']?.toString() ?? '';
    final number = s?['tracking_number']?.toString() ?? '';
    return SectionCard(
      title: ar ? 'الشحن والتتبع' : 'Shipping & tracking',
      icon: Icons.local_shipping_outlined,
      trailing: canEdit ? TextButton(key: const Key('edit_shipment'), onPressed: onEdit, child: Text(s == null ? (ar ? 'إضافة' : 'Add') : (ar ? 'تعديل' : 'Edit'))) : null,
      child: s == null
          ? Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: cs.outline),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(ar ? 'لم تُسجَّل معلومات الشحن بعد. أضف شركة الشحن ورقم التتبع ليظهر للعميل.' : 'No shipping info yet.', style: TextStyle(color: cs.outline)),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconBox(carrierIcon(s['carrier']?.toString()), color: Brand.teal, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((ar ? s['carrier_name'] : s['carrier_name_en'] ?? s['carrier_name']).toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                          if (number.isNotEmpty)
                            SelectableText(
                              number,
                              style: TextStyle(color: cs.outline, fontWeight: FontWeight.w600, letterSpacing: .5),
                            ),
                          if (s['is_courier'] == true && number.isEmpty) Text(ar ? 'التوصيل مع مندوب المتجر' : 'Delivered by store courier', style: TextStyle(color: cs.outline)),
                        ],
                      ),
                    ),
                    if (number.isNotEmpty)
                      IconButton(
                        tooltip: ar ? 'نسخ' : 'Copy',
                        icon: const Icon(Icons.copy_rounded, size: 20),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: number));
                          toast(ar ? 'تم نسخ رقم التتبع' : 'Copied');
                        },
                      ),
                  ],
                ),
                if (url.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('open_tracking'),
                    onPressed: () async {
                      final u = Uri.tryParse(url);
                      if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(Icons.travel_explore_rounded),
                    label: Text(ar ? 'تتبع الشحنة' : 'Track shipment'),
                  ),
                ],
              ],
            ),
    );
  }
}

/// تعديل معلومات الشحن: PUT admin/orders/{id}/shipment {shipment|null, notify}
class ShipmentSheet extends StatefulWidget {
  const ShipmentSheet({super.key, required this.order, required this.orderId});

  final Map<String, dynamic> order;
  final int orderId;

  @override
  State<ShipmentSheet> createState() => _ShipmentSheetState();
}

class _ShipmentSheetState extends State<ShipmentSheet> {
  late final form = ShipmentForm(widget.order['shipment'] as Map?);
  bool notify = false;

  @override
  void dispose() {
    form.dispose();
    super.dispose();
  }

  Future<void> _save({bool remove = false}) async {
    final r = await run(apiOf(context).put('admin/orders/${widget.orderId}/shipment', {'shipment': remove ? null : form.toJson(), 'notify': !remove && notify}));
    if (r != null && mounted) Navigator.pop(context, r);
  }

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    final has = widget.order['shipment'] is Map;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(ar ? 'طريقة الشحن' : 'Shipping method', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ShipmentFields(form: form, carriers: carriersOf(widget.order)),
            SwitchListTile.adaptive(
              key: const Key('ship_notify'),
              contentPadding: EdgeInsets.zero,
              value: notify,
              onChanged: (v) => setState(() => notify = v),
              title: Text(ar ? 'إرسال معلومات التتبع للعميل' : 'Send tracking to customer'),
              subtitle: Text(ar ? 'بالبريد وواتساب' : 'By email and WhatsApp'),
            ),
            const SizedBox(height: 6),
            BusyButton(key: const Key('save_shipment'), label: context.tr('save'), icon: Icons.check_rounded, onPressed: () => _save()),
            if (has) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('remove_shipment'),
                style: TextButton.styleFrom(foregroundColor: Brand.red),
                onPressed: () async {
                  if (await confirm(context, ar ? 'حذف معلومات الشحن؟' : 'Remove shipping info?')) await _save(remove: true);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(ar ? 'حذف معلومات الشحن' : 'Remove'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
