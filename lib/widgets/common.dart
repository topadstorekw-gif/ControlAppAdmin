import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/l10n.dart';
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
  const StatusChip(this.status, {super.key, this.label, this.dense = false});

  final String status;
  final String? label;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = Fmt.statusColor(status);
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

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = const EdgeInsets.all(16), this.icon});

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Card(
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
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(c.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: Text(c.tr('save'))),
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
    if (loading && data == null) return const Center(child: CircularProgressIndicator.adaptive());
    if (error != null && data == null) return ErrorView(message: error!, onRetry: reload);
    return RefreshIndicator.adaptive(onRefresh: reload, child: builder(data!));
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
    if (widget.controller.page == 0) widget.controller.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      if (c.items.isEmpty && c.loading) return const Center(child: CircularProgressIndicator.adaptive());
      if (c.items.isEmpty && c.error != null) return ErrorView(message: c.error!, onRetry: c.refresh);
      return RefreshIndicator.adaptive(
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
              return widget.itemBuilder(context, c.items[i - 1]);
            },
          ),
        ),
      );
    },
  );
}

/// شريط بحث مع تأخير بسيط أثناء الكتابة
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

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
            ? null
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
