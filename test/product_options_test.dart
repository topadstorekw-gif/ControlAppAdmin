import 'dart:convert';

import 'package:control_app_admin/screens/order_edit_screen.dart';
import 'package:control_app_admin/screens/pos/purchases_screen.dart';
import 'package:control_app_admin/screens/product_options.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/screens/settings/mail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// «خيارات المنتج» (اللون، الرام، السعة) — متجر matjari 8aa9a40
void main() {
  const a = '/api/mobile/admin';
  Finder k(String key) => find.byKey(Key(key));
  Finder f(String key) => find.byKey(ValueKey(key));

  Map<String, dynamic> grip({bool ext = false}) => {
    'id': 7,
    'name_ar': 'مسكة هاتف',
    'price': 5,
    'sale_price': null,
    'cost': 2,
    'sees_cost': true,
    'stock_qty': ext ? 9999 : 7,
    'low_stock_threshold': 1,
    'is_visible': true,
    'is_external': ext,
    'options': 1,
    'images': [
      {'url': '/a.jpg', 'media_id': 1, 'alt': 'أ', 'v': 'v1'},
      {'url': '/b.jpg', 'media_id': 2, 'alt': 'ب', 'v': null},
    ],
    'option_set': {
      'groups': [
        {
          'name': 'اللون',
          'type': 'c',
          'vals': [
            {'id': 'v1', 't': 'أسود', 'c': '#22252a'},
            {'id': 'v2', 't': 'برتقالي', 'c': '#f58220'},
          ],
        },
      ],
      'rows': [
        {'id': 70, 'key': 'v1', 'name': 'أسود', 'qty': ext ? 9999 : 3, 'price': null, if (!ext) 'cost': null},
        {'id': 71, 'key': 'v2', 'name': 'برتقالي', 'qty': ext ? 0 : 4, 'price': 6.5, if (!ext) 'cost': 2.5},
      ],
    },
    'option_grid': [],
    'option_left': [],
  };

  Map<String, dynamic> plain() => {
    ...grip(),
    'option_set': null,
    'images': [
      {'url': '/a.jpg', 'media_id': 1, 'alt': 'أ', 'v': null},
    ],
  };

  Future<TestEnv> open(WidgetTester t, Widget w, {void Function(FakeServer s)? routes, Size size = const Size(390, 844)}) async {
    t.view.physicalSize = size * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final env = TestEnv();
    env.server
      ..on('GET', '$a/categories', (_) => {'categories': []})
      ..on('GET', '$a/brands', (_) => {'brands': []})
      ..on('POST', '$a/products/7', (_) => {'message': 'تم الحفظ', 'product': grip()});
    routes?.call(env.server);
    await t.pumpWidget(env.wrap(Builder(builder: (c) => w)));
    await t.pumpAndSettle();
    return env;
  }

  Future<void> tap(WidgetTester t, Finder x) async {
    await t.ensureVisible(x);
    await t.pumpAndSettle();
    await t.tap(x);
    await t.pumpAndSettle();
  }

  Future<void> type(WidgetTester t, Finder x, String s) async {
    await t.ensureVisible(x);
    await t.enterText(x, s);
    await t.pumpAndSettle();
  }

  Future<void> save(WidgetTester t) => tap(t, find.text('حفظ').last);
  Map<String, dynamic> sent(TestEnv e, [String p = 'products/7']) => e.server.bodyOf(e.server.calls('POST', '$a/$p').last);

  testWidgets('منتج له خيارات: كل خيار بكميته وقت الفتح، والصور بلونها', (t) async {
    final env = await open(t, ProductEditScreen(product: grip()));
    expect(find.text('المجموع: 7'), findsOneWidget);
    expect(find.text('المخزون *'), findsNothing);
    await type(t, f('po_qty_v2_0'), '٩');
    expect(find.text('المجموع: 12'), findsOneWidget);
    await save(t);
    final b = sent(env);
    expect(b['stock_qty'], 12);
    expect(b['option_set']['rows'], [
      {'id': 70, 'key': 'v1', 'price': null, 'qty': 3, 'seen': 3, 'cost': null},
      {'id': 71, 'key': 'v2', 'price': 6.5, 'qty': 9, 'seen': 4, 'cost': 2.5},
    ]);
    expect(b['option_set']['groups'], grip()['option_set']['groups']);
    expect([for (final i in b['images']) i['v']], ['v1', null]);
    expect(b.containsKey('option_grid') || b.containsKey('option_left'), isFalse);
  });

  testWidgets('منتج عادي: أول لون يأخذ كميته، ولون ثاني من صفر، وبدون اسم لا يُحفظ', (t) async {
    final env = await open(t, ProductEditScreen(product: plain()));
    await tap(t, k('po_on'));
    await tap(t, k('po_add_اللون'));
    await save(t);
    expect(env.server.calls('POST', '$a/products/7'), isEmpty);
    expect(k('po_error'), findsOneWidget);
    await type(t, k('po_val_v1'), 'أسود');
    await tap(t, k('po_add_val_0'));
    await type(t, k('po_val_v2'), 'برتقالي');
    await tap(t, k('po_photos_v2'));
    await tap(t, k('po_im_0'));
    await tap(t, k('po_photos_done'));
    await save(t);
    final b = sent(env);
    expect(b['option_set'], {
      'groups': [
        {
          'name': 'اللون',
          'type': 'c',
          'vals': [
            {'id': 'v1', 't': 'أسود', 'c': '#22252a'},
            {'id': 'v2', 't': 'برتقالي', 'c': '#f58220'},
          ],
        },
      ],
      'rows': [
        {'id': null, 'key': 'v1', 'price': null, 'qty': 7, 'seen': 7, 'cost': null},
        {'id': null, 'key': 'v2', 'price': null, 'qty': 0, 'cost': null},
      ],
    });
    expect(b['images'].single['v'], 'v2');
  });

  testWidgets('منتج عادي ما لُمست خياراته: لا يُرسل option_set (الخادم يُبقي ما عنده) والكمية من الخانة', (t) async {
    final env = await open(t, ProductEditScreen(product: plain()));
    await save(t);
    final b = sent(env);
    expect(b.containsKey('option_set'), isFalse);
    expect(b['stock_qty'], '7');
  });

  testWidgets('متجر بدون الخيارات: البطاقة مخفية ولا يُرسل شيء جديد', (t) async {
    final p = plain()
      ..remove('option_set')
      ..remove('option_grid')
      ..remove('option_left');
    final env = await open(t, ProductEditScreen(product: p));
    expect(k('po_on'), findsNothing);
    await save(t);
    final b = sent(env);
    expect(b.containsKey('option_set'), isFalse);
    expect((b['images'].first as Map).containsKey('v'), isFalse);
  });

  testWidgets('انباع خيار وقت التعديل: الرقم الحالي ينكتب في خانته', (t) async {
    var n = 0;
    final env = await open(
      t,
      ProductEditScreen(product: grip()),
      routes: (s) => s.on(
        'POST',
        '$a/products/7',
        (_) => n++ == 0
            ? http.Response.bytes(
                utf8.encode(
                  jsonEncode({
                    'error': {'message': 'كمية «برتقالي» تغيّرت إلى 2', 'code': 'option_stock_changed', 'key': 'v2', 'stock': 2},
                  }),
                ),
                409,
              )
            : {'message': 'تم', 'product': grip()},
      ),
    );
    await type(t, f('po_qty_v2_0'), '10');
    await save(t);
    expect(t.widget<TextFormField>(f('po_qty_v2_1')).initialValue, '2');
    await save(t);
    expect(sent(env)['option_set']['rows'][1], {'id': 71, 'key': 'v2', 'price': 6.5, 'qty': 2, 'seen': 2, 'cost': 2.5});
  });

  testWidgets('حذف لون عنده كمية يحتاج تأكيد، وإيقاف الخيارات يرجع منتجاً عادياً', (t) async {
    final env = await open(t, ProductEditScreen(product: grip()));
    await tap(t, k('po_del_v1'));
    expect(find.textContaining('عنده 3 قطعة'), findsOneWidget);
    await tap(t, find.text('إلغاء'));
    expect(k('po_val_v1'), findsOneWidget);
    await tap(t, k('po_del_v1'));
    await tap(t, find.text('حذف').last);
    expect(k('po_val_v1'), findsNothing);
    await tap(t, k('po_on'));
    await tap(t, find.text('إيقاف'));
    await save(t);
    final b = sent(env);
    expect(b['option_set'], isNull);
    expect(b['stock_qty'], '7');
    expect([for (final i in b['images']) i['v']], [null, null]);
  });

  testWidgets('منتج خارجي: متوفر/غير متوفر لكل لون، بدون كمية ولا تكلفة', (t) async {
    final env = await open(t, ProductEditScreen(product: grip(ext: true)));
    expect(f('po_qty_v1_0'), findsNothing);
    expect(f('po_cost_v1_0'), findsNothing);
    await tap(t, k('po_av_v2'));
    await save(t);
    final b = sent(env);
    expect(b.containsKey('cost'), isFalse);
    expect(b['stock_qty'], greaterThan(0));
    expect(b['option_set']['rows'], [
      {'id': 70, 'key': 'v1', 'price': null, 'qty': 9999, 'seen': 9999},
      {'id': 71, 'key': 'v2', 'price': 6.5, 'qty': 1, 'seen': 0},
    ]);
  });

  test('إضافة نوع ثانٍ تنقل كمية كل لون لأول قيمة، وحد 100 خيار', () {
    final o = ProductOptions()..load(grip(), external: false, cost: true);
    o.addGroup('الرام');
    o.rename(o.groups[1].vals.first, '12 رام');
    o.addValue(o.groups[1]);
    expect(o.rows.map((key, r) => MapEntry(key, (r.id, r.q))), {'v1-v3': (70, 3), 'v1-v4': (null, 0), 'v2-v3': (71, 4), 'v2-v4': (null, 0)});
    expect(o.total, 7);
    o.removeGroup(o.groups[1]);
    expect(o.rows.map((key, r) => MapEntry(key, (r.id, r.q))), {'v1': (70, 3), 'v2': (71, 4)});
    o.addGroup('السعة');
    for (var i = 0; i < 60; i++) {
      o.addValue(o.groups[1]);
    }
    expect(o.groups[1].vals.length, 20);
    o.addGroup('الرام');
    o.addValue(o.groups[2]);
    o.addValue(o.groups[2]);
    expect(o.combos.length, 80);
    expect(o.message, contains('100'));
  });

  test('خارجي ثم رجع عادياً قبل الحفظ: كميات المنتج ما تصير صفر', () {
    final o = ProductOptions()
      ..load(plain(), external: false, cost: true)
      ..setExternal(true)
      ..toggle(true)
      ..addGroup('اللون');
    expect((o.rows['v1']!.qty, o.rows['v1']!.seen), ('1', 7));
    o.setExternal(false);
    expect((o.rows['v1']!.qty, o.rows['v1']!.seen), ('7', 7));
    final g = ProductOptions()
      ..load(
        plain()
          ..['option_grid'] = [
            {'id': 70, 'size': null, 'color': 'أسود', 'qty': 3, 'price': 5.0},
            {'id': 71, 'size': null, 'color': 'أحمر', 'qty': 4, 'price': 5.0},
          ],
        external: false,
        cost: true,
      )
      ..setExternal(true)
      ..toggle(true);
    expect(g.total, 2);
    g.setExternal(false);
    expect(g.total, 7);
  });

  test('منتج محفوظ خارجي: 9999 ما تصير كمية، والتوفر يرجع كما كان', () {
    final o = ProductOptions()
      ..load(grip(ext: true), external: true, cost: true)
      ..setExternal(false);
    expect(o.total, 0);
    o.setExternal(true);
    expect([for (final r in o.rows.values) r.q], [9999, 0]);
    final g = ProductOptions()
      ..load(
        grip(ext: true)
          ..['option_set'] = null
          ..['option_grid'] = [
            {'id': 70, 'size': null, 'color': 'أسود', 'qty': 9999, 'price': 5.0},
            {'id': 71, 'size': null, 'color': 'أحمر', 'qty': 0, 'price': 5.0},
          ],
        external: true,
        cost: true,
      )
      ..setExternal(false)
      ..toggle(true);
    expect([for (final r in g.rows.values) (r.q, r.seen)], [(0, null), (0, null)]);
    g.setExternal(true);
    expect([for (final r in g.rows.values) r.q], [9999, 0]);
  });

  testWidgets('خارجي متوقف كله: تشغيل لون واحد يشغّل «متوفر للبيع»', (t) async {
    final p = grip(ext: true)..['stock_qty'] = 0;
    (p['option_set']['rows'] as List).first['qty'] = 0;
    final env = await open(t, ProductEditScreen(product: p));
    await tap(t, k('po_av_v2'));
    await save(t);
    final b = sent(env);
    expect(b['stock_qty'], 1);
    expect([for (final r in b['option_set']['rows']) r['qty']], [0, 1]);
  });

  testWidgets('جوال صغير وخط مكبّر: نافذة اللون واسم القيمة وكلمة المرور بدون قص', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await open(t, ProductEditScreen(product: grip()), size: const Size(320, 568));
    expect(t.getSize(k('po_val_v1')).width, greaterThan(100));
    await tap(t, k('po_color_v1'));
    await tap(t, k('po_hex_#d3302f'));
    expect(t.takeException(), isNull);
  });

  test('مقاسات وألوان نقطة البيع تنتقل بكمياتها وأرقامها', () {
    final p = plain()
      ..['option_grid'] = [
        {'id': 70, 'size': null, 'color': null, 'qty': 3, 'price': 5.0, 'cost': 2.0},
        {'id': 71, 'size': null, 'color': 'أحمر', 'qty': 4, 'price': 6.0, 'cost': 3.0},
      ];
    final o = ProductOptions()
      ..load(p, external: false, cost: true)
      ..toggle(true);
    expect(o.combos.map((c) => c.name), ['أساسي', 'أحمر']);
    expect(o.body()!['rows'], [
      {'id': 70, 'key': 'v1', 'price': null, 'qty': 3, 'seen': 3, 'cost': null},
      {'id': 71, 'key': 'v2', 'price': 6.0, 'qty': 4, 'seen': 4, 'cost': 3.0},
    ]);
  });

  testWidgets('صفحة المنتج: كل خيار وكميته، بدون زر المخزون ولا شبكة نقطة البيع', (t) async {
    await open(t, const ProductDetailScreen(productId: 7), routes: (s) => s.on('GET', '$a/products/7', (_) => {'product': grip()}));
    expect(k('pd_opt_v1'), findsOneWidget);
    expect(find.descendant(of: k('pd_opt_v2'), matching: find.textContaining('4')), findsWidgets);
    expect(k('open_stock'), findsNothing);
    expect(k('pd_grid'), findsNothing);
  });

  testWidgets('قائمة المنتجات: عدد الخيارات، والقلم يفتح المحرر الكامل', (t) async {
    await open(
      t,
      const ProductsScreen(),
      routes: (s) => s
        ..on(
          'GET',
          '$a/products',
          (_) => {
            'products': [
              {'id': 7, 'name': 'مسكة هاتف', 'price': 5, 'stock': 7, 'low_stock': 1, 'is_visible': true, 'has_options': true, 'option_count': 2, 'option_out': 1},
            ],
            'total': 1,
            'page': 1,
            'pages': 1,
          },
        )
        ..on('GET', '$a/products/7', (_) => {'product': grip()}),
    );
    expect(find.textContaining('2 خيارات · 1 نافد'), findsOneWidget);
    expect(find.byIcon(Icons.add_box_outlined), findsNothing);
    await tap(t, k('quick_7'));
    expect(find.byType(ProductEditScreen), findsOneWidget);
  });

  testWidgets('تعديل فاتورة شراء محفوظة: سطر اللون يرجع برقم خياره', (t) async {
    final env = await open(
      t,
      const PurchaseEditor(
        purchase: {
          'id': 3,
          'number': 'P-3',
          'items': [
            {'id': 1, 'product_id': 7, 'variant_id': 71, 'name': 'مسكة هاتف — برتقالي', 'qty': 2, 'unit_cost': 2, 'landed_cost': 2, 'price': 6.5, 'stock': 4},
            {'id': 2, 'product_id': 8, 'variant_id': 80, 'name': 'سماعة — HyperX', 'qty': 1, 'unit_cost': 3, 'landed_cost': 3, 'price': 9, 'stock': 4},
          ],
        },
      ),
      routes: (s) => s
        ..on('GET', '$a/systempos/suppliers', (_) => {'suppliers': []})
        ..on(
          'GET',
          '$a/systempos/sell/products',
          (r) => {
            'products': [
              if (r.url.queryParameters['q'] == 'مسكة هاتف') {'variant_id': 71, 'name': 'مسكة هاتف', 'variant': 'برتقالي'},
              if (r.url.queryParameters['q'] == 'سماعة — HyperX') {'variant_id': 80, 'name': 'سماعة — HyperX', 'variant': null},
            ],
          },
        )
        ..on('POST', '$a/systempos/purchases/3', (_) => http.Response('{"error":{"message":"x"}}', 422)),
    );
    await t.scrollUntilVisible(k('pu_save'), 300, scrollable: find.byType(Scrollable).first);
    await tap(t, k('pu_save'));
    final items = sent(env, 'systempos/purchases/3')['items'] as List;
    expect(items[0]['variant_id'], 71);
    expect((items[1] as Map).containsKey('variant_id'), isFalse);
  });

  testWidgets('تعديل الطلب: اللون يظهر تحت المنتج', (t) async {
    await open(
      t,
      const OrderEditScreen(
        order: {
          'id': 1,
          'number': '1',
          'edit_items': [
            {'id': 5, 'product_id': 7, 'variant_id': 71, 'name': 'مسكة هاتف', 'variant': 'برتقالي', 'price': 6.5, 'qty': 1},
          ],
        },
      ),
    );
    expect(find.text('برتقالي'), findsOneWidget);
  });

  testWidgets('إعدادات البريد: كلمة مرور المالك تُطلب ثم يُعاد الحفظ معها', (t) async {
    final passes = <dynamic>[];
    final env = await open(
      t,
      const MailScreen(),
      routes: (s) => s
        ..on(
          'GET',
          '$a/settings',
          (_) => {
            'store': {'name_ar': 'م'},
            'customer_accounts': {},
            'mail': {'host': 'smtp.x.com', 'port': 587},
          },
        )
        ..on('PUT', '$a/settings', (r) {
          final p = (jsonDecode(r.body) as Map)['current_password'];
          passes.add(p);
          if (p == 'right') return {'message': 'تم'};
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'error': {'message': p == null ? 'تحتاج كلمة المرور' : 'كلمة المرور غير صحيحة.', 'code': p == null ? 'password_required' : 'password_wrong'},
              }),
            ),
            422,
          );
        }),
    );
    expect(env.server.calls('GET', '$a/settings'), hasLength(1));
    // زر الحفظ يدور أثناء السؤال ← لا pumpAndSettle
    Future<void> press(Finder x) async {
      await t.tap(x);
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.ensureVisible(find.text('حفظ'));
    await press(find.text('حفظ'));
    await press(k('owner_pass_ok'));
    expect(find.text('اكتب كلمة المرور.'), findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 1008);
    await t.pump();
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pump();
    await t.enterText(k('owner_pass'), 'bad');
    await press(k('owner_pass_ok'));
    expect(find.text('كلمة المرور غير صحيحة.'), findsOneWidget);
    await t.enterText(k('owner_pass'), 'right');
    await press(k('owner_pass_ok'));
    expect(k('owner_pass'), findsNothing);
    expect(passes, [null, 'bad', 'right']);
  });
}
