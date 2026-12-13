import 'dart:convert';

import 'package:control_app_admin/screens/dashboard_screen.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/pos/expenses_screen.dart';
import 'package:control_app_admin/screens/pos/pos_core.dart';
import 'package:control_app_admin/screens/pos/pos_customers_screen.dart';
import 'package:control_app_admin/screens/pos/pos_hub_screen.dart';
import 'package:control_app_admin/screens/pos/purchases_screen.dart';
import 'package:control_app_admin/screens/pos/sales_screen.dart';
import 'package:control_app_admin/screens/pos/sell_screen.dart';
import 'package:control_app_admin/screens/pos/stock_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const base = '/api/mobile/admin/systempos';

http.Response err(int status, Map<String, dynamic> e) => http.Response.bytes(utf8.encode(jsonEncode({'error': e})), status, headers: {'content-type': 'application/json'});

Map<String, dynamic> product(int id, {double price = 10, int stock = 5, bool serial = false, double? cost}) => {
  'variant_id': id,
  'product_id': id * 10,
  'name': 'منتج $id',
  'variant': null,
  'price': price,
  'stock': stock,
  'low_stock': 2,
  'is_service': false,
  'is_visible': true,
  'image': null,
  'track_serial': serial,
  'cost': ?cost,
};

Map<String, dynamic> sellBoot({bool supervisor = true}) => {
  'settings': {'show_images': false, 'credit': true},
  'held': 1,
  'supervisor': supervisor,
  'sees_cost': true,
  'categories': [
    {'id': 1, 'name': 'جوالات', 'parent_id': null},
  ],
  'brands': [
    {'id': 3, 'name': 'Apple'},
  ],
  'whatsapp': false,
};

Map<String, dynamic> sale({double due = 0, String status = 'completed'}) => {
  'id': 77,
  'number': 'S-000077',
  'receipt_url': 'https://shop.test/r/abc',
  'status': status,
  'total': 20.0,
  'paid': 20.0 - due,
  'change': due > 0 ? 0 : 5.0,
  'due': due,
  'subtotal': 20.0,
  'discount': 0,
  'rounding': 0,
  'refunded': 0,
  'customer': null,
  'cashier': 'Admin',
  'created_at': '2026-12-12 10:00:00',
  'completed_at': '2026-12-12 10:00:00',
  'profit': 6.0,
  'cost': 14.0,
  'items': [
    {
      'id': 1,
      'name': 'آيفون 16',
      'variant': '128GB',
      'qty': 1,
      'returned_qty': 0,
      'unit_price': 20.0,
      'list_price': 20.0,
      'discount': 0,
      'line_total': 20.0,
      'serials': ['356789012345678'],
      'warranty_months': 12,
      'warranty_start': '2026-12-12',
      'warranty_until': '2027-12-12',
    },
  ],
  'payments': [
    {'id': 1, 'method': 'cash', 'method_label': 'كاش', 'amount': 25.0, 'kind': 'payment', 'at': '2026-12-12 10:00:00', 'cashier': 'Admin'},
  ],
};

void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  setUp(() {
    Pos.cashier = null;
    Pos.role = null;
  });

  void sellRoutes(TestEnv env, {bool supervisor = true}) {
    env.server
      ..on('GET', '$base/sell/boot', (_) => sellBoot(supervisor: supervisor))
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1), product(2, price: 5.5, serial: true)],
          'total': 2,
          'page': 1,
          'pages': 1,
        },
      );
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets('رمز الكاشير: 423 يفتح نافذة PIN ثم يعيد الطلب برأس X-POS-User', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    var n = 0;
    env.server
      ..on('GET', '$base/boot', (req) {
        n++;
        if (req.headers['X-POS-User'] != 'pos-token') {
          return err(423, {'message': 'أدخل رمز الكاشير (PIN).', 'code': 'pin_required'});
        }
        return {
          'ready': true,
          'can': {'see_cost': false},
        };
      })
      ..on(
        'POST',
        '$base/pin/login',
        (req) => {
          'token': 'pos-token',
          'user': {'name': 'سارة', 'role': 'cashier'},
        },
      );
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    // الهيكل المتحرك (Skeleton) خلف النافذة لا يتوقف، فلا نستخدم pumpAndSettle هنا
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('رمز الكاشير (PIN)'), findsOneWidget);
    for (final d in ['1', '2', '3', '4']) {
      await t.tap(find.byKey(Key('pin_$d')));
    }
    await t.tap(find.byKey(const Key('pin_✓')));
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('POST', '$base/pin/login').single)['pin'], '1234');
    expect(n, 2);
    expect(Pos.cashier, 'سارة');
    expect(find.text('الكاشير: سارة'), findsOneWidget);
    // الكاشير لا يرى التقارير والمشتريات
    expect(find.byKey(const Key('hub_reports')), findsNothing);
    expect(find.byKey(const Key('hub_sales')), findsOneWidget);
    env.api.extraHeaders.clear();
  });

  testWidgets('البيع: إضافة منتج، الدفع كاش بالباقي، ثم شاشة تم البيع', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server.on('POST', '$base/sales', (req) => {'message': 'تم', 'sale': sale()});
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    expect(find.text('2 قطعة'), findsOneWidget);
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('qty_1')), findsOneWidget);
    // تراجع ثم إعادة
    await t.tap(find.byKey(const Key('minus_1')));
    await t.pumpAndSettle();
    expect(find.text('1'), findsWidgets);
    await t.tap(find.byKey(const Key('act_undo')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('checkout_total')), findsOneWidget);
    await t.enterText(find.byKey(const Key('tendered')), '25');
    await t.pump();
    expect(find.text('الباقي للعميل: 5.000 د.ك'), findsOneWidget);
    await tap(t, find.byKey(const Key('checkout_ok')));
    final body = env.server.bodyOf(env.server.calls('POST', '$base/sales').single);
    expect(body['items'], [
      {'variant_id': 1, 'qty': 2, 'discount': 0.0},
    ]);
    expect(body['payments'], [
      {'method': 'cash', 'amount': 25.0},
    ]);
    expect(body['client_ref'], startsWith('app-'));
    expect(body.containsKey('unpaid'), isFalse);
    expect(find.text('تم البيع ✓'), findsOneWidget);
    expect(find.textContaining('الباقي للعميل: 5.000'), findsOneWidget);
  });

  testWidgets('البيع غير المدفوع عند الاستلام: unpaid + cod + طريقة cod', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server
      ..on('POST', '$base/sales', (req) => {'message': 'تم', 'sale': sale(due: 20)})
      ..on(
        'GET',
        '$base/customers',
        (_) => {
          'customers': [
            {'id': 9, 'phone': '96550001111', 'name': 'أحمد', 'due': 0},
          ],
          'total': 1,
          'page': 1,
          'pages': 1,
        },
      );
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('choice_cod')));
    await t.tap(find.byKey(const Key('choice_false')));
    await t.pumpAndSettle();
    expect(find.text('حفظ الفاتورة (غير مدفوعة)'), findsOneWidget);
    // غير مدفوعة بدون عميل: يُطلب اختيار العميل أولاً
    await tap(t, find.byKey(const Key('checkout_ok')));
    expect(env.server.calls('POST', '$base/sales'), isEmpty);
    await t.enterText(find.byKey(const Key('cust_phone')), '50001111');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cust_9')));
    await t.pumpAndSettle();
    final body = env.server.bodyOf(env.server.calls('POST', '$base/sales').single);
    expect(body['customer'], isNotNull);
    expect(body['unpaid'], true);
    expect(body['cod'], true);
    expect(body['payments'], [
      {'method': 'cod'},
    ]);
    expect(find.textContaining('غير مدفوع (مستحق)'), findsOneWidget);
  });

  testWidgets('البيع بأقل من التكلفة: المشرف يتجاوز بـ override', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server.on('POST', '$base/sales', (req) {
      if (env.server.bodyOf(req)['override'] == true) return {'message': 'تم', 'sale': sale()};
      return err(422, {
        'message': 'تحقق',
        'fields': {
          'below_cost': ['البيع بأقل من التكلفة: منتج 1'],
        },
      });
    });
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('checkout_ok')));
    expect(find.textContaining('هل تريد التجاوز كمشرف؟'), findsOneWidget);
    await t.tap(find.text('بيع'));
    await t.pumpAndSettle();
    expect(env.server.calls('POST', '$base/sales').length, 2);
    expect(find.text('تم البيع ✓'), findsOneWidget);
  });

  testWidgets('المنتج بالرقم التسلسلي يطلب IMEI قبل الدفع، والخصم يطلب السبب', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    expect(find.text('IMEI/سيريال: 0/1'), findsOneWidget);
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    // نافذة السطر تفتح لكتابة الرقم
    await t.enterText(find.widgetWithText(TextField, 'IMEI / الأرقام التسلسلية (رقم في كل سطر)'), '356789012345678');
    await tap(t, find.byKey(const Key('line_save')));
    expect(find.text('IMEI/سيريال: 1/1'), findsOneWidget);
    // خصم 10% بدون سبب ← رسالة
    await t.tap(find.byKey(const Key('act_discount')));
    await t.pumpAndSettle();
    await t.tap(find.text('10%'));
    await t.pump();
    await t.enterText(find.widgetWithText(TextField, 'سبب الخصم (مطلوب)'), 'عميل دائم');
    await tap(t, find.byKey(const Key('discount_save')));
    expect(find.text('- 0.550 د.ك'), findsOneWidget);
    expect(find.text('الدفع  4.950 د.ك'), findsOneWidget);
  });

  testWidgets('العميل: بحث بالجوال وإضافة عميل جديد بالاسم والعنوان', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server
      ..on('GET', '$base/customers', (_) => {'customers': [], 'total': 0, 'page': 1, 'pages': 1})
      ..on(
        'POST',
        '$base/customers',
        (req) => {
          'message': 'تم حفظ العميل.',
          'customer': {'id': 9, 'phone': '96550001111', 'name': 'أحمد', 'address': 'السالمية'},
        },
      );
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    expect(find.text('إضافة عميل'), findsOneWidget);
    await t.tap(find.byKey(const Key('customer_card')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cust_phone')), '50001111');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cust_add_open')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cust_add_form')), findsOneWidget);
    await t.enterText(find.byKey(const Key('cust_name')), 'أحمد');
    await t.enterText(find.widgetWithText(TextField, 'العنوان (للتوصيل، اختياري)'), 'السالمية');
    await tap(t, find.byKey(const Key('cust_add_save')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/customers').single);
    expect(b, {'phone': '96550001111', 'name': 'أحمد', 'address': 'السالمية'});
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('تغيير'), findsOneWidget);
  });

  testWidgets('شاشة البيع: أيقونة الباركود تفتح الكاميرا، وتعديل عنوان العميل المختار', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    sellScanner = (_) async => '111222';
    addTearDown(() => sellScanner = null);
    var saved = <String, dynamic>{'id': 9, 'phone': '96550001111', 'name': 'أحمد', 'email': null, 'address': null, 'notes': null};
    env.server
      ..on('GET', '$base/sell/lookup', (r) => {'product': r.url.queryParameters['code'] == '111222' ? product(1) : null})
      ..on(
        'GET',
        '$base/customers',
        (_) => {
          'customers': [saved],
          'total': 1,
          'page': 1,
          'pages': 1,
        },
      )
      ..on('GET', '$base/customers/9', (_) => {'customer': saved})
      ..on('POST', '$base/customers', (req) {
        saved = {...saved, 'address': env.server.bodyOf(req)['address']};
        return {'message': 'تم حفظ العميل.', 'customer': saved};
      });
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sell_scan')));
    await t.pumpAndSettle();
    expect(env.server.calls('GET', '$base/sell/lookup').single.url.queryParameters['code'], '111222');
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('customer_card')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('cust_phone')), '50001111');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cust_9')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cust_edit')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pc_phone_ro')), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'العنوان'), 'السالمية ق2 ش5');
    await tap(t, find.byKey(const Key('pc_save')));
    expect(env.server.bodyOf(env.server.calls('POST', '$base/customers').single)['address'], 'السالمية ق2 ش5');
    expect(find.text('السالمية ق2 ش5'), findsOneWidget);
  });

  testWidgets('تعليق الفاتورة ثم استرجاعها من المعلّقة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server
      ..on('POST', '$base/sales/hold', (_) => {'message': 'تم تعليق الفاتورة.', 'id': 4})
      ..on(
        'GET',
        '$base/sales/held',
        (_) => {
          'held': [
            {
              'id': 4,
              'label': 'طاولة 1',
              'total': 10,
              'count': 1,
              'customer': {'name': null, 'phone': null},
              'discount': 0,
              'items': [
                {'variant_id': 1, 'qty': 1, 'price': 10, 'list_price': 10, 'discount': 0, 'name': 'منتج 1'},
              ],
            },
          ],
        },
      );
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('act_hold')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'طاولة 1');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    final hb = env.server.bodyOf(env.server.calls('POST', '$base/sales/hold').single);
    expect(hb['label'], 'طاولة 1');
    expect(hb['items'], hasLength(1));
    expect(find.text('الفاتورة فارغة'), findsOneWidget);
    await t.tap(find.byKey(const Key('held_btn')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('held_4')));
    await t.pumpAndSettle();
    expect(find.text('1 قطعة'), findsOneWidget);
  });

  testWidgets('فواتير المحل: الربح والتحديد بالمجموع والفلاتر', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '$base/sales', (req) {
      final pay = req.url.queryParameters['pay'];
      return {
        'sales': [
          {
            'id': 1,
            'number': 'S-1',
            'status': 'completed',
            'total': 10,
            'paid': 10,
            'refunded': 0,
            'due': 0,
            'items': ['أ'],
            'profit': 3,
            'at': '2026-12-12 10:00:00',
          },
          if (pay != 'paid')
            {
              'id': 2,
              'number': 'S-2',
              'status': 'completed',
              'total': 5,
              'paid': 0,
              'refunded': 0,
              'due': 5,
              'cod': true,
              'items': ['ب'],
              'profit': 1,
              'at': '2026-12-12 11:00:00',
            },
        ],
        'page': 1,
        'pages': 1,
        'summary': {'count': 2, 'total': 15, 'due': 5, 'profit': 4},
      };
    });
    await t.pumpWidget(env.wrap(const SalesScreen()));
    await t.pumpAndSettle();
    expect(find.text('ربح 3.000'), findsOneWidget);
    expect(find.text('عند الاستلام'), findsWidgets);
    await t.tap(find.byKey(const Key('select_all')));
    await t.pumpAndSettle();
    expect(find.text('2 فاتورة · 15.000 د.ك'), findsOneWidget);
    expect(find.text('الربح 4.000 د.ك'), findsOneWidget);
    await t.tap(find.text('مدفوعة').first);
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['pay'], 'paid');
    expect(find.byKey(const Key('selection_bar')), findsNothing);
  });

  testWidgets('صفحة الفاتورة: IMEI والكفالة، والتحصيل للمستحق', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/sales/77', (_) => {'sale': sale(due: 8)})
      ..on('POST', '$base/sales/77/pay', (_) => {'message': 'تم تحصيل 8.000 د.ك', 'sale': sale()});
    await t.pumpWidget(env.wrap(const SaleDetailScreen(id: 77)));
    await t.pumpAndSettle();
    expect(find.text('IMEI: 356789012345678'), findsOneWidget);
    expect(find.textContaining('كفالة 12 شهر'), findsOneWidget);
    await tap(t, find.byKey(const Key('collect_btn')));
    await t.tap(find.byKey(const Key('choice_knet')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('collect_ok')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/sales/77/pay').single);
    expect(b['method'], 'knet');
    expect(b['amount'], 8.0);
    // صارت مدفوعة: خيار رسالة «تم الدفع، شكراً لك» مع الفاتورة أو بدونها
    expect(find.byKey(const Key('thanks_sheet')), findsOneWidget);
    expect(find.textContaining('شكراً لك'), findsWidgets);
    expect(find.text('مع الفاتورة'), findsOneWidget);
    expect(thanksText(name: 'أحمد', amount: 8, number: 'S-1'), contains('تم الدفع بالكامل'));
    await tap(t, find.byKey(const Key('thanks_skip')));
    expect(find.byKey(const Key('collect_btn')), findsNothing);
  });

  testWidgets('فاتورة شراء: بحث المنتج، الكمية، التكلفة والهامش، حفظ واستلام', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/suppliers',
        (_) => {
          'suppliers': [
            {'id': 5, 'name': 'مورد الكويت'},
          ],
          'total_due': 0,
        },
      )
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1, price: 20, cost: 12)],
        },
      )
      ..on(
        'POST',
        '$base/purchases',
        (_) => {
          'message': 'تم استلام الفاتورة.',
          'purchase': {'id': 3},
        },
      )
      ..on(
        'GET',
        '$base/purchases/3',
        (_) => {
          'purchase': {'id': 3, 'number': 'PO-3', 'status': 'received', 'total': 26, 'items': []},
        },
      );
    await t.pumpWidget(env.wrap(const PurchaseEditor(supplierId: 5)));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pu_search')), 'منتج');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pu_res_1')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pl_plus_1')));
    await t.enterText(find.byKey(const Key('pl_cost_1')), '13');
    await t.pumpAndSettle();
    expect(find.text('هامش 35.0%'), findsOneWidget);
    await tap(t, find.byKey(const Key('pu_save_receive')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/purchases').single);
    expect(b['supplier_id'], 5);
    expect(b['receive'], true);
    expect(b['items'], [
      {'product_id': 10, 'variant_id': 1, 'qty': 2, 'unit_cost': 13.0},
    ]);
  });

  testWidgets('المورد: تسجيل دفعة عن فاتورة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/suppliers/5',
        (_) => {
          'supplier': {'id': 5, 'name': 'مورد الكويت', 'purchases': 100, 'paid': 40, 'balance': 60},
          'statement': [
            {'date': '2026-12-01', 'kind': 'purchase', 'id': 3, 'title': 'فاتورة شراء PO-3', 'debit': 100, 'credit': 0, 'balance': 100},
          ],
          'open_purchases': [
            {'id': 3, 'number': 'PO-3', 'total': 100, 'paid': 40, 'remaining': 60},
          ],
        },
      )
      ..on('POST', '$base/suppliers/5/payments', (_) => {'message': 'تم تسجيل الدفعة.'});
    await t.pumpWidget(env.wrap(const SupplierScreen(id: 5)));
    await t.pumpAndSettle();
    expect(find.text('فاتورة شراء PO-3'), findsOneWidget);
    await tap(t, find.byKey(const Key('sup_pay')));
    await t.tap(find.byKey(const Key('choice_bank')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('sup_pay_ok')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/suppliers/5/payments').single);
    expect(b['method'], 'bank');
    expect(b['amount'], 60.0);
  });

  testWidgets('عملاء المحل: الآجل والتحصيل والتذكير', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/customers/9',
        (_) => {
          'customer': {
            'id': 9,
            'name': 'أحمد',
            'phone': '96550001111',
            'due': 12.5,
            'total_spent': 80,
            'pos': {'count': 4, 'total': 80},
            'sales': [
              {'id': 77, 'number': 'S-77', 'status': 'completed', 'total': 20, 'due': 12.5, 'at': '2026-12-12 10:00:00'},
              {'id': 78, 'number': 'S-78', 'status': 'completed', 'total': 30, 'due': 0, 'at': '2026-12-11 10:00:00'},
            ],
            'products': [],
          },
        },
      )
      ..on('POST', '$base/customers/9/pay', (_) => {'message': 'تم'})
      ..on('POST', '$base/customers/9/remind', (_) => {'wa_link': 'https://wa.me/96550001111'});
    await t.pumpWidget(env.wrap(const PosCustomerScreen(id: 9)));
    await t.pumpAndSettle();
    expect(find.text('#S-77'), findsOneWidget);
    expect(find.text('#S-78'), findsOneWidget);
    expect(find.text('باقي 12.500 د.ك'), findsOneWidget);
    expect(find.text('مدفوعة'), findsWidgets);
    // فلتر غير مدفوعة
    await tap(t, find.byKey(const Key('choice_due')));
    expect(find.text('#S-78'), findsNothing);
    expect(find.text('#S-77'), findsOneWidget);
    await tap(t, find.byKey(const Key('pc_pay')));
    await tap(t, find.byKey(const Key('pc_pay_ok')));
    expect(env.server.bodyOf(env.server.calls('POST', '$base/customers/9/pay').single), {'method': 'cash', 'amount': 12.5});
    // سداد كامل: رسالة شكر بدون فاتورة
    expect(find.byKey(const Key('thanks_sheet')), findsOneWidget);
    expect(find.textContaining('تم الدفع بالكامل'), findsWidgets);
  });

  testWidgets('المصروفات: إضافة مصروف مستحق', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/expenses',
        (_) => {
          'expenses': [],
          'sum': 0,
          'due': {'total': 0, 'overdue': 0},
          'page': 1,
          'pages': 1,
        },
      )
      ..on(
        'GET',
        '$base/expense-categories',
        (_) => {
          'categories': [
            {'id': 2, 'name': 'إيجار'},
          ],
        },
      )
      ..on('GET', '$base/accounts', (_) => {'accounts': []})
      ..on('POST', '$base/expenses', (_) => {'message': 'تم تسجيل المصروف كمستحق.', 'id': 1});
    await t.pumpWidget(env.wrap(const ExpensesScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('add_expense')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'البند (إيجار، رواتب، كهرباء…)'), 'إيجار ديسمبر');
    await t.enterText(find.widgetWithText(TextField, 'المبلغ'), '350');
    await t.tap(find.byKey(const Key('choice_due')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('choice_monthly')));
    await tap(t, find.byKey(const Key('exp_save')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/expenses').single);
    expect(b['title'], 'إيجار ديسمبر');
    expect(b['amount'], 350.0);
    expect(b['status'], 'due');
    expect(b['repeat'], 'monthly');
    expect(b['account_id'], isNull);
  });

  testWidgets('IMEI: البحث والحذف للمالك', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/serials',
        (_) => {
          'serials': [
            {'id': 4, 'serial': '111222333', 'name': 'آيفون', 'status': 'sold', 'status_label': 'مباع', 'warranty_until': '2099-01-01', 'in_warranty': true},
          ],
        },
      )
      ..on('DELETE', '$base/serials/4', (_) => {'message': 'تم حذف الرقم التسلسلي.'});
    await t.pumpWidget(env.wrap(const StockScreen(initial: 2)));
    await t.pumpAndSettle();
    expect(find.text('ضمن الكفالة حتى 2099-01-01'), findsOneWidget);
    await t.tap(find.byKey(const Key('sn_del_4')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف'));
    await t.pumpAndSettle();
    expect(env.server.calls('DELETE', '$base/serials/4'), hasLength(1));
  });

  testWidgets('نقطة البيع غير محدّثة: رسالة «تحديث الآن»', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '$base/boot', (_) => err(503, {'message': 'نقطة البيع تحتاج تحديث قاعدة البيانات: لوحة التحكم ← «تحديث الآن».', 'code': 'systempos_not_ready'}));
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('تحديث الآن'), findsOneWidget);
  });

  testWidgets('التحرير السريع للمنتج مع SKU', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/products',
        (_) => {
          'products': [
            {'id': 8, 'name': 'سماعة', 'price': 9, 'compare_at_price': 12, 'stock': 4, 'low_stock': 1, 'is_visible': true, 'sku': 'HP-1'},
          ],
          'page': 1,
          'pages': 1,
          'total': 1,
        },
      )
      ..on('PATCH', '/api/mobile/admin/products/8/quick', (_) => {'message': 'تم الحفظ.'});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('quick_8')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('quick_stock')), '10');
    await t.enterText(find.widgetWithText(TextField, 'SKU'), 'HP-2');
    await tap(t, find.byKey(const Key('quick_save')));
    final b = env.server.bodyOf(env.server.calls('PATCH', '/api/mobile/admin/products/8/quick').single);
    expect(b, {'price': 12.0, 'sale_price': 9.0, 'cost': '', 'stock_qty': 10, 'sku': 'HP-2'});
  });

  testWidgets('التحرير السريع: مسح التكلفة يُرسل فارغاً، والأرقام العربية تتحوّل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/products',
        (_) => {
          'products': [
            {'id': 8, 'name': 'سماعة', 'price': 9, 'cost': 6, 'stock': 4, 'low_stock': 1, 'is_visible': true, 'sku': 'HP-1'},
          ],
          'page': 1,
          'pages': 1,
          'total': 1,
        },
      )
      ..on('PATCH', '/api/mobile/admin/products/8/quick', (_) => {'message': 'تم الحفظ.'});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('quick_8')));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'التكلفة (اختياري)'), '');
    await t.enterText(find.byKey(const Key('quick_stock')), '١٢');
    await t.enterText(find.byKey(const Key('quick_price')), '٩٫٥');
    await tap(t, find.byKey(const Key('quick_save')));
    final b = env.server.bodyOf(env.server.calls('PATCH', '/api/mobile/admin/products/8/quick').single);
    expect(b['cost'], '');
    expect(b['stock_qty'], 12);
    expect(b['price'], 9.5);
  });

  testWidgets('المنتج النافد لا يُضاف، ولا تزيد الكمية عن المخزون', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/sell/boot', (_) => sellBoot())
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1, stock: 2), product(3, stock: 0)],
          'total': 2,
          'page': 1,
          'pages': 1,
        },
      );
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_3')));
    await t.pumpAndSettle();
    expect(find.textContaining('قطعة'), findsNothing);
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byKey(const Key('sp_1')));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    expect(find.text('2 قطعة'), findsOneWidget);
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('plus_1')));
    await t.pumpAndSettle();
    expect(t.widget<Text>(find.byKey(const Key('qty_1'))).data, '2');
  });

  testWidgets('تم البيع: إرسال الفاتورة A4 على واتساب برمز الدولة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellRoutes(env);
    env.server
      ..on('POST', '$base/sales', (req) => {'message': 'تم', 'sale': sale()})
      ..on('POST', '$base/sales/77/whatsapp', (req) => {'message': 'أُرسلت الفاتورة.', 'sent': true});
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('checkout_ok')));
    expect(find.byKey(const Key('done_wa_box')), findsOneWidget);
    await tap(t, find.byKey(const Key('paper_a4')));
    await t.enterText(find.byKey(const Key('done_wa_phone')), '50001111');
    await tap(t, find.byKey(const Key('done_wa_send')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/sales/77/whatsapp').single);
    expect(b, {'phone': '96550001111', 'paper': 'a4', 'pdf': true});
  });

  testWidgets('حقل الجوال: تغيير رمز الدولة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    var v = '';
    await t.pumpWidget(env.wrap(Scaffold(body: PhoneInput(onChanged: (x) => v = x))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('cc_pick')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('cc_966')), 80, scrollable: find.byType(Scrollable).last);
    await t.tap(find.byKey(const Key('cc_966')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '0512345678');
    expect(v, '966512345678');
    expect(splitPhone('96550001111'), ('965', '50001111'));
    expect(phoneValue('965', '0096650001111'), '96650001111');
  });

  testWidgets('عملاء المحل ← عليهم آجل: due=1 والمستحق بدون عميل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '$base/customers', (req) {
      final d = req.url.queryParameters['due'] == '1';
      return {
        'customers': [
          {'id': 4, 'phone': '96550002222', 'name': 'خالد', 'due': 15.5, 'spent': 30, 'count': 2},
          if (!d) {'id': 5, 'phone': '96550003333', 'name': 'سعد', 'due': 0, 'spent': 10, 'count': 1},
        ],
        'total': d ? 1 : 2,
        'due_total': 15.5,
        'no_customer_due': 7.0,
        'page': 1,
        'pages': 1,
      };
    });
    await t.pumpWidget(env.wrap(const PosCustomersScreen()));
    await t.pumpAndSettle();
    expect(find.text('سعد'), findsOneWidget);
    await t.tap(find.text('عليهم آجل'));
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['due'], '1');
    expect(find.text('خالد'), findsOneWidget);
    expect(find.text('سعد'), findsNothing);
    expect(find.byKey(const Key('no_customer_due')), findsOneWidget);
  });

  testWidgets('تحرير المنتج: تكلفة الشراء والربح للقطعة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'POST',
        '/api/mobile/admin/products/5',
        (req) => {
          'message': 'تم الحفظ.',
          'product': {'id': 5},
        },
      );
    await t.pumpWidget(
      env.wrap(const ProductEditScreen(product: {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'sale_price': null, 'stock_qty': 3, 'low_stock_threshold': 2, 'cost': 6, 'sees_cost': true, 'images': []})),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('edit_cost')), findsOneWidget);
    expect(find.textContaining('4.000'), findsWidgets);
    await t.enterText(find.byKey(const Key('edit_cost')), '7.5');
    await t.pump();
    expect(find.textContaining('2.500'), findsWidgets);
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['cost'], '7.5');
  });

  testWidgets('منتج جديد: مسح SKU بالكاميرا', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    productSkuScanner = (_) async => '6901234567890';
    addTearDown(() => productSkuScanner = null);
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'POST',
        '/api/mobile/admin/products',
        (_) => {
          'message': 'تم',
          'product': {'id': 9},
        },
      );
    await t.pumpWidget(env.wrap(const ProductEditScreen()));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pe_sku_scan')));
    expect(find.text('6901234567890'), findsOneWidget);
  });

  testWidgets('تحرير المنتج: الموظف لا يرى التكلفة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'staff');
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []});
    await t.pumpWidget(env.wrap(const ProductEditScreen(product: {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'stock_qty': 3, 'images': []})));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('edit_cost')), findsNothing);
  });

  testWidgets('الرئيسية: مبيعات اليوم والمستحق = المتجر + المحل ← الطلبات', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    String at(Duration ago) => DateTime.now().toUtc().subtract(ago).toIso8601String();
    env.server
      ..on(
        'GET',
        '$base/reports/today',
        (_) => {
          'today': {
            'revenue': 50,
            'pos': {'count': 3, 'revenue': 35.0},
          },
          'receivables': 12.5,
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/orders',
        (_) => {
          'orders': [
            {'id': 1, 'number': '111111', 'status': 'new', 'payment_status': 'pending', 'customer': 'سارة', 'total': 7.5, 'created_at': at(Duration.zero)},
            {'id': 9, 'kind': 'pos', 'source': 'pos', 'number': 'P-9', 'status': 'completed', 'payment_status': 'paid', 'customer': 'محل', 'total': 4, 'created_at': at(Duration.zero)},
            {'id': 2, 'number': '222222', 'status': 'completed', 'payment_status': 'pending', 'customer': 'قديم', 'total': 3, 'created_at': at(const Duration(days: 3))},
          ],
          'page': 1,
          'pages': 1,
          'counts': {'all': 3},
          'channels': [],
        },
      );
    await t.pumpWidget(env.wrap(const Scaffold(body: PosDashCard(today: {'sales': 80.0, 'orders': 5}, storeDue: 7.5))));
    await t.pumpAndSettle();
    expect(find.text('80.000 د.ك'), findsOneWidget); // المتجر + المحل
    expect(find.text('20.000 د.ك'), findsOneWidget); // 12.5 آجل المحل + 7.5 المتجر
    expect(find.text('المستحق'), findsOneWidget);
    await t.tap(find.byKey(const Key('dash_pos_today')));
    await t.pumpAndSettle();
    expect(find.text('مبيعات اليوم'), findsWidgets);
    expect(find.textContaining('سارة'), findsOneWidget);
    expect(find.textContaining('قديم'), findsNothing); // ليس من اليوم
    expect(env.server.requests.last.url.queryParameters['with_pos'], '1');
    Navigator.of(t.element(find.byType(OrdersScreen))).pop();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('dash_pos_due')));
    await t.pumpAndSettle();
    expect(find.text('الطلبات المستحقة'), findsOneWidget);
    expect(find.textContaining('سارة'), findsOneWidget);
    expect(find.textContaining('قديم'), findsOneWidget);
    expect(find.textContaining('محل'), findsNothing); // مدفوعة
  });

  testWidgets('الرئيسية: بدون «نقطة البيع في المحل»، والمستحق يجمع طلبات المتجر غير المدفوعة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/dashboard',
        (_) => {
          'today': {'sales': 10.0, 'orders': 2},
          'counts': {},
          'series': [],
          'previous': [],
        },
      )
      ..on(
        'GET',
        '$base/reports/today',
        (_) => {
          'today': {
            'pos': {'count': 1, 'revenue': 5.0},
          },
          'receivables': 2.0,
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/orders',
        (req) => {
          'orders': [
            {'id': 1, 'status': 'new', 'payment_status': 'pending', 'total': 4.0},
            {'id': 2, 'status': 'cancelled', 'payment_status': 'pending', 'total': 50.0},
            {'id': 3, 'status': 'completed', 'payment_status': 'paid', 'total': 9.0},
          ],
          'page': int.parse(req.url.queryParameters['page'] ?? '1'),
          'pages': 2,
        },
      );
    await t.pumpWidget(env.wrap(DashboardScreen(onOpenTab: (_) {})));
    await t.pumpAndSettle();
    expect(find.text('بيع جديد'), findsOneWidget);
    expect(find.text('نقطة البيع في المحل'), findsNothing);
    final tiles = find.byKey(const Key('dash_pos_today'));
    await t.ensureVisible(tiles);
    expect(find.descendant(of: tiles, matching: find.text('15.000 د.ك')), findsOneWidget); // 10 + 5
    // 2 آجل المحل + 4 × صفحتين من المتجر (الملغي والمدفوع لا يُحسبان)
    expect(find.descendant(of: find.byKey(const Key('dash_pos_due')), matching: find.text('10.000 د.ك')), findsOneWidget);
    // اختصارات إدارة المحل (نفس مربعات نقطة البيع) في الرئيسية
    final sc = find.byKey(const Key('pos_shortcuts'));
    await t.ensureVisible(sc);
    for (final k in ['sales', 'customers', 'purchases', 'suppliers', 'expenses', 'reports', 'stock', 'serials', 'settings', 'cashiers']) {
      expect(find.byKey(Key('sc_$k')), findsOneWidget);
    }
  });

  testWidgets('الرئيسية: «طلبات جديدة» = جديد + قيد التجهيز + معلّق، تفتح هذه الطلبات فقط، والأرقام حية', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    Map o(int id, String st) => {'id': id, 'number': 'M-$id', 'status': st, 'status_ar': st, 'total': 5, 'customer': 'عميل $id', 'created_at': '2026-12-13 10:00:00', 'payment_status': 'paid'};
    env.server
      ..on(
        'GET',
        '/api/mobile/dashboard',
        (_) => {
          'today': {'sales': 0, 'orders': 0},
          'counts': {'new_orders': 0, 'pending_reviews': 0},
          'series': [],
          'previous': [],
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/orders',
        (_) => {
          'orders': [o(1, 'processing'), o(2, 'shipped'), o(3, 'on_hold'), o(4, 'completed'), o(5, 'new')],
          'page': 1,
          'pages': 1,
          'total': 5,
          'counts': {'all': 9, 'new': 1, 'processing': 3, 'on_hold': 2, 'shipped': 1, 'completed': 2},
        },
      )
      ..on('GET', '/api/mobile/admin/reviews', (_) => {'reviews': [], 'page': 1, 'pages': 1, 'total': 0, 'counts': {}});
    await t.pumpWidget(env.wrap(DashboardScreen(onOpenTab: (_) {})));
    await t.pumpAndSettle();
    // طلبات الدفع عند الاستلام تدخل «قيد التجهيز» مباشرة: كانت تظهر 0
    expect(find.descendant(of: find.byKey(const Key('attn_new_orders')), matching: find.text('6')), findsOneWidget);
    env.sync.counts = {'new_orders': 2, 'processing_orders': 3, 'pending_reviews': 2};
    env.sync.notifyListeners();
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('attn_new_orders')), matching: find.text('7')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('attn_reviews')), matching: find.text('2')), findsOneWidget);
    await t.tap(find.byKey(const Key('attn_new_orders')));
    await t.pumpAndSettle();
    expect(env.server.requests.where((r) => r.url.path == '/api/mobile/admin/orders').last.url.queryParameters['status'] ?? '', '');
    expect(find.textContaining('عميل 1'), findsOneWidget);
    expect(find.textContaining('عميل 3'), findsOneWidget);
    expect(find.textContaining('عميل 5'), findsOneWidget);
    expect(find.textContaining('عميل 2'), findsNothing);
    expect(find.textContaining('عميل 4'), findsNothing);
  });
}
