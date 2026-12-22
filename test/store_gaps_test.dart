import 'package:control_app_admin/screens/catalog/product_images.dart';
import 'package:control_app_admin/screens/customer_addresses.dart';
import 'package:control_app_admin/screens/customer_info_screen.dart';
import 'package:control_app_admin/screens/delivery_feedback.dart';
import 'package:control_app_admin/screens/product_extras.dart';
import 'package:control_app_admin/screens/product_grid_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/screens/returns_screen.dart';
import 'package:control_app_admin/screens/settings/ip_blocks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// ميزات لوحة الويب التي أُضيفت للتطبيق (22 ديسمبر 2026)
void main() {
  const a = '/api/mobile/admin';

  Future<TestEnv> open(WidgetTester t, Widget w, void Function(FakeServer s) routes, {String role = 'owner'}) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final env = TestEnv(role: role);
    routes(env.server);
    await t.pumpWidget(env.wrap(w));
    await t.pumpAndSettle();
    return env;
  }

  Finder k(String key) => find.byKey(Key(key));

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Map<String, dynamic> body(TestEnv e, String m, String p) => e.server.bodyOf(e.server.calls(m, '$a/$p').single);

  group('الإرجاع والاستبدال', () {
    void routes(FakeServer s) => s
      ..on(
        'GET',
        '$a/returns',
        (_) => {
          'returns': [
            {
              'id': 4,
              'type': 'return',
              'type_ar': 'إرجاع',
              'reason_ar': 'المنتج معيب',
              'note': 'ما يشتغل أبداً من أول يوم وصلني فيه الطلب',
              'items': [
                {'name': 'سماعة أبل إيربودز برو الجيل الثاني مع علبة شحن', 'qty': 1},
              ],
              'images': ['https://shop.test/a.jpg'],
              'status': 'pending',
              'status_ar': 'قيد المراجعة',
              'order_id': 9,
              'number': '1009',
              'customer': {'name': 'محمد عبدالله الطويل جداً جداً'},
              'order_total': 25.5,
              'created_at': '2026-12-20T10:00:00Z',
            },
          ],
          'counts': {'pending': 1, 'approved': 2, 'received': 0, 'completed': 5, 'rejected': 0},
          'settings': {'customer_cancel': true, 'returns_enabled': false, 'returns_days': 14},
          'pages': 1,
          'total': 1,
        },
      )
      ..on('PUT', '$a/returns/4', (_) => {'message': 'تم'})
      ..on('PUT', '$a/returns-settings', (_) => {'message': 'تم'});

    testWidgets('القائمة، التنبيه أن الحالة لا تغيّر المخزون، والحفظ', (t) async {
      final e = await open(t, const ReturnsScreen(), routes);
      expect(find.text('مفتوحة  3'), findsOneWidget);
      expect(k('rt_off'), findsOneWidget);
      await tap(t, k('rt_edit_4'));
      expect(k('rt_warn'), findsOneWidget);
      await tap(t, k('rt_st_approved'));
      await t.enterText(k('rt_note'), 'أرسله للمحل');
      await tap(t, k('rt_notify'));
      await tap(t, k('rt_save'));
      expect(body(e, 'PUT', 'returns/4'), {'status': 'approved', 'admin_note': 'أرسله للمحل', 'notify': false});
    });

    testWidgets('الإعدادات للمالك (مدة 1–365) والموظف بدونها', (t) async {
      final e = await open(t, const ReturnsScreen(), routes);
      await tap(t, k('rt_settings'));
      await tap(t, k('rt_set_returns'));
      await t.enterText(k('rt_set_days'), '400');
      await tap(t, k('rt_set_save'));
      expect(e.server.calls('PUT', '$a/returns-settings'), isEmpty);
      await t.enterText(k('rt_set_days'), '٧');
      await tap(t, k('rt_set_save'));
      expect(body(e, 'PUT', 'returns-settings'), {'customer_cancel': true, 'returns_enabled': true, 'returns_days': 7});
      await t.pumpAndSettle(const Duration(seconds: 5));
      await open(t, const ReturnsScreen(key: ValueKey(2)), routes, role: 'staff');
      expect(k('rt_settings'), findsNothing);
      expect(k('rt_edit_4'), findsOneWidget);
    });

    testWidgets('مربع الرئيسية برقم المعلّق', (t) async {
      await open(t, const Scaffold(body: StoreShortcuts()), routes);
      expect(find.descendant(of: k('ss_returns_count'), matching: find.text('1')), findsOneWidget);
    });
  });

  group('الوصف', () {
    test('ذهاب وعودة بدون ضياع', () {
      for (final h in [
        '<h2>عنوان</h2><p>نص <strong>عريض</strong> وعادي</p><ul><li>أول</li><li>ثاني</li></ul><ol><li>واحد</li><li>اثنين</li></ol><p>5 &lt; 6 &amp; 7</p>',
        '<p>سطر</p><p><br></p><p>سطر</p>',
        '<h3>صغير</h3>',
      ]) {
        expect(textToDescription(descriptionToText(h)!), h);
      }
      expect(descriptionToText(null), '');
      expect(textToDescription(''), '');
      expect(descriptionToText('<p>أول<br>ثاني</p>'), 'أول\nثاني');
    });

    test('التنسيق المتقدم لا يُحوَّل', () {
      for (final h in [
        '<p style="text-align:center">أ</p>',
        '<p><img src="/a.jpg"></p>',
        '<p><em>مائل</em></p>',
        '<p><a href="/x">رابط</a></p>',
        '<iframe src="https://youtube.com/x"></iframe>',
        '<ul><li>أ<ul><li>ب</li></ul></li></ul>',
        '<table><tr><td>1</td></tr></table>',
      ]) {
        expect(descriptionToText(h), isNull, reason: h);
      }
    });

    testWidgets('وصف منسّق من الويب: الإضافة في آخره تُبقي القديم', (t) async {
      String? out;
      await open(
        t,
        Builder(
          builder: (c) => TextButton(
            onPressed: () async => out = await Navigator.push(c, MaterialPageRoute<String>(builder: (_) => const DescriptionScreen(html: '<p><img src="/a.jpg"></p>'))),
            child: const Text('افتح'),
          ),
        ),
        (_) {},
      );
      await tap(t, find.text('افتح'));
      expect(k('ds_text'), findsNothing);
      await tap(t, k('ds_append'));
      await t.enterText(k('ds_text'), '- نقطة');
      await tap(t, k('ds_done'));
      expect(out, '<p><img src="/a.jpg"></p><ul><li>نقطة</li></ul>');
    });
  });

  group('محرر المنتج', () {
    final product = {
      'id': 5,
      'name_ar': 'سماعة',
      'price': 10,
      'stock_qty': 3,
      'images': [],
      'barcode': '123',
      'track_serial': false,
      'is_service': false,
      'preorder': false,
      'highlights': ['خفيفة'],
      'specs': [
        {'k': 'اللون', 'v': 'أسود', 'icon': 'color'},
      ],
      'description': '<p><img src="/a.jpg"></p>',
    };

    testWidgets('يرسل المميزات والمواصفات والباركود وIMEI والحجز، والوصف كما هو', (t) async {
      final e = await open(t, ProductEditScreen(product: product), (s) => s.on('POST', '$a/products/5', (_) => {'message': 'تم', 'product': product}));
      await tap(t, k('hl_add'));
      await t.enterText(k('hl_1'), 'بطارية قوية');
      await tap(t, k('sp_add'));
      await t.enterText(k('sp_k_1'), 'الوزن');
      await t.enterText(k('sp_v_1'), '50 جرام');
      await t.ensureVisible(k('pe_barcode'));
      await t.enterText(k('pe_barcode'), 'ABC-9');
      await tap(t, k('pe_serial'));
      await tap(t, k('pe_preorder'));
      await t.enterText(k('pe_preorder_note'), 'يوصل خلال أسبوع');
      await t.pump();
      await tap(t, find.text('حفظ').last);
      final b = body(e, 'POST', 'products/5');
      expect(b['highlights'], ['خفيفة', 'بطارية قوية']);
      expect(b['specs'], [
        {'k': 'اللون', 'v': 'أسود', 'icon': 'color'},
        {'k': 'الوزن', 'v': '50 جرام'},
      ]);
      expect([b['barcode'], b['track_serial'], b['preorder'], b['preorder_note'], b['is_service']], ['ABC-9', true, true, 'يوصل خلال أسبوع', false]);
      expect(b['description'], product['description']);
    });

    testWidgets('التمرير بعيداً ثم الرجوع لا يضيّع المكتوب', (t) async {
      await open(t, ProductEditScreen(product: product), (_) {});
      await tap(t, k('hl_add'));
      await t.enterText(k('hl_1'), 'بطارية قوية');
      await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -6000));
      await t.pumpAndSettle();
      await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, 6000));
      await t.pumpAndSettle();
      expect(find.text('بطارية قوية'), findsOneWidget);
    });

    testWidgets('خدمة بدون مخزون: تنبيه إذا عنده كمية، والإلغاء لا يغيّر', (t) async {
      await open(t, ProductEditScreen(product: product), (_) {});
      await tap(t, k('pe_service'));
      expect(find.textContaining('كميته (3) ما تنقص'), findsOneWidget);
      await tap(t, find.text('إلغاء').last);
      expect(t.widget<SwitchListTile>(k('pe_service')).value, isFalse);
    });

    testWidgets('خادم بدون نقطة بيع: لا يظهر الباركود والخدمة', (t) async {
      await open(t, const ProductEditScreen(product: {'id': 5, 'name_ar': 'س', 'price': 1, 'stock_qty': 1, 'images': []}), (_) {});
      expect(k('pe_barcode'), findsNothing);
      expect(k('pe_service'), findsNothing);
      expect(k('pe_preorder'), findsOneWidget);
    });
  });

  group('المقاسات والألوان', () {
    Map<String, dynamic> v(int id, String? c, int stock, {bool main = false, num price = 10}) => {
      'id': id,
      'size': null,
      'color': c,
      'name': c ?? '',
      'barcode': null,
      'price': price,
      'stock': stock,
      'is_active': true,
      'is_main': main,
    };
    Map<String, dynamic> grid(List<Map> vs) => {
      'grid': {
        'product': {'id': 5, 'name': 'كفر', 'is_external': false},
        'sizes': [],
        'colors': [for (final x in vs) ?x['color']],
        'variants': vs,
        'total': 5,
      },
    };

    testWidgets('يحفظ المتغيّر فقط', (t) async {
      final e = await open(
        t,
        const ProductGridScreen(productId: 5),
        (s) => s
          ..on('GET', '$a/systempos/products/5/grid', (_) => grid([v(1, 'أسود', 3, main: true), v(2, 'أبيض', 2)]))
          ..on(
            'POST',
            '$a/systempos/products/5/grid/cells',
            (_) => {
              ...grid([v(1, 'أسود', 3, main: true), v(2, 'أبيض', 7)]),
              'message': 'تم',
            },
          ),
      );
      expect(k('gr_on_1'), findsNothing);
      await t.enterText(k('gr_qty_2'), '7');
      await t.pump();
      await tap(t, k('gr_save'));
      expect(body(e, 'POST', 'systempos/products/5/grid/cells'), {
        'cells': [
          {'id': 2, 'stock': 7},
        ],
      });
    });

    testWidgets('انباع شي أثناء التعديل ← لا يُحفظ ويظهر الرقم الحالي', (t) async {
      var n = 0;
      final e = await open(t, const ProductGridScreen(productId: 5), (s) => s.on('GET', '$a/systempos/products/5/grid', (_) => grid([v(1, 'أسود', 3, main: true), v(2, 'أبيض', n++ == 0 ? 2 : 1)])));
      await t.enterText(k('gr_qty_2'), '7');
      await t.pump();
      await tap(t, k('gr_save'));
      expect(e.server.calls('POST', '$a/systempos/products/5/grid/cells'), isEmpty);
      expect(t.widget<TextField>(k('gr_qty_2')).controller!.text, '1');
    });

    testWidgets('إضافة ألوان: يوضّح من ياخذ الكمية وأنها لا تُحذف', (t) async {
      final e = await open(
        t,
        const ProductGridScreen(productId: 5),
        (s) => s
          ..on('GET', '$a/systempos/products/5/grid', (_) => grid([v(1, null, 5, main: true)]))
          ..on('POST', '$a/systempos/products/5/grid', (_) => grid([v(1, 'أسود', 5, main: true), v(2, 'أبيض', 0)])),
      );
      await tap(t, k('gr_add'));
      await t.enterText(k('gr_colors'), 'أسود، أبيض');
      await t.pump();
      expect(find.textContaining('«أسود» ياخذ الكمية الحالية (5)'), findsOneWidget);
      expect(find.textContaining('ما ينحذف'), findsOneWidget);
      await tap(t, k('gr_create'));
      expect(body(e, 'POST', 'systempos/products/5/grid'), {
        'sizes': [],
        'colors': ['أسود', 'أبيض'],
      });
      expect(k('gr_2'), findsOneWidget);
    });
  });

  testWidgets('معلومات العميل من الطلب + سجل الدخول، والضغط على IP يفتح الحظر', (t) async {
    final acc = {
      'id': 7,
      'name': 'سارة',
      'source': 'ios',
      'source_label': 'تطبيق آيفون',
      'registered_at': '2026-12-01T10:00:00Z',
      'ip': '185.23.10.4',
      'country': 'KW',
      'country_name': 'الكويت',
      'device': 'iPhone 15 · iOS 19',
    };
    await open(
      t,
      const CustomerInfoScreen(orderId: 9),
      (s) => s.on(
        'GET',
        '$a/orders/9/customer-info',
        (_) => {
          'info': {
            'account': acc,
            'order': {
              'source': 'web',
              'source_label': 'الموقع',
              'at': '2026-12-02T10:00:00Z',
              'ip': '2001:0db8:85a3:0000:0000:8a2e:0370:7334',
              'country': 'KW',
              'country_name': 'الكويت',
              'device': 'Safari',
            },
            'number': '1009',
          },
          'logins': [
            {
              'event': 'login',
              'event_label': 'دخول',
              'via_label': 'بالبريد',
              'source': 'ios',
              'source_label': 'تطبيق آيفون',
              'at': '2026-12-02T10:00:00Z',
              'ip': '185.23.10.4',
              'new_ip': true,
              'changed_from': 'السعودية',
            },
          ],
        },
      ),
    );
    expect(k('ci_order'), findsOneWidget);
    expect(k('ci_account'), findsOneWidget);
    expect(find.text('IP جديد'), findsOneWidget);
    await tap(t, find.text('185.23.10.4').first);
    expect(k('ip_block'), findsOneWidget);
  });

  group('عناوين العميل', () {
    final addr = {
      'id': 3,
      'label': 'البيت',
      'recipient': 'سارة',
      'phone': '99999999',
      'country_code': 'KW',
      'city': 'حولي',
      'area': 'السالمية',
      'block': '5',
      'street': '10',
      'building': '2',
      'is_default': 1,
    };
    Widget card(List<dynamic> got, {bool edit = true}) => Scaffold(
      body: ListView(
        children: [
          CustomerAddressesCard(customer: const {'id': 7, 'name': 'سارة', 'phone': '99999999', 'phone_country': 'KW'}, addresses: [addr], canEdit: edit, onChanged: got.addAll),
        ],
      ),
    );

    testWidgets('إضافة: أخطاء الخادم تحت الخانة ثم الحفظ', (t) async {
      final got = <dynamic>[];
      await open(
        t,
        card(got),
        (s) => s.on(
          'POST',
          '$a/customers/7/addresses',
          (_) => {
            'addresses': [addr],
            'message': 'تم',
          },
        ),
      ).then((e) async {
        await tap(t, k('ad_add'));
        await tap(t, find.byKey(const ValueKey('ad_city_KW')));
        await tap(t, find.text('الأحمدي').last);
        await t.enterText(k('ad_area'), 'الفحيحيل');
        await t.enterText(k('ad_block'), '3');
        await tap(t, k('ad_save'));
        final b = body(e, 'POST', 'customers/7/addresses');
        expect([b['recipient'], b['phone'], b['country_code'], b['city'], b['area'], b['block'], b['is_default']], ['سارة', '99999999', 'KW', 'الأحمدي', 'الفحيحيل', '3', false]);
        expect(got, hasLength(1));
      });
    });

    testWidgets('حذف بعد تأكيد، والموظف يشوف فقط', (t) async {
      final e = await open(t, card([]), (s) => s.on('DELETE', '$a/customers/7/addresses/3', (_) => {'addresses': [], 'message': 'تم'}));
      await tap(t, k('ad_menu_3'));
      expect(find.text('اجعله الافتراضي'), findsNothing);
      await tap(t, find.text('حذف'));
      expect(e.server.calls('DELETE', '$a/customers/7/addresses/3'), isEmpty);
      await tap(t, find.text('حذف').last);
      expect(e.server.calls('DELETE', '$a/customers/7/addresses/3'), hasLength(1));
      await open(t, card([], edit: false), (_) {});
      expect(k('ad_add'), findsNothing);
      expect(k('ad_menu_3'), findsNothing);
    });
  });

  group('تحديد عدة منتجات', () {
    void routes(FakeServer s) => s
      ..on(
        'GET',
        '$a/products',
        (_) => {
          'products': [
            for (final i in [1, 2]) {'id': i, 'name': 'منتج $i', 'price': 5, 'stock': 4, 'cost': 2, 'is_visible': true},
          ],
          'total': 2,
          'pages': 1,
        },
      )
      ..on('POST', '$a/products/bulk', (_) => {'message': 'تم'});

    testWidgets('حذف: ضغطة مطوّلة، تأكيد يوضّح الكمية، ثم الإرسال', (t) async {
      final e = await open(t, const ProductsScreen(), routes);
      await t.ensureVisible(k('pt_1'));
      await t.longPress(k('pt_1'));
      await t.pumpAndSettle();
      await tap(t, k('pt_2'));
      expect(find.text('محدد: 2'), findsOneWidget);
      await tap(t, k('bulk_delete'));
      expect(find.textContaining('(8 قطعة'), findsOneWidget);
      expect(e.server.calls('POST', '$a/products/bulk'), isEmpty);
      await tap(t, find.text('حذف منتجين'));
      expect(body(e, 'POST', 'products/bulk'), {
        'action': 'delete',
        'ids': [1, 2],
      });
      expect(k('bulk_bar'), findsNothing);
    });

    testWidgets('الموظف لا يحدد', (t) async {
      await open(t, const ProductsScreen(), routes, role: 'staff');
      await t.ensureVisible(k('pt_1'));
      await t.longPress(k('pt_1'));
      await t.pumpAndSettle();
      expect(k('bulk_bar'), findsNothing);
      expect(k('bulk_start'), findsNothing);
    });
  });

  group('حظر IP والسجل', () {
    void routes(FakeServer s) => s
      ..on(
        'GET',
        '$a/ip-blocks',
        (_) => {
          'blocks': [
            {'id': 2, 'ip': '1.2.3.4', 'reason': 'إزعاج', 'notes': 'ملاحظة', 'attempts': 6, 'created_at': '2026-12-01T10:00:00Z'},
          ],
          'my_ip': '5.5.5.5',
        },
      )
      ..on(
        'GET',
        '$a/activity/ips',
        (_) => {
          'ips': [
            {
              'ip': '9.9.9.9',
              'visits': 12,
              'failed_logins': 3,
              'customers': [
                {'id': 1, 'name': 'علي'},
              ],
              'customers_count': 2,
              'last': '2026-12-01T10:00:00Z',
              'blocked': false,
            },
          ],
          'pages': 1,
        },
      )
      ..on(
        'GET',
        '$a/activity',
        (_) => {
          'activities': [
            {
              'id': 1,
              'type': 'login',
              'type_ar': 'تسجيل دخول',
              'group': 'auth',
              'ip': '9.9.9.9',
              'blocked': false,
              'device': 'iPhone',
              'at': '2026-12-01T10:00:00Z',
              'customer': {'id': 1, 'name': 'علي'},
            },
          ],
          'groups': {'auth': 'الدخول', 'order': 'الطلبات'},
          'pages': 1,
        },
      )
      ..on('POST', '$a/ip-blocks', (_) => {'message': 'تم'})
      ..on('PUT', '$a/ip-blocks/2', (_) => {'message': 'تم'})
      ..on('DELETE', '$a/ip-blocks/2', (_) => {'message': 'تم'});

    testWidgets('حظر من «كل العناوين» مع تحذير بعدد العملاء', (t) async {
      final e = await open(t, const IpBlocksScreen(), routes);
      await tap(t, find.text('كل العناوين'));
      await tap(t, k('ipr_9.9.9.9'));
      await tap(t, k('ip_block'));
      expect(find.textContaining('2 عملاء مسجّلين'), findsOneWidget);
      await t.enterText(k('ib_reason'), 'محاولات دخول');
      await tap(t, k('ib_ok'));
      expect(body(e, 'POST', 'ip-blocks'), {'ip': '9.9.9.9', 'reason': 'محاولات دخول'});
    });

    testWidgets('إلغاء الحظر، وتعديل السبب يُبقي الملاحظات', (t) async {
      final e = await open(t, const IpBlocksScreen(), routes);
      await tap(t, k('ib_edit_2'));
      await t.enterText(find.byType(TextField).last, 'سبب جديد');
      await tap(t, find.byType(FilledButton).last);
      expect(body(e, 'PUT', 'ip-blocks/2'), {'reason': 'سبب جديد', 'notes': 'ملاحظة'});
      await tap(t, k('ib_del_2'));
      await tap(t, find.widgetWithText(FilledButton, 'إلغاء الحظر'));
      expect(e.server.calls('DELETE', '$a/ip-blocks/2'), hasLength(1));
    });

    testWidgets('سجل النشاط: فلتر النوع والزوار', (t) async {
      final e = await open(t, const ActivityLogScreen(), routes);
      expect(k('al_1'), findsOneWidget);
      await tap(t, find.text('الدخول'));
      await tap(t, find.text('عملاء مسجّلين'));
      expect(e.server.calls('GET', '$a/activity').last.url.queryParameters, containsPair('type', 'group:auth'));
      expect(e.server.calls('GET', '$a/activity').last.url.queryParameters, containsPair('who', 'customers'));
    });
  });

  group('إدارة مكتبة الصور', () {
    final folders = [
      {'id': 1, 'name': 'سماعات', 'parent_id': null, 'files': 3, 'folders': 1},
    ];
    void routes(FakeServer s) => s
      ..on(
        'GET',
        '$a/media',
        (_) => {
          'folders': folders,
          'files': [
            for (final i in [7, 8]) {'id': i, 'url': '/storage/$i.png', 'thumb': '/storage/$i.png', 'name': '$i.png', 'title': '', 'alt': '', 'used': i == 7 ? 1 : 0},
          ],
          'all_folders': folders,
        },
      )
      ..on('POST', '$a/media/7', (_) => {'message': 'تم'})
      ..on('POST', '$a/media/bulk', (_) => {'message': 'تم'})
      ..on('POST', '$a/media/folders/1', (_) => {'message': 'تم'})
      ..on('DELETE', '$a/media/folders/1', (_) => {'message': 'تم'});

    setUp(() => MediaPrefs.lastFolder = null);

    testWidgets('اسم الصورة، وحذفها بتحذير المنتجات', (t) async {
      final e = await open(t, const MediaLibraryScreen(), routes);
      await tap(t, k('mi_7'));
      await t.enterText(k('mi_title'), 'سماعة سوداء');
      await tap(t, k('mi_save'));
      expect(body(e, 'POST', 'media/7'), {'title': 'سماعة سوداء', 'alt': ''});
      await tap(t, k('mi_7'));
      await tap(t, k('mi_delete'));
      expect(find.textContaining('مكسورة عند العملاء'), findsOneWidget);
      expect(find.textContaining('مستخدمة في قسم أو علامة'), findsOneWidget);
      expect(e.server.calls('POST', '$a/media/bulk'), isEmpty);
      await tap(t, find.text('حذف').last);
      expect(body(e, 'POST', 'media/bulk'), {
        'action': 'delete',
        'ids': [7],
      });
    });

    testWidgets('تحديد عدة صور ونقلها لمجلد', (t) async {
      final e = await open(t, const MediaLibraryScreen(), routes);
      await t.longPress(k('mi_7'));
      await t.pumpAndSettle();
      await tap(t, k('mi_8'));
      expect(find.text('محدد: 2'), findsOneWidget);
      await tap(t, k('media_move'));
      await tap(t, find.text('سماعات').last);
      await tap(t, k('folder_pick'));
      expect(body(e, 'POST', 'media/bulk'), {
        'action': 'move',
        'ids': [7, 8],
        'folder_id': 1,
      });
      expect(MediaPrefs.lastFolder, isNull);
    });

    testWidgets('المجلد: إعادة تسمية وحذف (محتواه يبقى)، والموظف لا', (t) async {
      final e = await open(t, const MediaLibraryScreen(), routes);
      await t.longPress(k('mf_1'));
      await t.pumpAndSettle();
      await tap(t, k('mf_rename'));
      await t.enterText(find.byType(TextField).last, 'هدفون');
      await tap(t, find.byType(FilledButton).last);
      expect(body(e, 'POST', 'media/folders/1')['name'], 'هدفون');
      await t.longPress(k('mf_1'));
      await t.pumpAndSettle();
      await tap(t, k('mf_delete'));
      expect(find.textContaining('ما ينحذف، ينتقل'), findsOneWidget);
      await tap(t, find.text('حذف المجلد').last);
      expect(e.server.calls('DELETE', '$a/media/folders/1'), hasLength(1));
      await open(t, const MediaLibraryScreen(key: ValueKey(2)), routes, role: 'staff');
      await t.longPress(k('mf_1'));
      await t.pumpAndSettle();
      expect(k('mf_delete'), findsNothing);
    });
  });
}
