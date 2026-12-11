import 'package:control_app_admin/screens/catalog/slider_screen.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/settings/delivery_hours_screen.dart';
import 'package:control_app_admin/screens/settings/shipping_screen.dart';
import 'package:control_app_admin/screens/shipment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  const carriers = [
    {'code': 'courier', 'name': 'مندوب المتجر', 'auto_url': false},
    {'code': 'dhl', 'name': 'DHL', 'auto_url': true},
    {'code': 'other', 'name': 'شركة شحن أخرى', 'auto_url': false},
  ];

  group('الشحن ورقم التتبع', () {
    testWidgets('تغيير الحالة إلى «تم الشحن» مع DHL ورقم التتبع', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('POST', '/api/mobile/admin/orders/77/status', (req) => {'message': 'تم'});
      await t.pumpWidget(
        env.wrap(
          const Scaffold(
            body: StatusSheet(current: 'processing', orderId: 77, order: {'carriers': carriers}),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('carrier_dhl')), findsNothing);
      await t.tap(find.byKey(const Key('status_shipped')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('carrier_dhl')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('tracking_number')), 'JD0145');
      await t.ensureVisible(find.byKey(const Key('save_status')));
      await t.tap(find.byKey(const Key('save_status')));
      await t.pumpAndSettle();
      final b = env.server.bodyOf(env.server.requests.single);
      expect(b['status'], 'shipped');
      expect(b['shipment'], {'carrier': 'dhl', 'number': 'JD0145'});
    });

    testWidgets('بدون اختيار شركة لا يُرسل shipment', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('POST', '/api/mobile/admin/orders/77/status', (req) => {'message': 'تم'});
      await t.pumpWidget(
        env.wrap(
          const Scaffold(
            body: StatusSheet(current: 'new', orderId: 77, order: {'carriers': carriers}),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('status_shipped')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('save_status')));
      await t.tap(find.byKey(const Key('save_status')));
      await t.pumpAndSettle();
      expect(env.server.bodyOf(env.server.requests.single).containsKey('shipment'), isFalse);
    });

    testWidgets('بطاقة الشحن: شركة أخرى مع الاسم والرابط وإرسال للعميل', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('PUT', '/api/mobile/admin/orders/9/shipment', (req) => {'message': 'تم حفظ معلومات الشحن.', 'order': {}});
      await t.pumpWidget(env.wrap(const Scaffold(body: ShipmentSheet(orderId: 9, order: {'carriers': carriers}))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('carrier_other')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('carrier_name')), 'سمسا');
      await t.enterText(find.byKey(const Key('tracking_number')), 'SM-1');
      await t.enterText(find.byKey(const Key('tracking_url')), 'https://smsa.example/t/SM-1');
      await t.tap(find.byKey(const Key('ship_notify')));
      await t.ensureVisible(find.byKey(const Key('save_shipment')));
      await t.tap(find.byKey(const Key('save_shipment')));
      await t.pumpAndSettle();
      expect(env.server.bodyOf(env.server.requests.single), {
        'shipment': {'carrier': 'other', 'name': 'سمسا', 'number': 'SM-1', 'url': 'https://smsa.example/t/SM-1'},
        'notify': true,
      });
    });

    testWidgets('عرض معلومات الشحن ورابط التتبع', (t) async {
      await phone(t);
      final env = TestEnv();
      await t.pumpWidget(
        env.wrap(
          Scaffold(
            body: ListView(
              children: [
                ShipmentCard(
                  canEdit: true,
                  onEdit: () {},
                  order: const {
                    'shipment': {'carrier': 'aramex', 'carrier_name': 'أرامكس', 'is_courier': false, 'tracking_number': '123', 'tracking_url': 'https://aramex.com/t/123'},
                  },
                ),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('أرامكس'), findsOneWidget);
      expect(find.text('123'), findsOneWidget);
      expect(find.byKey(const Key('open_tracking')), findsOneWidget);
    });
  });

  Map<String, dynamic> settingsWith(Map? dh) => {
    'store': {'name_ar': 'م'},
    'customer_accounts': {},
    'shipping': {
      'default_weight_kg': 0.5,
      'kw': {'enabled': true},
      'countries': {},
    },
    'delivery_hours': ?dh,
    'country_names': {'KW': 'الكويت', 'SA': 'السعودية'},
  };

  testWidgets('شاشة أوقات التوصيل: تعديل وحفظ', (t) async {
    await phone(t);
    final env = TestEnv(role: 'manager');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/settings',
        (_) => settingsWith({
          'enabled': true,
          'from': '23:00',
          'to': '14:00',
          'message': 'من {from} إلى {to}',
          'countries': ['KW'],
          'show_cart': true,
          'show_checkout': true,
        }),
      )
      ..on('PUT', '/api/mobile/admin/settings', (_) => {'message': 'تم حفظ الإعدادات.'});
    await t.pumpWidget(env.wrap(const DeliveryHoursScreen()));
    await t.pumpAndSettle();
    expect(find.text('11:00 م'), findsOneWidget);
    expect(find.text('2:00 م'), findsOneWidget);
    expect(find.text('من 11:00 م إلى 2:00 م'), findsOneWidget); // المعاينة
    await t.tap(find.byKey(const Key('dh_enabled')));
    await t.enterText(find.byKey(const Key('dh_message')), 'نوصل بكرة');
    await t.pump();
    await t.tap(find.byKey(const Key('save_dh')));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/settings').single);
    expect(b['delivery_hours'], {
      'enabled': false,
      'from': '23:00',
      'to': '14:00',
      'message': 'نوصل بكرة',
      'countries': ['KW'],
      'show_cart': true,
      'show_checkout': true,
    });
    expect(b.containsKey('shipping'), isFalse);
  });

  testWidgets('أوقات التوصيل: المتجر القديم يظهر له تنبيه التحديث', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '/api/mobile/admin/settings', (_) => settingsWith(null));
    await t.pumpWidget(env.wrap(const DeliveryHoursScreen()));
    await t.pumpAndSettle();
    expect(find.text('يحتاج تحديث المتجر'), findsOneWidget);
    expect(find.byKey(const Key('save_dh')), findsNothing);
  });

  testWidgets('الشحن: رابط لشاشة أوقات التوصيل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/settings',
      (_) => settingsWith({'enabled': true, 'from': '23:00', 'to': '14:00', 'message': 'x', 'countries': [], 'show_cart': true, 'show_checkout': true}),
    );
    await t.pumpWidget(env.wrap(const ShippingScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_delivery_hours')));
    await t.pumpAndSettle();
    expect(find.byType(DeliveryHoursScreen), findsOneWidget);
  });

  group('السلايدر', () {
    Map<String, dynamic> slider() => {
      'slider': {
        'enabled': true,
        'autoplay': false,
        'interval': 5,
        'effect': 'slide',
        'shadow': {'enabled': true, 'strength': 40, 'color': '#0f1111'},
        'slides': [
          {
            'id': 'a1',
            'active': true,
            'alt': 'عرض',
            'image': {
              'desktop': {'url': 'uploads/a.webp', 'w': 1600, 'h': 500},
            },
            'link_type': 'category',
            'link_id': 3,
            'link_url': '',
            'new_tab': false,
          },
          {
            'id': 'b2',
            'active': true,
            'alt': '',
            'image': {
              'desktop': {'url': 'uploads/b.webp', 'w': 1600, 'h': 500},
              'mobile': {'url': 'uploads/bm.webp', 'w': 800, 'h': 400},
            },
            'link_type': 'none',
            'link_id': null,
            'link_url': '',
            'new_tab': false,
          },
        ],
      },
      'effects': {'slide': 'انزلاق', 'fade': 'تلاشي'},
      'categories': [
        {'id': 3, 'name_ar': 'عطور', 'parent_id': null},
      ],
      'brands': [],
      'products': [],
    };

    testWidgets('إيقاف شريحة وتغيير الحركة يُحفظان فوراً', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      env.server
        ..on('GET', '/api/mobile/admin/slider', (_) => slider())
        ..on('PUT', '/api/mobile/admin/slider', (req) => {'slider': env.server.bodyOf(req), 'message': 'تم حفظ السلايدر.'});
      await t.pumpWidget(env.wrap(const SliderScreen()));
      await t.pumpAndSettle();
      expect(find.text('قسم: عطور'), findsOneWidget);
      await t.tap(find.byKey(const Key('effect_fade')));
      await t.pumpAndSettle();
      var b = env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/slider').last);
      expect(b['effect'], 'fade');
      await t.scrollUntilVisible(find.byKey(const Key('slide_active_1')), 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('slide_active_1')));
      await t.pumpAndSettle();
      b = env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/slider').last);
      final slides = (b['slides'] as List).cast<Map>();
      expect(slides[1]['active'], false);
      expect(slides[1]['image'], {
        'desktop': {'url': 'uploads/b.webp'},
        'mobile': {'url': 'uploads/bm.webp'},
      });
      expect(slides[0]['link_type'], 'category');
      expect(slides[0]['link_id'], 3);
      expect(b['shadow'], {'enabled': true, 'strength': 40, 'color': '#0f1111'});
    });

    testWidgets('الموظف يعرض فقط', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('GET', '/api/mobile/admin/slider', (_) => slider());
      await t.pumpWidget(env.wrap(const SliderScreen()));
      await t.pumpAndSettle();
      expect(t.widget<SwitchListTile>(find.byKey(const Key('slider_enabled'))).onChanged, isNull);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    });
  });
}
