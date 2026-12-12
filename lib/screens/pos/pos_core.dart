import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/nav.dart';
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
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PinDialog(api: api),
    );
    if (r == null) return false;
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
  static Future<void> pdf(BuildContext context, String p, String name, {bool print = false}) async {
    final box = context.findRenderObject() as RenderBox?;
    try {
      final Uint8List bytes = await apiOf(context).getBytes(path(p));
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
double? dbl(String s) => double.tryParse(s.trim().replaceAll(',', '.').replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}'));
String today() => DateTime.now().toIso8601String().substring(0, 10);
List<Map<String, dynamic>> listOf(dynamic v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
Map<String, dynamic> mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : {};

class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.api});

  final ApiClient api;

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
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء'))],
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
