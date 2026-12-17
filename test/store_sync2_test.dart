import 'dart:convert';

import 'package:control_app_admin/screens/pos/pos_core.dart';
import 'package:control_app_admin/screens/pos/pos_customers_screen.dart';
import 'package:control_app_admin/screens/pos/pos_hub_screen.dart';
import 'package:control_app_admin/screens/pos/reports_screen.dart';
import 'package:control_app_admin/screens/pos/used_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'pos_test.dart' show base, err;

/// مزامنة تحديثات المتجر (17 ديسمبر 2026): جرد المخزون PDF، نسيت رمز الكاشير، باركود المستعمل، جوال الخليج
void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('رأس المال: «جرد المخزون PDF» يرسل الاتجاه والفلتر والبحث', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/reports/capital-products',
        (_) => {
          'items': [
            {'id': 1, 'name': 'سماعة', 'qty': 4, 'cost': 2.5, 'capital': 10.0, 'used': false},
            {'id': 2, 'name': 'آيفون 13', 'qty': 1, 'cost': 120.0, 'capital': 120.0, 'used': true},
          ],
          'total': 130.0,
          'units': 5,
          'used_total': 120.0,
          'missing_cost': 0,
        },
      )
      ..on('GET', '$base/reports/stocktake.pdf', (_) => http.Response.bytes(utf8.encode('%PDF-1.4 test'), 200, headers: {'content-type': 'application/pdf'}));
    await t.pumpWidget(env.wrap(const Scaffold(body: CapitalProducts())));
    await t.pumpAndSettle();
    await tap(t, find.descendant(of: find.byKey(const Key('cp_kind')), matching: find.text('الأجهزة المستعملة')));
    await t.enterText(find.byType(TextField).first, 'آيفون');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('cp_stocktake')));
    expect(find.text('جرد المخزون PDF'), findsWidgets);
    await tap(t, find.text('A4 عرضي'));
    await tap(t, find.byKey(const Key('st_share')));
    final q = env.server.calls('GET', '$base/reports/stocktake.pdf').single.url.queryParameters;
    expect(q['orientation'], 'landscape');
    expect(q['kind'], 'used');
    expect(q['q'], 'آيفون');
  });

  testWidgets('رمز الكاشير: المالك «نسيت الرمز؟» ← كلمة المرور ← pin/reset ثم يُعاد الطلب', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    var reset = false;
    env.server
      ..on('GET', '$base/boot', (req) {
        if (!reset) return err(423, {'message': 'أدخل رمز الكاشير (PIN).', 'code': 'pin_required'});
        return {
          'ready': true,
          'can': {'see_cost': true},
        };
      })
      ..on('POST', '$base/pin/reset', (req) {
        if (jsonDecode(req.body)['password'] != 'secret') {
          return err(422, {
            'message': 'تحقق من البيانات',
            'fields': {
              'password': ['كلمة المرور غير صحيحة.'],
            },
          });
        }
        reset = true;
        return {'message': 'تم إيقاف رمز الكاشير الإلزامي.'};
      });
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('رمز الكاشير (PIN)'), findsOneWidget);
    await t.tap(find.byKey(const Key('pin_forgot')));
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byKey(const Key('pin_reset_pass')), 'wrong');
    await t.tap(find.byKey(const Key('pin_reset_ok')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('كلمة المرور غير صحيحة.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('pin_reset_pass')), 'secret');
    await t.tap(find.byKey(const Key('pin_reset_ok')));
    await t.pumpAndSettle();
    expect(find.text('رمز الكاشير (PIN)'), findsNothing);
    expect(env.server.calls('GET', '$base/boot').length, 2);
    expect(env.api.extraHeaders.containsKey('X-POS-User'), isFalse);
    env.api.extraHeaders.clear();
  });

  testWidgets('رمز الكاشير: «نسيت الرمز؟» للمالك فقط', (t) async {
    await phone(t);
    final env = TestEnv(role: 'manager');
    env.server.on('GET', '$base/boot', (req) => err(423, {'message': 'أدخل رمز الكاشير (PIN).', 'code': 'pin_required'}));
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('رمز الكاشير (PIN)'), findsOneWidget);
    expect(find.byKey(const Key('pin_forgot')), findsNothing);
  });

  testWidgets('الأجهزة المستعملة: الباركود يظهر في البطاقة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/used',
      (_) => {
        'devices': [
          {
            'id': 4,
            'variant_id': 40,
            'name': 'آيفون 13',
            'serials': ['356789012345678'],
            'available': ['356789012345678'],
            'sold': [],
            'price': 150.0,
            'barcode': '356789012345678',
            'stock': 1,
            'date': '2026-12-17',
          },
        ],
        'summary': {'count': 1, 'sell': 150.0},
      },
    );
    await t.pumpWidget(env.wrap(const UsedDevicesScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('used_barcode_4')), findsOneWidget);
    expect(find.textContaining('باركود 356789012345678'), findsOneWidget);
  });

  testWidgets('الجوال: قائمة الدول خليجية فقط (ودولة الرقم المحفوظ)، وصفحة العميل تعرض الرقم المحلي مع شارة الدولة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    await t.pumpWidget(
      env.wrap(
        Scaffold(
          body: PhoneInput(initial: '201012345678', onChanged: (_) {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('cc_pick')));
    for (final c in gccCodes) {
      expect(find.byKey(Key('cc_$c')), findsOneWidget);
    }
    expect(find.byKey(const Key('cc_20')), findsOneWidget); // دولة الرقم المحفوظ تبقى
    expect(find.byKey(const Key('cc_962')), findsNothing);
    expect(find.text('+965'), findsNothing); // العلم + اسم الدولة فقط

    final env2 = TestEnv(role: 'owner');
    env2.server.on(
      'GET',
      '$base/customers/9',
      (_) => {
        'customer': {'id': 9, 'name': 'أحمد', 'phone': '96550001234', 'created_at': '2026-12-01'},
        'sales': [],
      },
    );
    await t.pumpWidget(env2.wrap(const PosCustomerScreen(id: 9)));
    await t.pumpAndSettle();
    final badge = find.byKey(const Key('pc_phone_badge'));
    expect(find.descendant(of: badge, matching: find.text('50001234')), findsOneWidget);
    expect(find.descendant(of: badge, matching: find.text('🇰🇼 +965')), findsOneWidget);
  });
}
