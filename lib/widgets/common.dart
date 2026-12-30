import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/theme.dart';
import '../core/nav.dart';
import '../core/session.dart';

ApiClient apiOf(BuildContext context) => context.read<Session>().api;

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, size: 52, color: Theme.of(context).colorScheme.error),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          if (onRetry != null) ...[const SizedBox(height: 16), FilledButton.tonalIcon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: Text(context.tr('retry')))],
        ],
      ),
    ),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, this.icon = Icons.inbox_rounded, this.text});

  final IconData icon;
  final String? text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 10),
          Text(text ?? context.tr('empty'), style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ],
      ),
    ),
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.label, this.dense = false, this.color});

  final String status;
  final String? label;
  final bool dense;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Fmt.statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 2 : 4),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
      child: Text(
        label ?? context.l.status(status),
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: dense ? 11 : 12.5),
      ),
    );
  }
}

/// «منتج خارجي» (للبيع فقط، ليس من بضاعة المتجر): كميته في الخادم رقم ثابت (9999 متوفر / 0 متوقف) فلا يُعرض كعدد
bool isExternal(Map<dynamic, dynamic> p) => p['is_external'] == true || p['external'] == true;

/// شارة «منتج خارجي»
class ExternalChip extends StatelessWidget {
  const ExternalChip({super.key, this.dense = true});

  final bool dense;

  @override
  Widget build(BuildContext context) => StatusChip('external', label: context.l.isAr ? 'منتج خارجي' : 'External', color: Brand.teal, dense: dense);
}

/// متوفر للبيع / غير متوفر (بدل الكمية في المنتج الخارجي)
String availableLabel(bool on, bool ar) => on ? (ar ? 'متوفر' : 'Available') : (ar ? 'غير متوفر' : 'Unavailable');

/// مفتاح «متوفر للبيع» للمنتج الخارجي
class ExternalSwitch extends StatelessWidget {
  const ExternalSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ar = context.l.isAr;
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      title: Text(ar ? 'متوفر للبيع' : 'Available for sale', style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(ar ? 'منتج خارجي: يُباع بأي كمية ولا يدخل المخزون والأرباح.' : 'External product: sold in any quantity, not counted in stock or profit.'),
      value: value,
      onChanged: onChanged,
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(16), this.icon});

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FadeSlideIn(child: _card(context));

  Widget _card(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  if (icon != null) ...[Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8)],
                  Expanded(
                    child: Text(title!, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  ?trailing,
                ],
              ),
            ),
          child,
        ],
      ),
    ),
  );
}

class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key, this.bold = false, this.valueColor});

  final String k;
  final String v;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
        Expanded(
          flex: 3,
          child: SelectableText(
            v,
            textAlign: TextAlign.end,
            style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: valueColor),
          ),
        ),
      ],
    ),
  );
}

class NetImage extends StatelessWidget {
  const NetImage(this.path, {super.key, this.size = 52, this.radius = 10});

  final String? path;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = apiOf(context).absolute(path);
    final ph = Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(Icons.image_outlined, size: size * .45, color: Theme.of(context).colorScheme.outline),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url.isEmpty ? ph : Image.network(url, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => ph, cacheWidth: (size * 3).round()),
    );
  }
}

Future<bool> confirm(BuildContext context, String message, {String? ok, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok ?? c.tr('confirm')),
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> promptText(BuildContext context, String title, {String initial = '', String? hint, int maxLines = 1, TextInputType? keyboard}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctl,
        autofocus: true,
        maxLines: maxLines,
        keyboardType: keyboard,
        inputFormatters: numFmt(keyboard),
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text(c.tr('save'))),
      ],
    ),
  );
}

/// تعديل يحتاج كلمة مرور المالك (ربط البريد وواتساب): الخادم يرد password_required ← نسألها ونعيد الطلب معها (current_password).
/// null = ألغى المستخدم أو خطأ (ظهرت رسالته)
Future<Map<String, dynamic>?> runOwner(BuildContext context, Future<Map<String, dynamic>> Function(Map<String, dynamic> extra) send, {bool toastOk = true}) async {
  var extra = const <String, dynamic>{};
  while (true) {
    try {
      final r = await send(extra);
      if (toastOk) toast(r['message']?.toString() ?? '');
      return r;
    } on ApiException catch (e) {
      if ((e.code != 'password_required' && e.code != 'password_wrong') || !context.mounted) {
        toast(e.message, error: true);
        return null;
      }
      var pass = await _askOwnerPass(context, e.code == 'password_wrong' ? e.message : null);
      while (pass != null && pass.isEmpty) {
        if (!context.mounted) return null;
        pass = await _askOwnerPass(context, context.l.isAr ? 'اكتب كلمة المرور.' : 'Enter the password.');
      }
      if (pass == null) return null;
      extra = {'current_password': pass};
    }
  }
}

Future<String?> _askOwnerPass(BuildContext context, String? error) {
  final ctl = TextEditingController();
  final ar = context.l.isAr;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      scrollable: true,
      title: Text(ar ? 'كلمة مرور المالك' : 'Owner password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(ar ? 'لحماية متجرك: اكتب كلمة مرورك في لوحة التحكم لتأكيد التغيير.' : 'Enter your dashboard password to confirm.'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('owner_pass'),
            controller: ctl,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(labelText: ar ? 'كلمة المرور' : 'Password', errorText: error),
            onSubmitted: (v) => Navigator.pop(c, v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
        FilledButton(key: const Key('owner_pass_ok'), onPressed: () => Navigator.pop(c, ctl.text), child: Text(c.tr('confirm'))),
      ],
    ),
  );
}

/// عنصر قائمة صلاحية: يظهر رسالة عند عدم وجود صلاحية
class NoAccess extends StatelessWidget {
  const NoAccess({super.key});

  @override
  Widget build(BuildContext context) => EmptyView(icon: Icons.lock_outline_rounded, text: context.tr('no_permission'));
}

/// تحميل بيانات شاشة مع إعادة المحاولة والسحب للتحديث
mixin Loader<T extends StatefulWidget> on State<T> {
  Map<String, dynamic>? data;
  String? error;
  bool loading = true;

  Future<Map<String, dynamic>> fetch();

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      loading = data == null;
      error = null;
    });
    try {
      final d = await fetch();
      if (!mounted) return;
      setState(() {
        data = d;
        loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.message;
        loading = false;
      });
    }
  }

  Widget body(Widget Function(Map<String, dynamic> d) builder) {
    final Widget child;
    if (loading && data == null) {
      child = const Skeleton(key: ValueKey('loading'));
    } else if (error != null && data == null) {
      child = ErrorView(key: const ValueKey('error'), message: error!, onRetry: reload);
    } else {
      child = RefreshIndicator.adaptive(key: const ValueKey('data'), color: Brand.orange, onRefresh: reload, child: builder(data!));
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 300), switchInCurve: Curves.easeOut, child: child);
  }
}

/// قائمة بصفحات (الطلبات، المنتجات، العملاء، التقييمات): تحميل تلقائي عند الوصول لآخر القائمة
class PagedController extends ChangeNotifier {
  PagedController(this.loader, {this.key = 'items'});

  final Future<Map<String, dynamic>> Function(int page) loader;
  final String key;

  final List<Map<String, dynamic>> items = [];
  Map<String, dynamic> meta = {};
  int page = 0;
  int pages = 1;
  bool loading = false;
  String? error;

  bool get hasMore => page < pages;

  Future<void> refresh() async {
    page = 0;
    pages = 1;
    error = null;
    await more(reset: true);
  }

  Future<void> more({bool reset = false}) async {
    if (loading || (!reset && !hasMore)) return;
    loading = true;
    notifyListeners();
    try {
      final r = await loader(page + 1);
      if (reset) items.clear();
      items.addAll(((r[key] ?? []) as List).map((e) => Map<String, dynamic>.from(e as Map)));
      page = (r['page'] as num?)?.toInt() ?? page + 1;
      pages = (r['pages'] as num?)?.toInt() ?? page;
      meta = r;
      error = null;
    } on ApiException catch (e) {
      error = e.message;
    }
    loading = false;
    notifyListeners();
  }
}

class PagedList extends StatefulWidget {
  const PagedList({super.key, required this.controller, required this.itemBuilder, this.header, this.emptyIcon = Icons.inbox_rounded});

  final PagedController controller;
  final Widget Function(BuildContext, Map<String, dynamic>) itemBuilder;
  final Widget? header;
  final IconData emptyIcon;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  @override
  void initState() {
    super.initState();
    // بعد أول إطار: التحميل يُبلغ المستمعين، ولا يجوز ذلك أثناء البناء
    if (widget.controller.page == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.controller.page == 0 && !widget.controller.loading) widget.controller.refresh();
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      if (c.items.isEmpty && c.loading) return const Skeleton();
      if (c.items.isEmpty && c.error != null) return ErrorView(message: c.error!, onRetry: c.refresh);
      return RefreshIndicator.adaptive(
        color: Brand.orange,
        onRefresh: c.refresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.pixels > n.metrics.maxScrollExtent - 400) c.more();
            return false;
          },
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: c.items.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) return widget.header ?? const SizedBox.shrink();
              if (i == c.items.length + 1) {
                if (c.items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: EmptyView(icon: widget.emptyIcon, text: context.tr('no_results')),
                  );
                }
                if (c.loading) {
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator.adaptive()),
                  );
                }
                if (c.error != null) return TextButton(onPressed: c.more, child: Text(c.error!));
                return const SizedBox(height: 20);
              }
              final item = c.items[i - 1];
              return FadeSlideIn(key: ValueKey('pi-${item['id'] ?? i}'), index: i < 14 ? i - 1 : 0, offset: 12, child: widget.itemBuilder(context, item));
            },
          ),
        ),
      );
    },
  );
}

/// شريط بحث مع تأخير بسيط أثناء الكتابة
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.hint, required this.onChanged, this.onScan});

  final String hint;
  final ValueChanged<String> onChanged;

  /// زر الباركود (الكاميرا): يرجع الرمز الممسوح فيُكتب في البحث ويُبحث فوراً
  final Future<String?> Function()? onScan;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final ctl = TextEditingController();
  int _seq = 0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
    child: TextField(
      controller: ctl,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: widget.hint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: ctl.text.isEmpty
            ? (widget.onScan == null
                  ? null
                  : IconButton(
                      key: const Key('search_scan'),
                      tooltip: 'مسح باركود',
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: () async {
                        final code = (await widget.onScan!())?.trim();
                        if (code == null || code.isEmpty || !mounted) return;
                        ctl.text = code;
                        _seq++;
                        setState(() {});
                        widget.onChanged(code);
                      },
                    ))
            : IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  ctl.clear();
                  widget.onChanged('');
                  setState(() {});
                },
              ),
        isDense: true,
        filled: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
      onSubmitted: widget.onChanged,
      onChanged: (v) {
        setState(() {});
        final s = ++_seq;
        Future.delayed(const Duration(milliseconds: 450), () {
          if (s == _seq && mounted) widget.onChanged(v);
        });
      },
    ),
  );
}

/// شريط شرائح الفلاتر مع العدادات
class FilterChips extends StatelessWidget {
  const FilterChips({super.key, required this.options, required this.value, required this.onChanged});

  final List<(String, String, int?)> options; // (value, label, count)
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 46,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(label: Text(o.$3 == null ? o.$2 : '${o.$2}  ${o.$3}'), selected: value == o.$1, onSelected: (_) => onChanged(o.$1), showCheckmark: false),
          ),
      ],
    ),
  );
}

/// زر حفظ يعرض مؤشر انتظار
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.tonal = false, this.danger = false});

  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool tonal;
  final bool danger;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool busy = false;

  Future<void> _run() async {
    setState(() => busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[Icon(widget.icon, size: 20), const SizedBox(width: 8)],
              Flexible(child: Text(widget.label, overflow: TextOverflow.ellipsis)),
            ],
          );
    final onPressed = widget.onPressed == null || busy ? null : _run;
    final style = widget.danger ? FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error, foregroundColor: Colors.white) : null;
    return widget.tonal ? FilledButton.tonal(onPressed: onPressed, style: style, child: child) : FilledButton(onPressed: onPressed, style: style, child: child);
  }
}

/// ينفّذ طلباً ويعرض رسالة الخادم (نجاح أو خطأ)
/// يحوّل الأرقام العربية/الفارسية (١٢٣ / ۱۲۳) والفاصلة العشرية العربية (٫ و ,) إلى أرقام إنجليزية في خانات الأرقام،
/// حتى يقبلها الخادم (كيبورد الآيفون بالعربي قد يكتبها هكذا)
class NumInput extends TextInputFormatter {
  const NumInput();

  static String norm(String s) => s
      .replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x660}')
      .replaceAllMapped(RegExp('[۰-۹]'), (m) => '${m[0]!.codeUnitAt(0) - 0x6F0}')
      .replaceAll('٫', '.')
      .replaceAll(',', '.')
      .replaceAll('٬', '');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = norm(newValue.text);
    if (t == newValue.text) return newValue;
    final off = norm(newValue.text.substring(0, newValue.selection.baseOffset.clamp(0, newValue.text.length))).length;
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: off),
    );
  }
}

const numInput = <TextInputFormatter>[NumInput()];

/// المنسّق المناسب لنوع الكيبورد (للأرقام فقط)
List<TextInputFormatter>? numFmt(TextInputType? kb) => kb?.index == TextInputType.number.index ? numInput : null;

Future<Map<String, dynamic>?> run(Future<Map<String, dynamic>> f, {bool toastOk = true}) async {
  try {
    final r = await f;
    if (toastOk) toast(r['message']?.toString() ?? '');
    return r;
  } on ApiException catch (e) {
    toast(e.message, error: true);
    return null;
  }
}

// ───────────────────────── حركات ولمسات التصميم ─────────────────────────

/// ظهور ناعم (تلاشي + انزلاق خفيف للأعلى) عند أول عرض، مع تأخير متدرّج حسب الترتيب
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.offset = 18});

  final Widget child;
  final int index;
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  // التأخير المتدرّج جزء من مدة الحركة نفسها (بدون مؤقتات)
  late final int _delay = 45 * widget.index.clamp(0, 10);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 420 + _delay),
  )..forward();
  late final Animation<double> _a = CurvedAnimation(
    parent: _c,
    curve: Interval(_delay / (420 + _delay), 1, curve: Curves.easeOutCubic),
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) == true) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, (1 - _a.value) * widget.offset), child: child),
      ),
    );
  }
}

/// رقم يعدّ تصاعدياً عند تغيّر قيمته (المبيعات، الطلبات…)
class CountUp extends StatelessWidget {
  const CountUp({super.key, required this.value, required this.format, this.style, this.duration = const Duration(milliseconds: 900)});

  final double value;
  final String Function(double v) format;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: duration,
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(format(v), style: style, maxLines: 1),
  );
}

/// تصغير بسيط عند الضغط + اهتزاز خفيف (إحساس الآيفون)
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = .965});

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap != null && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            widget.onTap!();
          },
    child: AnimatedScale(scale: _down ? widget.scale : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
  );
}

/// هيكل تحميل نابض بدل الدائرة الدوّارة
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.cards = 5});

  final int cards;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(8)),
    );
    return FadeTransition(
      opacity: Tween(begin: .45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          for (var i = 0; i < widget.cards; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(14)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(i.isEven ? 160 : 120, 12), const SizedBox(height: 10), bar(i.isEven ? 90 : 140, 10)]),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// أيقونة داخل مربع ملوّن ناعم (القوائم والإعدادات)
class IconBox extends StatelessWidget {
  const IconBox(this.icon, {super.key, this.color, this.size = 38});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [c.withValues(alpha: .20), c.withValues(alpha: .10)], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(size * .32),
      ),
      child: Icon(icon, color: c, size: size * .54),
    );
  }
}
