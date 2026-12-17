import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// نقطة البيع (systempos) داخل تطبيق الإدارة: نفس واجهات لوحة الويب تحت admin/systempos/*
/// - 423 pin_required ← نافذة رمز الكاشير ثم إعادة الطلب برأس X-POS-User
/// - 503 systempos_not_ready ← «تحديث الآن» من لوحة التحكم
class Pos {
  static String? cashier; // اسم الكاشير الحالي (إن دخل برمز PIN)
  static String? role;

  static String path(String p) => 'admin/systempos/$p';

  static Future<Map<String, dynamic>> get(BuildContext context, String p, [Map<String, dynamic>? q]) => _call(context, () => apiOf(context).get(path(p), q));
  static Future<Map<String, dynamic>> post(BuildContext context, String p, [Object? body]) => _call(context, () => apiOf(context).post(path(p), body));
  static Future<Map<String, dynamic>> put(BuildContext context, String p, [Object? body]) => _call(context, () => apiOf(context).put(path(p), body));
  static Future<Map<String, dynamic>> delete(BuildContext context, String p, [Object? body]) => _call(context, () => apiOf(context).delete(path(p), body));
  static Future<Map<String, dynamic>> upload(BuildContext context, String p, List<int> bytes, String name) => _call(context, () => apiOf(context).upload(path(p), 'file', bytes, name));

  static Future<Map<String, dynamic>> _call(BuildContext context, Future<Map<String, dynamic>> Function() f) async {
    try {
      return await f();
    } on ApiException catch (e) {
      if (e.code == 'pin_required' && context.mounted) {
        final ok = await askPin(context);
        if (ok) return f();
      }
      rethrow;
    }
  }

  /// نافذة رمز الكاشير: POST pin/login {pin, device} ← {token, user}
  static Future<bool> askPin(BuildContext context) async {
    final api = apiOf(context);
    final owner = context.read<Session>().role == 'owner';
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PinDialog(api: api, owner: owner),
    );
    if (r == null) return false;
    if (r['reset'] == true) return true; // المالك أوقف «الرمز الإلزامي» فيُعاد الطلب بدون رمز
    api.extraHeaders['X-POS-User'] = r['token'].toString();
    final u = r['user'] is Map ? r['user'] as Map : const {};
    cashier = u['name']?.toString();
    role = u['role']?.toString();
    return true;
  }

  static Future<void> logout(BuildContext context) async {
    final api = apiOf(context);
    try {
      await api.post(path('pin/logout'));
    } on ApiException catch (_) {}
    api.extraHeaders.remove('X-POS-User');
    cashier = null;
    role = null;
  }

  static bool get signedAsCashier => cashier != null;

  /// ينفّذ ويعرض رسالة الخادم
  static Future<Map<String, dynamic>?> run(BuildContext context, Future<Map<String, dynamic>> f, {bool toastOk = true}) async {
    try {
      final r = await f;
      if (toastOk) toast(r['message']?.toString() ?? '');
      return r;
    } on ApiException catch (e) {
      toast(e.message, error: true);
      return null;
    }
  }

  /// ملف PDF (الفاتورة/أمر الشراء): طباعة أو مشاركة
  static Future<void> pdf(BuildContext context, String p, String name, {bool print = false, Map<String, dynamic>? query}) async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      final Uint8List bytes = await apiOf(context).getBytes(path(p), query);
      if (print) {
        await Printing.layoutPdf(name: name, onLayout: (_) async => bytes);
        return;
      }
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf', name: name)],
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
      if (await file.exists()) await file.delete();
    } on ApiException catch (e) {
      toast(e.message, error: true);
    } catch (e) {
      toast('تعذّر فتح الملف: $e', error: true);
    }
  }

  static Future<void> open(String url) async {
    final u = Uri.tryParse(url);
    if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  static const methods = {'cash': 'كاش', 'knet': 'كي نت', 'card': 'بطاقة', 'bank': 'تحويل بنكي', 'link': 'رابط دفع', 'credit': 'آجل', 'cod': 'عند الاستلام', 'other': 'أخرى'};
  static String method(dynamic m) => methods[m?.toString()] ?? (m?.toString() ?? '');

  static IconData methodIcon(String m) => switch (m) {
    'cash' => Icons.payments_rounded,
    'knet' => Icons.credit_card_rounded,
    'card' => Icons.credit_score_rounded,
    'bank' => Icons.account_balance_rounded,
    'link' => Icons.link_rounded,
    'credit' => Icons.schedule_rounded,
    'cod' => Icons.local_shipping_rounded,
    _ => Icons.more_horiz_rounded,
  };
}

num n(dynamic v) => v is num ? v : num.tryParse(v?.toString() ?? '') ?? 0;
String money(dynamic v) => Fmt.money(n(v));
String moneyShort(dynamic v) => Fmt.money(n(v)).replaceAll(' د.ك', '');
double? dbl(String s) => double.tryParse(NumInput.norm(s.trim()));
String today() => DateTime.now().toIso8601String().substring(0, 10);
List<Map<String, dynamic>> listOf(dynamic v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
Map<String, dynamic> mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : {};

class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.api, this.owner = false});

  final ApiClient api;
  final bool owner;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  String pin = '';
  String? error;
  bool busy = false;

  Future<void> _submit() async {
    if (pin.length < 4 || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.api.post(Pos.path('pin/login'), {'pin': pin, 'device': 'Topad Admin (iPhone)'});
      if (mounted) Navigator.pop(context, r);
    } on ApiException catch (e) {
      HapticFeedback.heavyImpact();
      setState(() {
        error = e.fields?['pin'] is List ? (e.fields!['pin'] as List).first.toString() : e.message;
        pin = '';
        busy = false;
      });
    }
  }

  /// المالك نسي رموز الكاشير: كلمة مرور لوحة التحكم ← POST pin/reset يوقف «رمز الكاشير الإلزامي»
  Future<void> _forgot() async {
    final pass = TextEditingController();
    String? err;
    var sending = false;
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('نسيت رمز الكاشير؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('اكتب كلمة مرور لوحة التحكم، ويتوقف «رمز الكاشير الإلزامي». بعدها اضبط رموزاً جديدة من إعدادات المحل ← الكاشيرية.'),
              const SizedBox(height: 12),
              TextField(
                key: const Key('pin_reset_pass'),
                controller: pass,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(labelText: 'كلمة مرور لوحة التحكم', errorText: err),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
            FilledButton(
              key: const Key('pin_reset_ok'),
              onPressed: sending
                  ? null
                  : () async {
                      if (pass.text.isEmpty) return;
                      set(() {
                        sending = true;
                        err = null;
                      });
                      try {
                        final r = await widget.api.post(Pos.path('pin/reset'), {'password': pass.text});
                        if (c.mounted) Navigator.pop(c, r);
                      } on ApiException catch (e) {
                        set(() {
                          sending = false;
                          err = e.fields?['password'] is List ? (e.fields!['password'] as List).first.toString() : e.message;
                        });
                      }
                    },
              child: const Text('إيقاف الرمز'),
            ),
          ],
        ),
      ),
    );
    // لا dispose هنا: النافذة ما زالت تُغلق (حركة الخروج) وتستخدم الحقل
    if (res == null || !mounted) return;
    toast(res['message']?.toString() ?? 'تم إيقاف رمز الكاشير الإلزامي.');
    Navigator.pop(context, {'reset': true});
  }

  void _tap(String d) {
    HapticFeedback.selectionClick();
    setState(() {
      if (d == '⌫') {
        if (pin.isNotEmpty) pin = pin.substring(0, pin.length - 1);
      } else if (pin.length < 6) {
        pin += d;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.lock_person_rounded, color: Brand.teal),
          SizedBox(width: 8),
          Flexible(child: Text('رمز الكاشير (PIN)')),
        ],
      ),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 6; i++)
                  Container(
                    margin: const EdgeInsets.all(5),
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: i < pin.length ? Brand.teal : cs.outlineVariant),
                  ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(error!, style: TextStyle(color: cs.error)),
              ),
            const SizedBox(height: 10),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 3,
              childAspectRatio: 1.6,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '⌫', '0', '✓'])
                  FilledButton.tonal(
                    key: Key('pin_$d'),
                    style: FilledButton.styleFrom(padding: EdgeInsets.zero, backgroundColor: d == '✓' ? Brand.yellow : null, foregroundColor: d == '✓' ? Brand.navy : null),
                    onPressed: busy ? null : () => d == '✓' ? _submit() : _tap(d),
                    child: busy && d == '✓'
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(d, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (widget.owner) TextButton(key: const Key('pin_forgot'), onPressed: busy ? null : _forgot, child: const Text('نسيت الرمز؟')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      ],
    );
  }
}

/// بطاقة رقم صغيرة (ملخصات)
class StatBox extends StatelessWidget {
  const StatBox(this.label, this.value, {super.key, this.color, this.icon});

  final String label;
  final String value;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.withValues(alpha: .18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: c), const SizedBox(width: 4)],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: c),
            ),
          ),
        ],
      ),
    );
  }
}

/// صف من بطاقات الأرقام
class StatGrid extends StatelessWidget {
  const StatGrid(this.children, {super.key, this.columns = 2});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final ch in children) SizedBox(width: w, child: ch)],
        );
      },
    ),
  );
}

/// حقل نصي مختصر للنماذج
class Field extends StatelessWidget {
  const Field(this.ctl, this.label, {super.key, this.number = false, this.phone = false, this.lines = 1, this.hint, this.onChanged, this.suffix, this.autofocus = false});

  final TextEditingController ctl;
  final String label;
  final bool number;
  final bool phone;
  final int lines;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final String? suffix;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: ctl,
      autofocus: autofocus,
      maxLines: lines,
      onChanged: onChanged,
      keyboardType: phone ? TextInputType.phone : (number ? const TextInputType.numberWithOptions(decimal: true) : (lines > 1 ? TextInputType.multiline : null)),
      inputFormatters: number ? numInput : null,
      decoration: InputDecoration(labelText: label, hintText: hint, suffixText: suffix),
    ),
  );
}

/// ورقة سفلية بعنوان وأزرار
Future<T?> sheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext, StateSetter) builder}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (c) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
    child: StatefulBuilder(
      builder: (c, set) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            builder(c, set),
          ],
        ),
      ),
    ),
  ),
);

/// اختيار من خيارات (أزرار متجاورة)
class Choice<T> extends StatelessWidget {
  const Choice({super.key, required this.options, required this.value, required this.onChanged});

  final List<(T, String, IconData?)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options)
        ChoiceChip(
          key: Key('choice_${o.$1}'),
          avatar: o.$3 == null ? null : Icon(o.$3, size: 18),
          label: Text(o.$2),
          selected: value == o.$1,
          showCheckmark: false,
          onSelected: (_) => onChanged(o.$1),
        ),
    ],
  );
}

/// تاريخ YYYY-MM-DD من منتقي التاريخ
Future<String?> pickDate(BuildContext context, String? initial) async {
  final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(initial ?? '') ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2035));
  return d?.toIso8601String().substring(0, 10);
}

/// رسالة خطأ أول حقل من أخطاء التحقق
String firstError(ApiException e) {
  final f = e.fields;
  if (f != null && f.isNotEmpty) {
    final v = f.values.first;
    return v is List && v.isNotEmpty ? v.first.toString() : v.toString();
  }
  return e.message;
}

/// صف قائمة بسيط بعنوان وقيمة
class Line extends StatelessWidget {
  const Line(this.title, {super.key, this.sub, this.amount, this.amountColor, this.leading, this.onTap, this.trailing});

  final String title;
  final String? sub;
  final String? amount;
  final Color? amountColor;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    leading: leading,
    title: Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: sub == null || sub!.isEmpty ? null : Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing:
        trailing ??
        (amount == null
            ? null
            : Text(
                amount!,
                style: TextStyle(fontWeight: FontWeight.w800, color: amountColor),
              )),
  );
}

/// رموز الدول لحقل الجوال (مثل لوحة التحكم): الرمز، العلم، الاسم، طول الرقم المحلي
const countryCodes = [
  ('965', '🇰🇼', 'الكويت', 8),
  ('966', '🇸🇦', 'السعودية', 9),
  ('971', '🇦🇪', 'الإمارات', 9),
  ('973', '🇧🇭', 'البحرين', 8),
  ('974', '🇶🇦', 'قطر', 8),
  ('968', '🇴🇲', 'عُمان', 8),
  ('20', '🇪🇬', 'مصر', 10),
  ('962', '🇯🇴', 'الأردن', 9),
  ('961', '🇱🇧', 'لبنان', 8),
  ('964', '🇮🇶', 'العراق', 10),
  ('963', '🇸🇾', 'سوريا', 9),
  ('970', '🇵🇸', 'فلسطين', 9),
  ('967', '🇾🇪', 'اليمن', 9),
  ('249', '🇸🇩', 'السودان', 9),
  ('212', '🇲🇦', 'المغرب', 9),
  ('216', '🇹🇳', 'تونس', 8),
  ('213', '🇩🇿', 'الجزائر', 9),
  ('91', '🇮🇳', 'الهند', 10),
  ('92', '🇵🇰', 'باكستان', 10),
  ('880', '🇧🇩', 'بنغلاديش', 10),
  ('94', '🇱🇰', 'سريلانكا', 9),
  ('977', '🇳🇵', 'نيبال', 10),
  ('63', '🇵🇭', 'الفلبين', 10),
  ('90', '🇹🇷', 'تركيا', 10),
  ('98', '🇮🇷', 'إيران', 10),
  ('44', '🇬🇧', 'بريطانيا', 10),
  ('1', '🇺🇸', 'أمريكا/كندا', 10),
];

/// قائمة اختيار الدولة: دول الخليج فقط (مثل لوحة التحكم)، والقائمة الكاملة تبقى لقراءة الأرقام المحفوظة
const gccCodes = ['965', '966', '971', '973', '974', '968'];

/// يقسم رقماً دولياً محفوظاً (965xxxxxxxx) إلى (رمز الدولة، الرقم المحلي)
(String, String) splitPhone(String? full) {
  final d = (full ?? '').replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^00'), '');
  if (d.isEmpty) return ('965', '');
  final codes = countryCodes.map((c) => c.$1).toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final c in codes) {
    if (d.startsWith(c) && d.length > c.length + 5) return (c, d.substring(c.length));
  }
  return ('965', d);
}

/// رقم الجوال الدولي الكامل (بدون +) من الرمز والرقم المحلي، أو '' إن كان فارغاً
String phoneValue(String cc, String local) {
  var d = local.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return '';
  if (d.startsWith('00')) return d.substring(2);
  final len = countryCodes.where((c) => c.$1 == cc).firstOrNull?.$4 ?? 8;
  if (d.startsWith(cc) && d.length > len) return d;
  return cc + d.replaceFirst(RegExp(r'^0+'), '');
}

/// حقل جوال برمز الدولة: القيمة الكاملة في [value] (مثل 96550000000)
class PhoneInput extends StatefulWidget {
  const PhoneInput({super.key, this.initial, required this.onChanged, this.label = 'رقم الجوال', this.autofocus = false, this.fieldKey, this.onLocal});

  final String? initial;
  final ValueChanged<String> onChanged;

  /// الرقم المحلي فقط (بدون رمز الدولة) — للبحث
  final ValueChanged<String>? onLocal;
  final String label;
  final bool autofocus;
  final Key? fieldKey;

  @override
  State<PhoneInput> createState() => _PhoneInputState();
}

class _PhoneInputState extends State<PhoneInput> {
  late String cc;
  late final TextEditingController local;

  @override
  void initState() {
    super.initState();
    final p = splitPhone(widget.initial);
    cc = p.$1;
    local = TextEditingController(text: p.$2);
  }

  @override
  void dispose() {
    local.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(phoneValue(cc, local.text));
    widget.onLocal?.call(local.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), ''));
  }

  Future<void> _pick() async {
    final r = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * .6,
        child: ListView(
          children: [
            // الخليج فقط (العلم + اسم الدولة)، ورقم محفوظ من دولة أخرى تظهر دولته معها
            for (final x in countryCodes.where((x) => gccCodes.contains(x.$1) || x.$1 == cc))
              ListTile(
                key: Key('cc_${x.$1}'),
                leading: Text(x.$2, style: const TextStyle(fontSize: 24)),
                title: Text(x.$3),
                selected: x.$1 == cc,
                onTap: () => Navigator.pop(c, x.$1),
              ),
          ],
        ),
      ),
    );
    if (r == null) return;
    setState(() => cc = r);
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final c = countryCodes.where((x) => x.$1 == cc).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          key: widget.fieldKey,
          controller: local,
          autofocus: widget.autofocus,
          keyboardType: TextInputType.phone,
          onChanged: (_) => _emit(),
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: cc == '965' ? '50000000' : null,
            prefixIcon: InkWell(
              key: const Key('cc_pick'),
              onTap: _pick,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(c?.$2 ?? '🌐', style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 4),
                    Text('+$cc', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Icon(Icons.arrow_drop_down_rounded),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// الجوال للعرض: الرقم المحلي + شارة رمز الدولة بجانبه (ضغطة = اتصال)
class PhoneBadge extends StatelessWidget {
  const PhoneBadge(this.phone, {super.key});

  final String phone;

  @override
  Widget build(BuildContext context) {
    final p = splitPhone(phone);
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final known = p.$2.isNotEmpty && digits.startsWith(p.$1);
    final flag = countryCodes.where((x) => x.$1 == p.$1).firstOrNull?.$2 ?? '';
    return InkWell(
      onTap: digits.isEmpty ? null : () => launchUrl(Uri.parse('tel:+$digits')),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            Text(
              known ? p.$2 : '+$digits',
              style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.teal),
            ),
            if (known)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
                child: Text('$flag +${p.$1}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
      ),
    );
  }
}

/// حجم الفاتورة: إيصال حراري 80mm أو فاتورة A4
class PaperChoice extends StatelessWidget {
  const PaperChoice({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final o in const [('80', 'إيصال 80mm', Icons.receipt_rounded), ('a4', 'فاتورة A4', Icons.description_rounded)])
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: InkWell(
              key: Key('paper_${o.$1}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => onChanged(o.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: value == o.$1 ? Brand.teal.withValues(alpha: .12) : null,
                  border: Border.all(color: value == o.$1 ? Brand.teal : Theme.of(context).colorScheme.outlineVariant, width: value == o.$1 ? 2 : 1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Icon(o.$3, color: value == o.$1 ? Brand.teal : null),
                    const SizedBox(height: 4),
                    Text(o.$2, style: TextStyle(fontWeight: value == o.$1 ? FontWeight.w800 : FontWeight.w500)),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// يسأل عن حجم الفاتورة قبل الطباعة أو المشاركة ← '80' أو 'a4'
Future<String?> askPaper(BuildContext context, {String title = 'حجم الفاتورة'}) {
  var paper = '80';
  return sheet<String>(
    context,
    title: title,
    builder: (c, set) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaperChoice(value: paper, onChanged: (v) => set(() => paper = v)),
        const SizedBox(height: 14),
        FilledButton(key: const Key('paper_ok'), onPressed: () => Navigator.pop(c, paper), child: const Text('متابعة')),
      ],
    ),
  );
}

/// إرسال الفاتورة للعميل على واتساب بالحجم المختار (80mm أو A4)
Future<void> sendSaleWhatsapp(BuildContext context, int saleId, String phone, String paper) async {
  final r = await Pos.run(context, Pos.post(context, 'sales/$saleId/whatsapp', {if (phone.isNotEmpty) 'phone': phone, 'paper': paper, 'pdf': true}), toastOk: false);
  if (r == null) return;
  if (r['wa_link'] != null) {
    await Pos.open(r['wa_link'].toString());
  } else {
    toast(r['message']?.toString() ?? 'تم إرسال الفاتورة على واتساب.');
  }
}

/// طباعة/مشاركة فاتورة بيع بعد اختيار الحجم
Future<void> salePdf(BuildContext context, int id, String number, {bool print = false}) async {
  final paper = await askPaper(context, title: print ? 'طباعة الفاتورة' : 'مشاركة الفاتورة PDF');
  if (paper == null || !context.mounted) return;
  await Pos.pdf(context, 'sales/$id/pdf', '$number${paper == 'a4' ? '-A4' : ''}.pdf', print: print, query: paper == 'a4' ? {'paper': 'a4'} : {'paper': '80'});
}

/// نص معاينة رسالة «تم الدفع، شكراً لك» (النص النهائي من قالب المتجر wa.paid)
String thanksText({String? name, required num amount, String? number, bool fullyPaid = true, num left = 0}) {
  final hi = (name ?? '').trim().isEmpty ? 'مرحباً،' : 'مرحباً ${name!.trim()}،';
  final what = number == null || number.isEmpty ? '' : ' للفاتورة رقم $number';
  final rest = fullyPaid ? 'تم الدفع بالكامل ✅' : 'المتبقي عليك ${money(left)}';
  return '$hi\nتم استلام دفعتك بمبلغ ${money(amount)}$what.\n$rest\nشكراً لك 🌹';
}

/// بعد التحصيل: رسالة «تم استلام المبلغ، شكراً لك» يرسلها المتجر تلقائياً على واتساب — مع PDF الفاتورة (80mm/A4) أو نص فقط.
/// [path] = `sales/{id}/thanks` (يقبل رقم جوال) أو `customers/{id}/thanks` (جوال العميل المحفوظ + [saleIds]).
/// إذا لم يكن واتساب المتجر مربوطاً يرجع الخادم `wa_link` فيُفتح واتساب.
Future<void> paidThanksSheet(
  BuildContext context, {
  required String path,
  String? phone,
  String? name,
  required num amount,
  String? number,
  bool canAttach = true,
  bool askPhone = true,
  List<int> saleIds = const [],
  bool fullyPaid = true,
  num left = 0,
}) async {
  var to = phone ?? '';
  var withInvoice = canAttach;
  var paper = '80';
  final ok = await sheet<bool>(
    context,
    title: fullyPaid ? 'تم التحصيل ✓ — مدفوعة بالكامل' : 'تم التحصيل ✓',
    builder: (c, set) => Column(
      key: const Key('thanks_sheet'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('رسالة شكر للعميل على واتساب', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFF1DA851).withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
          child: Text(
            thanksText(name: name, amount: amount, number: number, fullyPaid: fullyPaid, left: left),
            style: const TextStyle(fontSize: 13),
          ),
        ),
        const SizedBox(height: 10),
        if (canAttach) ...[
          Choice<bool>(
            options: const [(true, 'مع الفاتورة', Icons.receipt_long_rounded), (false, 'بدون الفاتورة', Icons.chat_bubble_outline_rounded)],
            value: withInvoice,
            onChanged: (v) => set(() => withInvoice = v),
          ),
          const SizedBox(height: 10),
          if (withInvoice) ...[PaperChoice(value: paper, onChanged: (v) => set(() => paper = v)), const SizedBox(height: 10)],
        ],
        if (askPhone) PhoneInput(initial: to, fieldKey: const Key('thanks_phone'), label: 'جوال العميل', onChanged: (v) => to = v),
        FilledButton.icon(
          key: const Key('thanks_send'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1DA851), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48)),
          onPressed: () {
            if (askPhone && to.isEmpty) {
              toast('اكتب رقم جوال العميل.', error: true);
              return;
            }
            Navigator.pop(c, true);
          },
          icon: const Icon(Icons.send_rounded),
          label: const Text('إرسال على واتساب'),
        ),
        TextButton(key: const Key('thanks_skip'), onPressed: () => Navigator.pop(c, false), child: const Text('لا، شكراً')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final r = await Pos.run(
    context,
    Pos.post(context, path, {'amount': amount, if (askPhone && to.isNotEmpty) 'phone': to, 'pdf': withInvoice, 'paper': paper, if (saleIds.isNotEmpty) 'sale_ids': saleIds}),
  );
  if (r == null) return;
  if (r['sent'] == true) {
    toast(r['message']?.toString() ?? 'تم إرسال الرسالة ✓');
  } else if ((r['wa_link'] ?? '').toString().isNotEmpty) {
    await Pos.open(r['wa_link'].toString());
  }
}
