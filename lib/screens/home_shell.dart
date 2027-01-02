import 'dart:async';

export '../core/sync.dart';

import 'package:material_ui/material_ui.dart';

import '../core/sync.dart';

import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/l10n.dart';
import '../core/nav.dart';
import '../core/push.dart';
import '../core/session.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'more_screen.dart';
import 'orders_screen.dart';
import 'pos/sales_screen.dart';
import 'products_screen.dart';
import '../widgets/amazon_nav.dart';
import 'questions_screen.dart';
import 'reviews_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int tab = 0;
  late final SyncState sync;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    sync = context.read<SyncState>();
    WidgetsBinding.instance.addObserver(this);
    sync.sync();
    timer = Timer.periodic(const Duration(seconds: 45), (_) => sync.sync());
    sync.addListener(_badge);
    _initPush();
  }

  Future<void> _initPush() async {
    final push = context.read<PushService>();
    final api = context.read<Session>().api;
    try {
      await push.loadFromMe(await api.get('auth/me'));
    } on ApiException {
      //
    }
    await push.refreshPermission();
    if (push.permission == 'notDetermined') await push.requestPermission();
    await push.syncToken();
    await push.attach(_openFromPush);
  }

  void _badge() => context.read<PushService>().setBadge(sync.newOrders);

  /// فتح القسم المرتبط بالإشعار
  void _openFromPush(Map<String, dynamic> d) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    final t = PushTarget.of(d);
    sync.bump();
    setState(() => tab = t.tab);
    final page = switch (t.kind) {
      'order' => OrderDetailScreen(orderId: t.id!),
      'product' => ProductDetailScreen(productId: t.id!),
      'reviews' => const ReviewsScreen(),
      'questions' => const QuestionsScreen(),
      'sale' => SaleDetailScreen(id: t.id!),
      _ => null,
    };
    if (page != null) nav.push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      sync.sync();
      context.read<PushService>().refreshPermission();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    sync.removeListener(_badge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Consumer<SyncState>(
      builder: (context, s, _) => Scaffold(
        body: IndexedStack(
          index: tab,
          children: [
            DashboardScreen(onOpenTab: (i) => setState(() => tab = i)),
            const OrdersScreen(),
            const ProductsScreen(),
            const CustomersScreen(),
            const MoreScreen(),
          ],
        ),
        bottomNavigationBar: AmazonNavBar(
          index: tab,
          onTap: (i) => setState(() => tab = i),
          items: [
            NavItem(icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, label: l.t('dashboard')),
            NavItem(icon: Icons.receipt_long_outlined, selectedIcon: Icons.receipt_long_rounded, label: l.t('orders'), badge: s.newOrders),
            NavItem(icon: Icons.inventory_2_outlined, selectedIcon: Icons.inventory_2_rounded, label: l.t('products')),
            NavItem(icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded, label: l.t('customers')),
            NavItem(icon: Icons.menu_rounded, selectedIcon: Icons.menu_open_rounded, label: l.t('more'), badge: s.pendingReviews),
          ],
        ),
      ),
    );
  }
}

/// وجهة الإشعار: التبويب والصفحة التي تُفتح عند الضغط عليه
class PushTarget {
  const PushTarget(this.tab, this.kind, [this.id]);

  final int tab;
  final String? kind; // order | product | reviews | questions | sale | null
  final int? id;

  static PushTarget of(Map<String, dynamic> d) {
    int? id(String k) => int.tryParse(d[k]?.toString() ?? '');
    switch (d['type']?.toString() ?? '') {
      case 'order_new' || 'order_status' || 'order_updated':
        final o = id('order_id');
        return PushTarget(1, o == null ? null : 'order', o);
      case 'low_stock':
        final p = id('product_id');
        return PushTarget(2, p == null ? null : 'product', p);
      // بيعة/تنبيه من المحل ← صفحة الفاتورة
      case 'pos_sale' || 'pos_alert':
        final sid = id('sale_id');
        return PushTarget(0, sid == null ? null : 'sale', sid);
      case 'review_new':
        // تقييم توصيل سيئ 😞 يصل بنفس النوع ومعه order_id ← يفتح الطلب نفسه
        final ro = id('order_id');
        if (ro != null) return PushTarget(1, 'order', ro);
        // سؤال عن منتج يصل بنفس النوع ومعه product_id فقط (التقييم معه review_id دائماً)
        if (id('review_id') == null && id('product_id') != null) return const PushTarget(4, 'questions');
        return const PushTarget(4, 'reviews');
      default:
        return const PushTarget(0, null);
    }
  }
}
