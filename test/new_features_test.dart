import 'dart:convert';

import 'package:control_app_admin/core/api_client.dart';
import 'package:control_app_admin/core/theme.dart';
import 'package:control_app_admin/screens/marketing/coupons_screen.dart';
import 'package:control_app_admin/screens/settings/appearance_screen.dart';
import 'package:control_app_admin/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Map<String, dynamic> _coupons() => {
  'settings': {'codes_enabled': true, 'offers_enabled': true},
  'countries': [
    {'code': 'KW', 'name': 'الكويت'},
  ],
  'categories': [],
  'brands': [],
  'coupons': [
    {
      'id': 1, 'code': 'SALE10', 'title': null, 'is_auto': false, 'type': 'percent', 'value': 10, 'state': 'active', 'is_active': true, 'label': 'خصم 10%', //
      'applies_to': 'all', 'customer_scope': 'all', 'target_ids': [], 'exclude_ids': [], 'countries': [], 'used_count': 3, 'usage_limit': 100,
      'stats': {'orders': 3, 'discount': 4.5, 'sales': 40},
    },
    {
      'id': 2, 'code': 'OFFER-X', 'title': 'عرض الجمعة', 'is_auto': true, 'type': 'fixed', 'value': 2, 'state': 'expired', 'is_active': true, 'label': 'خصم 2 د.ك', //
      'applies_to': 'all', 'customer_scope': 'all', 'target_ids': [], 'exclude_ids': [], 'countries': [], 'used_count': 0, 'usage_limit': null,
      'stats': {'orders': 0, 'discount': 0, 'sales': 0},
    },
  ],
};

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('الكوبونات: القائمة والتبويبات وإيقاف خانة الكود', (t) async {
    await phone(t);
    final env = TestEnv(role: 'manager');
    env.server
      ..on('GET', '/api/mobile/admin/coupons', (_) => _coupons())
      ..on('PUT', '/api/mobile/admin/coupons/settings', (req) => {'message': 'تم الحفظ.', 'settings': env.server.bodyOf(req)});
    await t.pumpWidget(env.wrap(const CouponsScreen()));
    await t.pumpAndSettle();
    expect(find.text('SALE10'), findsOneWidget);
    expect(find.text('عرض الجمعة'), findsOneWidget);
    // تبويب «منتهي» يعرض العرض المنتهي فقط
    final expired = find.descendant(of: find.byType(ChoiceChip), matching: find.textContaining('منتهي'));
    await t.dragUntilVisible(expired, find.descendant(of: find.byType(FilterChips), matching: find.byType(Scrollable)), const Offset(150, 0));
    await t.ensureVisible(expired);
    await t.pumpAndSettle();
    await t.tap(expired);
    await t.pumpAndSettle();
    expect(find.text('SALE10'), findsNothing);
    expect(find.text('عرض الجمعة'), findsOneWidget);
    await t.tap(find.byKey(const Key('codes_enabled')));
    await t.pumpAndSettle();
    final body = env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/coupons/settings').single);
    expect(body, {'codes_enabled': false, 'offers_enabled': true});
  });

  testWidgets('الكوبونات: الموظف يعرض فقط (بدون زر إضافة)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'staff');
    env.server.on('GET', '/api/mobile/admin/coupons', (_) => _coupons());
    await t.pumpWidget(env.wrap(const CouponsScreen()));
    await t.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(t.widget<SwitchListTile>(find.byKey(const Key('codes_enabled'))).onChanged, isNull);
  });

  testWidgets('كوبون جديد: يرسل الحقول للخادم', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('POST', '/api/mobile/admin/coupons', (_) => {'message': 'تم إنشاء الكوبون.', 'coupon': {}});
    await t.pumpWidget(env.wrap(CouponFormScreen(meta: _coupons())));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'الكود'), 'eid25');
    await t.enterText(find.widgetWithText(TextField, 'قيمة الخصم'), '25');
    await t.scrollUntilVisible(find.byKey(const Key('save_coupon')), 300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.byKey(const Key('save_coupon')));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/coupons').single);
    expect(b['code'], 'eid25');
    expect(b['type'], 'percent');
    expect(b['value'], 25);
    expect(b['applies_to'], 'all');
    expect(b['is_auto'], false);
  });

  testWidgets('المظهر: تغيير الخط والوضع يُحفظ', (t) async {
    await phone(t);
    final env = TestEnv();
    await t.pumpWidget(env.wrap(const AppearanceScreen()));
    await t.pumpAndSettle();
    expect(env.session.font, AppFont.defaultId);
    await t.tap(find.byKey(const Key('font_almarai')));
    await t.pumpAndSettle();
    expect(env.session.font, 'almarai');
    expect(env.storage.values['font'], 'almarai');
    await t.tap(find.text('داكن'));
    await t.pumpAndSettle();
    expect(env.session.themeMode, ThemeMode.dark);
    expect(env.storage.values['theme'], 'dark');
  });

  test('الخطوط الثلاثة متاحة والافتراضي Cairo', () {
    expect(AppFont.all.map((f) => f.family), containsAll(['Cairo', 'IBMPlexSansArabic', 'Almarai']));
    expect(AppFont.of('unknown').family, 'Cairo');
    expect(AppTheme.build(Brightness.light, font: 'plex').textTheme.bodyMedium?.fontFamily, 'IBMPlexSansArabic');
  });

  group('الفاتورة PDF', () {
    test('getBytes يحمّل الملف بالتوكن', () async {
      final s = FakeServer()..on('GET', '/api/mobile/admin/orders/5/invoice.pdf', (_) => http.Response.bytes(utf8.encode('%PDF-1.4 test'), 200, headers: {'content-type': 'application/pdf'}));
      final api = ApiClient(client: s.client)
        ..baseUrl = 'https://shop.test'
        ..token = 'T';
      final b = await api.getBytes('admin/orders/5/invoice.pdf');
      expect(utf8.decode(b), startsWith('%PDF'));
      expect(s.requests.single.headers['Authorization'], 'Bearer T');
    });

    test('خطأ الخادم (صفحة HTML) يظهر سببه بالعربي', () async {
      final s = FakeServer()
        ..on('GET', '/api/mobile/admin/orders/5/invoice.pdf', (_) => http.Response.bytes(utf8.encode('<html><body><h1>تعذّر إنشاء الفاتورة</h1><p>إضافة gd غير مفعّلة</p></body></html>'), 500));
      final api = ApiClient(client: s.client)
        ..baseUrl = 'https://shop.test'
        ..token = 'T';
      try {
        await api.getBytes('admin/orders/5/invoice.pdf');
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.message, contains('إضافة gd غير مفعّلة'));
        expect(e.status, 500);
      }
    });
  });
}
