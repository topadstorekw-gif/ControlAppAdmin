import 'package:control_app_admin/screens/order_origin.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('قائمة الطلبات: شارة المصدر وفلتر القناة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/orders',
      (req) => {
        'orders': [
          {'id': 1, 'number': '123456', 'status': 'new', 'customer': 'سارة', 'total': 12, 'source': 'web', 'channel': 'instagram', 'channel_label': 'إنستغرام', 'created_at': '2026-12-12 10:00:00'},
          {'id': 2, 'number': '654321', 'status': 'new', 'customer': 'علي', 'total': 8, 'source': 'ios', 'channel': 'app', 'channel_label': null, 'created_at': '2026-12-12 10:00:00'},
        ],
        'page': 1,
        'pages': 1,
        'counts': {'all': 2},
        'channels': [
          {'code': 'instagram', 'label': 'إنستغرام', 'count': 1},
        ],
      },
    );
    await t.pumpWidget(env.wrap(const OrdersScreen()));
    await t.pumpAndSettle();
    expect(find.text('آيفون'), findsWidgets);
    expect(find.byKey(const Key('channel_filter')), findsOneWidget);
    final chip = find.text('إنستغرام  1');
    await t.dragUntilVisible(chip, find.descendant(of: find.byKey(const Key('channel_filter')), matching: find.byType(Scrollable)), const Offset(300, 0));
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['channel'], 'instagram');
  });

  testWidgets('بطاقة مصدر الطلب وجهاز العميل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    await t.pumpWidget(
      env.wrap(
        const Scaffold(
          body: SingleChildScrollView(
            child: OriginCard(
              origin: {
                'platform': 'web',
                'platform_label': 'الموقع',
                'channel_label': 'جوجل (إعلان)',
                'first_channel_label': 'إنستغرام',
                'device': 'آيفون · Safari',
                'utm': {'source': 'google', 'campaign': 'sale'},
                'ip': '1.2.3.4',
                'ip_country': 'KW',
                'ip_blocked': false,
                'other_orders_same_ip': 2,
                'visits': {'count': 3, 'pages': 12},
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('جوجل (إعلان)'), findsOneWidget);
    expect(find.text('إنستغرام'), findsOneWidget);
    expect(find.text('source: google · campaign: sale'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3 زيارة · 12 صفحة'), findsOneWidget);
  });
}
