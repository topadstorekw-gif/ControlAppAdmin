import 'package:control_app_admin/screens/order_edit_screen.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/pos/purchases_screen.dart';
import 'package:control_app_admin/screens/pos/sales_screen.dart';
import 'package:control_app_admin/screens/pos/sell_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'pos_test.dart' show base, err, product;

/// «منتج خارجي» (متجر matjari 9b689e8، 22 ديسمبر 2026): للبيع فقط، كميته 9999 (متوفر) أو 0 (متوقف)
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

  // زر الحفظ يدور والتأكيد مفتوح ← pumpAndSettle لا ينتهي
  Future<void> tapSave(WidgetTester t) async {
    await t.tap(find.text('حفظ').last);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  const quick = '/api/mobile/admin/products/8/quick';

  test('الكمية المرسلة: نفس الرقم إذا لم يتغير التوفر', () {
    expect(externalQty(true, 9999), 9999);
    expect(externalQty(false, 9999), 0);
    expect(externalQty(true, 0), 1);
    expect(externalQty(false, 0), 0);
  });

  testWidgets('قائمة المنتجات والتحرير السريع: شارة ومفتاح بدل الكمية والتكلفة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/products',
        (_) => {
          'products': [
            {'id': 8, 'name': 'خارجي', 'price': 9, 'stock': 9999, 'low_stock': 1, 'is_visible': true, 'sku': 'EX-1', 'is_external': true, 'cost': 3},
            {'id': 9, 'name': 'عادي', 'price': 9, 'stock': 4, 'low_stock': 1, 'is_visible': true, 'sku': 'N-1', 'is_external': false},
          ],
          'page': 1,
          'pages': 1,
          'total': 2,
        },
      )
      ..on('PATCH', quick, (_) => {'message': 'تم الحفظ.'});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ext_8')), findsOneWidget);
    expect(find.byKey(const Key('ext_9')), findsNothing);
    expect(find.text('متوفر'), findsOneWidget);
    expect(find.textContaining('9999'), findsNothing);
    await tap(t, find.byKey(const Key('quick_8')));
    expect(find.byKey(const Key('quick_stock')), findsNothing);
    expect(find.text('التكلفة (اختياري)'), findsNothing);
    await tap(t, find.byKey(const Key('quick_ext_on')));
    await tap(t, find.byKey(const Key('quick_save')));
    final b = env.server.bodyOf(env.server.calls('PATCH', quick).single);
    expect(b['stock_qty'], 0);
    expect(b.containsKey('cost'), isFalse);
    // العادي كما كان
    await tap(t, find.byKey(const Key('quick_9')));
    expect(find.byKey(const Key('quick_stock')), findsOneWidget);
    expect(find.byKey(const Key('quick_ext_on')), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('رجع منتجاً عادياً من اللوحة أثناء التحرير السريع: تظهر خانة الكمية بالرقم الحالي', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/products',
        (_) => {
          'products': [
            {'id': 8, 'name': 'خارجي', 'price': 9, 'stock': 9999, 'low_stock': 1, 'is_visible': true, 'sku': 'EX-1', 'is_external': true},
          ],
          'page': 1,
          'pages': 1,
          'total': 1,
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/products/8',
        (_) => {
          'product': {'id': 8, 'stock_qty': 6},
        },
      )
      ..on('PATCH', quick, (_) => err(409, {'message': 'الكمية تغيّرت إلى 6', 'code': 'stock_changed'}));
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('quick_8')));
    await tap(t, find.byKey(const Key('quick_ext_on')));
    await tap(t, find.byKey(const Key('quick_save')));
    expect((t.widget(find.byKey(const Key('quick_stock'))) as TextField).controller!.text, '6');
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('صفحة المنتج: «متوفر للبيع» يوقف ويشغّل البيع', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/products/8',
        (_) => {
          'product': {'id': 8, 'name_ar': 'خارجي', 'price': 9, 'stock_qty': 9999, 'low_stock_threshold': 1, 'is_visible': true, 'is_external': true, 'images': []},
        },
      )
      ..on('POST', '/api/mobile/products/8/stock', (_) => {'stock': 0, 'message': 'متوقف عن البيع.'});
    await t.pumpWidget(env.wrap(const ProductDetailScreen(productId: 8)));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('stock_value')), findsNothing);
    expect(find.byKey(const Key('open_stock')), findsNothing);
    expect(t.widget<ExternalSwitch>(find.byKey(const Key('ext_available'))).value, isTrue);
    await tap(t, find.byKey(const Key('ext_available')));
    expect(env.server.bodyOf(env.server.calls('POST', '/api/mobile/products/8/stock').single), {'mode': 'set', 'qty': 0});
    expect(t.widget<ExternalSwitch>(find.byKey(const Key('ext_available'))).value, isFalse);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('محرر المنتج: بدون كمية وتكلفة، ولا يرسل is_external', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'POST',
        '/api/mobile/admin/products/5',
        (_) => {
          'message': 'تم الحفظ.',
          'product': {'id': 5},
        },
      );
    await t.pumpWidget(env.wrap(const ProductEditScreen(product: {'id': 5, 'name_ar': 'خارجي', 'price': 10, 'stock_qty': 0, 'images': [], 'is_external': true})));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('edit_cost')), findsNothing);
    await tap(t, find.byKey(const Key('pe_ext_on')));
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['stock_qty'], 1);
    expect(b.containsKey('is_external'), isFalse);
    expect(b.containsKey('cost'), isFalse);
    await t.pump(const Duration(seconds: 5));
  });

  Future<TestEnv> editor(WidgetTester t, Map<String, dynamic>? product, {int now = 7, bool ready = true}) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    Map<String, dynamic> saved(_) => {
      'message': 'تم الحفظ.',
      'product': {'id': 5},
    };
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on('GET', '/api/mobile/admin/products', (_) => {'products': [], 'external': ready})
      ..on(
        'GET',
        '/api/mobile/admin/products/5',
        (_) => {
          'product': {'id': 5, 'stock_qty': now},
        },
      )
      ..on('POST', '/api/mobile/admin/products', saved)
      ..on('POST', '/api/mobile/admin/products/5', saved);
    await t.pumpWidget(env.wrap(ProductEditScreen(product: product)));
    await t.pumpAndSettle();
    return env;
  }

  Finder stockField() => find.widgetWithText(TextFormField, 'المخزون *');

  testWidgets('إضافة منتج خارجي جديد: بدون تأكيد وبدون كمية', (t) async {
    final env = await editor(t, null);
    await t.enterText(find.byType(TextFormField).first, 'خارجي');
    await t.enterText(find.widgetWithText(TextFormField, 'السعر *').first, '5');
    await tap(t, find.byKey(const Key('pe_external')));
    expect(find.byKey(const Key('edit_cost')), findsNothing);
    expect(stockField(), findsNothing);
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products').single);
    expect(b['is_external'], isTrue);
    expect(b['stock_qty'], 1);
    expect(b.containsKey('cost'), isFalse);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('الخادم قبل «تحديث الآن»: خيار «منتج خارجي» لا يظهر', (t) async {
    await editor(t, null, ready: false);
    expect(find.byKey(const Key('pe_external')), findsNothing);
  });

  testWidgets('تحويل عادي إلى خارجي: التأكيد يذكر الكمية الحالية، والإلغاء لا يحفظ', (t) async {
    final env = await editor(t, {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'stock_qty': 8, 'images': [], 'is_external': false});
    await tap(t, find.byKey(const Key('pe_external')));
    await tapSave(t);
    expect(find.textContaining('كميته الحالية (7)'), findsOneWidget);
    await t.tap(find.text('إلغاء').last);
    await t.pumpAndSettle();
    expect(env.server.calls('POST', '/api/mobile/admin/products/5'), isEmpty);
    await tapSave(t);
    await t.tap(find.text('تحويل وحفظ'));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['is_external'], isTrue);
    expect(b['stock_qty'], greaterThan(0));
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('تشغيل الخيار ثم إطفاؤه: يرجع كما كان بدون تأكيد ولا is_external', (t) async {
    final env = await editor(t, {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'stock_qty': 8, 'images': [], 'is_external': false});
    await tap(t, find.byKey(const Key('pe_external')));
    await tap(t, find.byKey(const Key('pe_external')));
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['stock_qty'], '8');
    expect(b.containsKey('is_external'), isFalse);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('تحويل خارجي إلى عادي: لازم يكتب الكمية (9999 لا تُحفظ)', (t) async {
    final env = await editor(t, {'id': 5, 'name_ar': 'خارجي', 'price': 10, 'stock_qty': 9999, 'images': [], 'is_external': true});
    await tap(t, find.byKey(const Key('pe_external')));
    await tap(t, find.text('حفظ').last);
    expect(find.text('تحويل وحفظ'), findsNothing);
    expect(env.server.calls('POST', '/api/mobile/admin/products/5'), isEmpty);
    await t.ensureVisible(stockField());
    await t.enterText(stockField(), '4');
    await tapSave(t);
    expect(find.textContaining('كميته تصير 4'), findsOneWidget);
    await t.tap(find.text('تحويل وحفظ'));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['is_external'], isFalse);
    expect(b['stock_qty'], '4');
    await t.pump(const Duration(seconds: 5));
  });

  final order = {
    'id': 5,
    'number': '1005',
    'status': 'processing',
    'total': 30,
    'customer': {'name': 'أحمد', 'phone': '50000000'},
    'address': {'area': 'السالمية', 'block': '1', 'street': '1', 'building': '1', 'governorate': 'حولي'},
    'history': [],
    'edit_items': [
      {'id': 51, 'product_id': 1, 'variant_id': 1, 'name': 'خارجي', 'qty': 1, 'price': 10, 'total': 10, 'stock': null, 'external': true},
      {'id': 52, 'product_id': 2, 'variant_id': 2, 'name': 'عادي', 'qty': 1, 'price': 20, 'total': 20, 'stock': 3, 'external': false},
    ],
  };

  testWidgets('صفحة الطلب: شارة «منتج خارجي» على الخارجي فقط', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '/api/mobile/admin/orders/5', (_) => {'order': order});
    await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 5)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('oi_ext_51')), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('oi_ext_51')), findsOneWidget);
    expect(find.byKey(const Key('oi_ext_52')), findsNothing);
  });

  testWidgets('تعديل الطلب: يرسل رقم السطر (id)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '/api/mobile/admin/payments', (_) => {})
      ..on(
        'POST',
        '/api/mobile/admin/orders/5',
        (_) => {
          'message': 'تم',
          'order': {'id': 5},
        },
      );
    await t.pumpWidget(env.wrap(OrderEditScreen(order: order)));
    await t.pumpAndSettle();
    await tap(t, find.textContaining('حفظ ·'));
    final items = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/orders/5').single)['items'] as List;
    expect(items.map((i) => (i as Map)['id']), [51, 52]);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('فاتورة الشراء: الخارجي لا يُختار من البحث ولا التصفّح ولا «تحديد الكل»', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/suppliers', (_) => {'suppliers': []})
      ..on('GET', '$base/sell/boot', (_) => {'brands': [], 'categories': []})
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [
            product(1, cost: 5),
            {...product(2, stock: 9999), 'is_external': true},
          ],
          'total': 2,
          'page': 1,
          'pages': 1,
        },
      );
    await t.pumpWidget(env.wrap(const PurchaseEditor()));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pu_search')), 'منتج');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pu_res_2')));
    expect(find.byKey(const Key('pl_cost_2')), findsNothing);
    await t.scrollUntilVisible(find.byKey(const Key('pu_browse')), -200, scrollable: find.byType(Scrollable).first);
    await tap(t, find.byKey(const Key('pu_browse')));
    await tap(t, find.byKey(const Key('pb_2')));
    expect(find.text('اختر المنتجات'), findsOneWidget);
    await tap(t, find.byKey(const Key('pb_all')));
    expect(find.text('إضافة 1 للفاتورة'), findsOneWidget);
    await tap(t, find.byKey(const Key('pb_done')));
    expect(find.byKey(const Key('pl_cost_1')), findsOneWidget);
    expect(find.byKey(const Key('pl_cost_2')), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('تحديد الفواتير: المجموع بدون المنتجات الخارجية (net)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/sales',
      (_) => {
        'sales': [
          {'id': 1, 'number': 'S-1', 'status': 'completed', 'total': 10, 'net': 4, 'paid': 10, 'refunded': 0, 'due': 0, 'items': [], 'profit': 3, 'at': '2026-12-12 10:00:00'},
          {'id': 2, 'number': 'S-2', 'status': 'completed', 'total': 5, 'paid': 5, 'refunded': 1, 'due': 0, 'items': [], 'profit': 1, 'at': '2026-12-12 11:00:00'},
        ],
        'page': 1,
        'pages': 1,
      },
    );
    await t.pumpWidget(env.wrap(const SalesScreen()));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('select_all')));
    expect(find.text('2 فاتورة · 8.000 د.ك'), findsOneWidget);
  });

  test('السلة: الخارجي المتوفر بأي كمية، والمتوقف لا يُضاف', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cart = Cart();
    cart.add({...product(1, stock: 9999), 'is_external': true});
    cart.setQty(cart.lines.single, 12000);
    expect(cart.lines.single.qty, 12000);
    cart.add({...product(2, stock: 0), 'is_external': true});
    expect(cart.lines, hasLength(1));
  });
}
