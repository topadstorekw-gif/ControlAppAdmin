import 'dart:convert';

import 'package:control_app_admin/screens/login_screen.dart';
import 'package:control_app_admin/screens/more_screen.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/screens/settings/store_status_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  Future<void> phone(WidgetTester t, {Size size = const Size(390, 844)}) async {
    t.view.physicalSize = size * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  group('اللغة والاتجاه', () {
    testWidgets('العربية من اليمين لليسار', (t) async {
      await phone(t);
      final env = TestEnv(lang: 'ar')..session.admin = null;
      await t.pumpWidget(env.wrap(const LoginScreen()));
      await t.pumpAndSettle();
      expect(Directionality.of(t.element(find.byKey(const Key('login')))), TextDirection.rtl);
      expect(find.text('تسجيل الدخول'), findsWidgets);
    });

    testWidgets('الإنجليزية من اليسار لليمين', (t) async {
      await phone(t);
      final env = TestEnv(lang: 'en')..session.admin = null;
      await t.pumpWidget(env.wrap(const LoginScreen()));
      await t.pumpAndSettle();
      expect(Directionality.of(t.element(find.byKey(const Key('login')))), TextDirection.ltr);
      expect(find.text('Sign in'), findsWidgets);
    });

    testWidgets('يعمل على الشاشات الصغيرة (iPhone SE) والكبيرة (Pro Max)', (t) async {
      for (final s in const [Size(320, 568), Size(375, 667), Size(430, 932)]) {
        await phone(t, size: s);
        final env = TestEnv()..session.admin = null;
        await t.pumpWidget(env.wrap(const LoginScreen()));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    });
  });

  group('تسجيل الدخول', () {
    testWidgets('يُظهر خطأ الخادم', (t) async {
      await phone(t);
      final env = TestEnv()..session.admin = null;
      env.api.token = null;
      env.server.on('POST', '/api/mobile/auth/login', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"بيانات الدخول غير صحيحة","code":"invalid"}}'), 422));
      await t.pumpWidget(env.wrap(const LoginScreen()));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('login')), 'admin');
      await t.enterText(find.byKey(const Key('password')), 'wrong');
      await t.tap(find.byKey(const Key('sign_in')));
      await t.pumpAndSettle();
      expect(find.text('بيانات الدخول غير صحيحة'), findsOneWidget);
      expect(env.session.signedIn, false);
    });

    testWidgets('ينجح ويحفظ الجلسة', (t) async {
      await phone(t);
      final env = TestEnv()..session.admin = null;
      env.api.token = null;
      env.server.on(
        'POST',
        '/api/mobile/auth/login',
        (_) => {
          'token': 'NEW',
          'admin': {'id': 1, 'name': 'A', 'role': 'owner'},
          'permissions': perms('owner'),
        },
      );
      await t.pumpWidget(env.wrap(const LoginScreen()));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('login')), 'admin');
      await t.enterText(find.byKey(const Key('password')), 'secret');
      await t.tap(find.byKey(const Key('sign_in')));
      await t.pumpAndSettle();
      expect(env.session.signedIn, true);
      expect(env.storage.secrets['token'], 'NEW');
    });
  });

  group('فتح وإغلاق المتجر', () {
    Map<String, dynamic> settings(bool site, bool buy) => {
      'store_status': {'site_enabled': site, 'purchase_enabled': buy, 'site_message': '', 'purchase_message': ''},
    };

    testWidgets('المالك يغلق المتجر (صيانة) بعد التأكيد', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      env.server
        ..on('GET', '/api/mobile/admin/settings', (_) => settings(true, true))
        ..on('PUT', '/api/mobile/store-status', (req) => {'message': 'تم', 'store_status': env.server.bodyOf(req)})
        ..on(
          'GET',
          '/api/mobile/sync',
          (_) => {
            'counts': {},
            'store_status': {'site_enabled': false},
          },
        );
      await t.pumpWidget(env.wrap(const StoreStatusScreen()));
      await t.pumpAndSettle();
      expect(find.text('المتجر مفتوح'), findsOneWidget);
      await t.tap(find.byKey(const Key('site_switch')));
      await t.pumpAndSettle();
      await t.tap(find.byType(FilledButton).last); // تأكيد
      await t.pumpAndSettle();
      final put = env.server.calls('PUT', '/api/mobile/store-status').single;
      expect(env.server.bodyOf(put)['site_enabled'], false);
      expect(find.text('المتجر مغلق (صيانة)'), findsOneWidget);
      expect(env.sync.storeStatus['site_enabled'], false);
    });

    testWidgets('الموظف يرى الحالة فقط', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('GET', '/api/mobile/admin/settings', (_) => settings(true, false));
      await t.pumpWidget(env.wrap(const StoreStatusScreen()));
      await t.pumpAndSettle();
      expect(find.text('عرض فقط حسب صلاحيتك'), findsOneWidget);
      final sw = t.widget<SwitchListTile>(find.byKey(const Key('site_switch')));
      expect(sw.onChanged, isNull);
    });
  });

  group('المخزون والطلبات', () {
    testWidgets('إضافة كمية للمخزون', (t) async {
      await phone(t);
      final env = TestEnv();
      env.server.on('POST', '/api/mobile/products/5/stock', (req) => {'message': 'تم', 'stock': 13});
      Map<String, dynamic>? result;
      await t.pumpWidget(
        env.wrap(
          Builder(
            builder: (c) => Scaffold(
              body: Center(
                child: TextButton(onPressed: () async => result = await showStockSheet(c, 5, 3, 2), child: const Text('open')),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('stock_qty')), '10');
      await t.pump();
      expect(find.text('3  →  13'), findsOneWidget);
      await t.tap(find.byKey(const Key('save_stock')));
      await t.pumpAndSettle();
      expect(env.server.bodyOf(env.server.requests.single), {'mode': 'add', 'qty': 10, 'low_stock_threshold': 2});
      expect(result?['stock'], 13);
    });

    testWidgets('تغيير حالة الطلب مع إشعار العميل', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on('POST', '/api/mobile/admin/orders/77/status', (req) => {'message': 'تم'});
      await t.pumpWidget(env.wrap(const Scaffold(body: StatusSheet(current: 'new', orderId: 77))));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('status_shipped')));
      await t.pump();
      await t.tap(find.byKey(const Key('save_status')));
      await t.pumpAndSettle();
      final b = env.server.bodyOf(env.server.requests.single);
      expect(b['status'], 'shipped');
      expect(b['notify'], true);
    });
  });

  group('الصلاحيات', () {
    testWidgets('الموظف لا يرى النسخ الاحتياطي وتحديث النظام', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      await t.pumpWidget(env.wrap(const MoreScreen()));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.campaign_rounded), findsNothing);
      await t.scrollUntilVisible(find.byIcon(Icons.power_settings_new_rounded), 200, scrollable: find.byType(Scrollable).first);
      expect(find.byIcon(Icons.power_settings_new_rounded), findsOneWidget);
      // آخر القائمة (النظام): لا نسخ احتياطي ولا تحديث للموظف
      await t.scrollUntilVisible(find.byIcon(Icons.logout_rounded), 200, scrollable: find.byType(Scrollable).first);
      expect(find.byIcon(Icons.backup_rounded), findsNothing);
      expect(find.byIcon(Icons.system_update_alt_rounded), findsNothing);
    });

    testWidgets('المالك يرى كل الأقسام', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      await t.pumpWidget(env.wrap(const MoreScreen()));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byIcon(Icons.system_update_alt_rounded), 200, scrollable: find.byType(Scrollable).first);
      expect(find.byIcon(Icons.system_update_alt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.backup_rounded), findsOneWidget);
    });
  });
}
