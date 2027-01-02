import 'package:control_app_admin/core/push.dart';
import 'package:control_app_admin/screens/home_shell.dart';
import 'package:control_app_admin/screens/more_screen.dart';
import 'package:control_app_admin/screens/questions_screen.dart';
import 'package:control_app_admin/screens/reviews_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Future<void> phone(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844) * 3;
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('المزامنة', () {
    test('العدادات وتغيّر النسخة عند وجود تحديثات من لوحة الويب', () async {
      final env = TestEnv();
      var n = 0;
      env.server.on('GET', '/api/mobile/sync', (req) {
        n++;
        return {
          'server_time': '2026-12-08 10:0$n:00',
          'counts': {'new_orders': n * 2, 'pending_reviews': 1},
          'store_status': {'site_enabled': n == 1},
          'orders_changed': n == 1 ? 0 : 3,
        };
      });
      await env.sync.sync();
      expect(env.sync.newOrders, 2);
      expect(env.sync.version, 0);
      expect(env.sync.storeStatus['site_enabled'], true);
      await env.sync.sync();
      expect(env.sync.newOrders, 4);
      expect(env.sync.version, 1);
      expect(env.sync.storeStatus['site_enabled'], false);
      expect(env.server.requests.last.url.queryParameters['since'], '2026-12-08 10:01:00');
    });
  });

  group('الإشعارات', () {
    const ch = MethodChannel('com.topadstore.admin/push');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    Future<void> native(String method, Object args) async {
      await messenger.handlePlatformMessage(ch.name, const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)), (_) {});
      await Future<void>.delayed(Duration.zero);
    }

    test('رمز APNs يُرسل للمتجر مع البيئة', () async {
      final env = TestEnv();
      env.server.on(
        'POST',
        '/api/mobile/device',
        (req) => {
          'registered': true,
          'server_ready': true,
          'prefs': {'low_stock': false},
        },
      );
      final push = PushService(env.api, channel: ch);
      await native('onToken', {'token': 'abcdef0123', 'env': 'sandbox'});
      final body = env.server.bodyOf(env.server.calls('POST', '/api/mobile/device').single);
      expect(body, {'apns_token': 'abcdef0123', 'apns_env': 'sandbox'});
      expect(push.registered, true);
      expect(push.prefs['low_stock'], false);
      expect(push.prefs['order_new'], true);
    });

    test('الضغط على إشعار والتطبيق مغلق يفتح القسم بعد الدخول', () async {
      final env = TestEnv();
      messenger.setMockMethodCallHandler(ch, (call) async => call.method == 'getInitialNotification' ? {'type': 'order_new', 'order_id': '42'} : null);
      final push = PushService(env.api, channel: ch);
      final opened = <Map<String, dynamic>>[];
      await push.attach(opened.add);
      expect(opened.single['order_id'], '42');
      await native('onNotificationTap', {
        'data': {'type': 'review_new', 'review_id': 9},
      });
      expect(opened.last['type'], 'review_new');
      messenger.setMockMethodCallHandler(ch, null);
    });

    testWidgets('إشعار سؤال يفتح صفحة الأسئلة، وإشعار تقييم يفتح التقييمات', (t) async {
      await phone(t);
      for (final (data, page) in [
        ({'type': 'review_new', 'product_id': 3}, QuestionsScreen),
        ({'type': 'review_new', 'review_id': 9, 'product_id': 3}, ReviewsScreen),
      ]) {
        final env = TestEnv();
        messenger.setMockMethodCallHandler(ch, (call) async => call.method == 'getInitialNotification' ? data : null);
        await t.pumpWidget(KeyedSubtree(key: UniqueKey(), child: env.wrap(const HomeShell())));
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(page), findsOneWidget);
        expect(find.byType(page == QuestionsScreen ? ReviewsScreen : QuestionsScreen), findsNothing);
        await t.pumpWidget(const SizedBox());
      }
      messenger.setMockMethodCallHandler(ch, null);
    });

    testWidgets('«المزيد»: أسئلة المنتجات تحت التقييمات', (t) async {
      await phone(t);
      await t.pumpWidget(TestEnv(role: 'staff').wrap(const MoreScreen()));
      await t.pumpAndSettle();
      final q = find.text('أسئلة المنتجات');
      await t.scrollUntilVisible(q, 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(t.getTopLeft(q).dy, greaterThan(t.getTopLeft(find.text('التقييمات')).dy));
      await t.tap(q);
      await t.pumpAndSettle();
      expect(find.byType(QuestionsScreen), findsOneWidget);
    });

    test('تفضيلات الإشعارات تُحفظ', () async {
      final env = TestEnv();
      env.server.on('POST', '/api/mobile/device', (req) => {'prefs': env.server.bodyOf(req)['prefs'], 'message': 'تم'});
      final push = PushService(env.api, channel: ch);
      final msg = await push.savePrefs({...push.prefs, 'order_updated': false});
      expect(msg, 'تم');
      expect(push.prefs['order_updated'], false);
    });
  });

  group('وجهة الإشعار', () {
    test('كل نوع يفتح القسم الصحيح', () {
      var t = PushTarget.of({'type': 'order_new', 'order_id': '7'});
      expect([t.tab, t.kind, t.id], [1, 'order', 7]);
      t = PushTarget.of({'type': 'order_status', 'order_id': 8});
      expect([t.kind, t.id], ['order', 8]);
      t = PushTarget.of({'type': 'order_updated'});
      expect([t.tab, t.kind], [1, null]);
      t = PushTarget.of({'type': 'low_stock', 'product_id': '3'});
      expect([t.tab, t.kind, t.id], [2, 'product', 3]);
      t = PushTarget.of({'type': 'review_new', 'review_id': '1'});
      expect(t.kind, 'reviews');
      t = PushTarget.of({'type': 'review_new', 'review_id': 9, 'product_id': 3}); // التقييم الفعلي من المتجر
      expect(t.kind, 'reviews');
      // سؤال عن منتج ❓ يصل بنفس النوع ومعه product_id فقط ← صفحة الأسئلة
      t = PushTarget.of({'type': 'review_new', 'product_id': 3});
      expect([t.tab, t.kind], [4, 'questions']);
      // تقييم توصيل سيئ 😞 يصل بنفس النوع ومعه order_id ← الطلب نفسه
      t = PushTarget.of({'type': 'review_new', 'order_id': '12', 'number': '1012'});
      expect([t.tab, t.kind, t.id], [1, 'order', 12]);
      // بيعة/تنبيه من المحل ← صفحة الفاتورة
      t = PushTarget.of({'type': 'pos_sale', 'sale_id': '77'});
      expect([t.tab, t.kind, t.id], [0, 'sale', 77]);
      t = PushTarget.of({'type': 'pos_alert', 'sale_id': 78, 'kind': 'discount'});
      expect([t.kind, t.id], ['sale', 78]);
      t = PushTarget.of({'type': 'test'});
      expect([t.tab, t.kind], [0, null]);
    });
  });
}
