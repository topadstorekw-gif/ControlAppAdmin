import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/nav.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../catalog/product_images.dart';
import 'pos_core.dart';
import 'sales_screen.dart';
import 'scan_screen.dart';

/// الأجهزة المستعملة (systempos/used): مخفية من المتجر وتُباع من شاشة البيع. كل جهاز منتج بكمية وسيريالات وصورة اختيارية.
class UsedDevicesScreen extends StatefulWidget {
  const UsedDevicesScreen({super.key});

  @override
  State<UsedDevicesScreen> createState() => _UsedDevicesScreenState();
}

class _UsedDevicesScreenState extends State<UsedDevicesScreen> with Loader {
  String status = 'in', q = '';
  final search = TextEditingController();

  @override
  Future<Map<String, dynamic>> fetch() => Pos.get(context, 'used', {'status': status, 'q': q});

  Future<void> _open([Map<String, dynamic>? d]) async {
    final r = await push(context, UsedDeviceEditor(device: d));
    if (r != null) reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الأجهزة المستعملة')),
    floatingActionButton: FloatingActionButton.extended(key: const Key('used_add'), onPressed: () => _open(), icon: const Icon(Icons.add_rounded), label: const Text('جهاز مستعمل')),
    body: body((d) {
      final list = listOf(d['devices']);
      final s = mapOf(d['summary']);
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  _stat('بالمخزون', '${s['count'] ?? 0}', Brand.teal),
                  if (s.containsKey('capital')) _stat('رأس المال', moneyShort(s['capital']), Brand.orange),
                  _stat('قيمة البيع', moneyShort(s['sell']), Brand.green),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: TextField(
                key: const Key('used_search'),
                controller: search,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) {
                  q = v.trim();
                  reload();
                },
                onChanged: (v) {
                  if (v.isEmpty && q.isNotEmpty) {
                    q = '';
                    reload();
                  }
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'بحث بالاسم أو IMEI / السيريال (حتى المباع)',
                  isDense: true,
                  suffixIcon: IconButton(
                    tooltip: 'مسح بالكاميرا',
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    onPressed: () async {
                      final c = await scanCode(context, title: 'امسح السيريال');
                      if (c == null) return;
                      search.text = c;
                      q = c;
                      reload();
                    },
                  ),
                ),
              ),
            ),
            FilterChips(
              key: const Key('used_status'),
              options: const [('in', 'بالمخزون', null), ('sold', 'مباعة', null), ('all', 'الكل', null)],
              value: status,
              onChanged: (v) {
                setState(() => status = v);
                reload();
              },
            ),
            if (q.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text('نتائج «$q» في كل الأجهزة (المتوفرة والمباعة)', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
              ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyView(icon: Icons.phone_android_rounded, text: q.isEmpty ? 'لا توجد أجهزة مستعملة' : 'ما لقيت جهاز بهذا الرقم'),
              ),
            for (final x in list) _card(x),
          ],
        ),
      );
    }),
  );

  Widget _stat(String label, String value, Color color) => Expanded(
    child: Container(
      margin: const EdgeInsetsDirectional.only(end: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(fontSize: 16, color: color, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _card(Map<String, dynamic> x) {
    final cs = Theme.of(context).colorScheme;
    final sold = (x['sold'] as List?) ?? [];
    final avail = (x['available'] as List?) ?? [];
    final stock = n(x['stock']).toInt();
    final soldIn = mapOf(x['sold_in']);
    final match = ((x['match'] as List?) ?? []).map((e) => e.toString()).toList();
    final wm = n(x['warranty_months']).toInt();
    return Card(
      key: Key('used_${x['id']}'),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _open(x),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NetImage(x['image']?.toString(), size: 54),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      x['name'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    const SizedBox(height: 2),
                    if (wm > 0) Padding(padding: const EdgeInsets.only(bottom: 2), child: _sn('🛡️ ضمان ${warrantyText(wm)}', Brand.purple)),
                    // الباركود (يضبطه المتجر من أول سيريال) — ضغطة تنسخه
                    if ((x['barcode'] ?? '').toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: InkWell(
                          key: Key('used_barcode_${x['id']}'),
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: x['barcode'].toString()));
                            toast('تم نسخ الباركود');
                          },
                          child: _sn('▮▯▮ باركود ${x['barcode']}', Brand.navy),
                        ),
                      ),
                    Text(
                      [if ((x['ram'] ?? '').toString().isNotEmpty) 'رام ${x['ram']}', 'الكمية $stock', if (x['cost'] != null) 'الشراء ${moneyShort(x['cost'])}', x['date'] ?? ''].join(' · '),
                      style: TextStyle(fontSize: 12, color: cs.outline),
                    ),
                    if (avail.isNotEmpty || sold.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final sn in avail.take(4)) _sn(sn.toString(), Brand.teal),
                          for (final sn in sold.take(3)) _soldChip(sn.toString(), soldIn[sn.toString()]),
                          if (avail.length > 4) _sn('+${avail.length - 4}', cs.outline),
                        ],
                      ),
                    ],
                    // نتيجة البحث بالـ IMEI: الرقم وحالته (متوفر / مباع ← فاتورة البيع)
                    for (final sn in match)
                      Container(
                        key: Key('used_match_$sn'),
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.search_rounded, size: 16),
                                const SizedBox(width: 4),
                                Text(
                                  sn,
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                                ),
                              ],
                            ),
                            soldIn[sn] is Map
                                ? _soldChip(sn, soldIn[sn], label: 'مباع ← فاتورة #${(soldIn[sn] as Map)['number']}')
                                : sold.contains(sn)
                                ? _sn('مباع', Brand.red)
                                : _sn('متوفر بالمخزون', Brand.teal),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    money(x['price']),
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Brand.green),
                  ),
                  if (stock <= 0)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: Brand.red.withValues(alpha: .12), borderRadius: BorderRadius.circular(6)),
                      child: const Text(
                        'مباع',
                        style: TextStyle(color: Brand.red, fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// سيريال مباع: ضغطة تفتح فاتورة البيع
  Widget _soldChip(String sn, Object? sale, {String? label}) {
    final id = sale is Map ? (sale['id'] as num?)?.toInt() : null;
    final chip = _sn(label ?? '$sn ✓ مباع', Brand.red);
    if (id == null) return chip;
    return InkWell(
      key: Key('used_sale_$sn'),
      onTap: () => push(context, SaleDetailScreen(id: id)),
      child: chip,
    );
  }

  Widget _sn(String t, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(6)),
    child: Text(
      t,
      textDirection: TextDirection.ltr,
      style: TextStyle(fontSize: 11, color: c, fontWeight: FontWeight.w600),
    ),
  );
}

/// إضافة/تعديل جهاز مستعمل: الاسم، الرام، سعر الشراء، سعر البيع، الكمية، السيريالات (مسح بالكاميرا)، صورة (تصوير/من الصور ← admin/media)
class UsedDeviceEditor extends StatefulWidget {
  const UsedDeviceEditor({super.key, this.device});

  final Map<String, dynamic>? device;

  @override
  State<UsedDeviceEditor> createState() => _UsedDeviceEditorState();
}

/// للاختبارات: بديل الماسح (الصورة: `mediaDevicePicker` في product_images)
@visibleForTesting
Future<String?> Function(BuildContext context)? usedScanner;

class _UsedDeviceEditorState extends State<UsedDeviceEditor> {
  late final d = widget.device;
  late final name = TextEditingController(text: d?['name']?.toString() ?? '');
  late final ram = TextEditingController(text: d?['ram']?.toString() ?? '');
  late final cost = TextEditingController(text: d?['cost'] == null ? '' : '${d!['cost']}');
  late final price = TextEditingController(text: d?['price'] == null ? '' : '${d!['price']}');
  late final qty = TextEditingController(text: '${d?['stock'] ?? 1}');
  late final serials = TextEditingController(text: ((d?['serials'] as List?) ?? []).join('\n'));
  late bool warranty = n(d?['warranty_months']) > 0;
  late final months = TextEditingController(text: n(d?['warranty_months']) > 0 ? '${d!['warranty_months']}' : '');
  int? mediaId;
  String? preview; // رابط الصورة المختارة/المرفوعة
  bool removeImage = false, busy = false, uploading = false;
  Map<String, dynamic> errors = {};

  int get snCount => serials.text.split(RegExp(r'[\n,،]+')).where((s) => s.trim().isNotEmpty).length;

  Future<void> _scan() async {
    final c = await (usedScanner ?? (ctx) => scanCode(ctx, title: 'امسح السيريال / IMEI'))(context);
    if (c == null || c.isEmpty || !mounted) return;
    final lines = serials.text.split('\n').where((s) => s.trim().isNotEmpty).toList();
    if (lines.contains(c)) {
      toast('السيريال موجود مسبقاً.', error: true);
      return;
    }
    setState(() {
      serials.text = [...lines, c].join('\n');
      // الكمية تتبع عدد السيريالات عند الإضافة
      if (d == null && snCount > (int.tryParse(qty.text) ?? 0)) qty.text = '$snCount';
    });
  }

  /// صورة الجهاز: تصوير / من صور الجوال (← اختيار مجلد ثم رفع) / من مكتبة الصور (المجلدات)
  Future<void> _pickImage() async {
    final source = await chooseImageSource(context, cameraLabel: 'تصوير الجهاز', multi: false, canRemove: mediaId != null || (d?['image'] != null && !removeImage));
    if (source == null || !mounted) return;
    if (source == 'remove') {
      setState(() {
        mediaId = null;
        preview = null;
        removeImage = true;
      });
      return;
    }
    final got = await obtainMedia(context, source, multi: false, max: 1, alt: name.text.trim(), onStart: (_) => setState(() => uploading = true));
    if (!mounted) return;
    setState(() {
      uploading = false;
      if (got.isNotEmpty) {
        mediaId = n(got.first['id']).toInt();
        preview = (got.first['thumb'] ?? got.first['url'])?.toString() ?? '';
        removeImage = false;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      errors = {};
    });
    final body = {
      'name': name.text.trim(),
      'ram': ram.text.trim(),
      'cost': dbl(cost.text) ?? cost.text.trim(),
      'price': dbl(price.text) ?? price.text.trim(),
      'qty': int.tryParse(NumInput.norm(qty.text.trim())) ?? qty.text.trim(),
      'serials': serials.text.trim(),
      // الضمان: مطفي = لا يظهر في الفاتورة (IMEI يظهر دائماً)، مع التشغيل المدة بالأشهر إلزامية
      'warranty': warranty,
      if (warranty) 'warranty_months': int.tryParse(NumInput.norm(months.text.trim())) ?? months.text.trim(),
      'media_id': ?mediaId,
      if (removeImage && mediaId == null) 'remove_image': true,
    };
    try {
      final r = await Pos.post(context, d == null ? 'used' : 'used/${d!['id']}', body);
      toast(r['message']?.toString() ?? 'تم الحفظ.');
      if (mounted) Navigator.pop(context, mapOf(r['device']));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => errors = e.fields ?? {});
      toast(e.message, error: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'حذف «${d!['name']}»؟ الفواتير السابقة تبقى باسمه وسعره.', ok: 'حذف', danger: true) || !mounted) return;
    final r = await Pos.run(context, Pos.delete(context, 'used/${d!['id']}'));
    if (r != null && mounted) Navigator.pop(context, <String, dynamic>{});
  }

  String? err(String k) {
    final v = errors[k];
    return v is List ? v.join('\n') : v?.toString();
  }

  @override
  Widget build(BuildContext context) {
    final hasImg = preview != null || (d?['image'] != null && !removeImage);
    return Scaffold(
      appBar: AppBar(
        title: Text(d == null ? 'جهاز مستعمل جديد' : 'تعديل الجهاز'),
        actions: [
          if (d != null)
            IconButton(
              key: const Key('used_delete'),
              tooltip: 'حذف',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded, color: Brand.red),
            ),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: InkWell(
              key: const Key('used_image'),
              onTap: uploading ? null : _pickImage,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: Brand.teal.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Brand.teal.withValues(alpha: .3)),
                ),
                clipBehavior: Clip.antiAlias,
                child: uploading
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : preview != null
                    ? NetImage(preview!.isEmpty ? null : preview, size: 120, radius: 16)
                    : hasImg
                    ? NetImage(d!['image'].toString(), size: 120, radius: 16)
                    : const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_a_photo_rounded, color: Brand.teal, size: 30),
                          SizedBox(height: 6),
                          Text('صورة الجهاز', style: TextStyle(fontSize: 12, color: Brand.teal)),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _f(name, 'اسم الجهاز *', 'name', key: 'used_name', hint: 'مثال: آيفون 13 برو 256'),
          _f(ram, 'الرام / السعة', 'ram', hint: 'مثال: 8GB'),
          Row(
            children: [
              Expanded(child: _f(cost, 'سعر الشراء *', 'cost', number: true, key: 'used_cost')),
              const SizedBox(width: 10),
              Expanded(child: _f(price, 'سعر البيع *', 'price', number: true, key: 'used_price')),
            ],
          ),
          _f(qty, 'الكمية *', 'qty', number: true, key: 'used_qty'),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              key: const Key('used_serials'),
              controller: serials,
              minLines: 2,
              maxLines: 6,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'السيريال / IMEI (سطر لكل جهاز)',
                helperText: snCount == 0 ? 'اختياري — جهاز واحد بسيريال واحد: السيريال يصير الباركود في شاشة البيع' : '$snCount سيريال',
                errorText: err('serials'),
                suffixIcon: IconButton(
                  key: const Key('used_scan'),
                  tooltip: 'مسح بالكاميرا',
                  icon: const Icon(Icons.qr_code_scanner_rounded, color: Brand.teal),
                  onPressed: _scan,
                ),
              ),
            ),
          ),
          _warrantyBox(),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Brand.amber.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
            child: const Text('الجهاز المستعمل مخفي من المتجر، ويُباع من شاشة البيع في المحل، ويدخل في رأس المال والأرباح.', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(height: 16),
          BusyButton(key: const Key('used_save'), label: 'حفظ', icon: Icons.check_rounded, onPressed: busy || uploading ? null : _save),
        ],
      ),
    );
  }

  /// الضمان: تشغيل/إيقاف + المدة بالأشهر (اختيارات سريعة) — يظهر في الفاتورة مع بدايته ونهايته
  Widget _warrantyBox() {
    final cs = Theme.of(context).colorScheme;
    final m = int.tryParse(NumInput.norm(months.text.trim())) ?? 0;
    return Material(
      key: const Key('used_warranty_box'),
      color: warranty ? Brand.purple.withValues(alpha: .07) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: warranty ? Brand.purple.withValues(alpha: .4) : cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile.adaptive(
              key: const Key('used_warranty'),
              contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.verified_user_rounded, color: warranty ? Brand.purple : cs.outline),
              title: const Text('ضمان', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(warranty ? 'يظهر في الفاتورة مع بدايته ونهايته' : 'بدون ضمان — الفاتورة فيها IMEI فقط', style: const TextStyle(fontSize: 12)),
              value: warranty,
              onChanged: (v) => setState(() {
                warranty = v;
                if (v && months.text.trim().isEmpty) months.text = '3';
              }),
            ),
            if (warranty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final x in [1, 3, 6, 12])
                    ChoiceChip(key: Key('used_wm_$x'), label: Text(warrantyText(x)), selected: m == x, showCheckmark: false, onSelected: (_) => setState(() => months.text = '$x')),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('used_warranty_months'),
                controller: months,
                keyboardType: TextInputType.number,
                inputFormatters: numFmt(TextInputType.number),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: 'مدة الضمان بالأشهر', suffixText: 'شهر', isDense: true, errorText: err('warranty_months')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _f(TextEditingController c, String label, String k, {bool number = false, String? key, String? hint}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key == null ? null : Key(key),
      controller: c,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
      inputFormatters: number ? numInput : null,
      decoration: InputDecoration(labelText: label, hintText: hint, errorText: err(k)),
    ),
  );
}

/// مدة الضمان بالعربي: شهر / شهرين / 3 أشهر / سنة / 18 شهر
String warrantyText(int m) => switch (m) {
  1 => 'شهر',
  2 => 'شهرين',
  12 => 'سنة',
  24 => 'سنتين',
  >= 3 && <= 10 => '$m أشهر',
  _ => '$m شهر',
};
