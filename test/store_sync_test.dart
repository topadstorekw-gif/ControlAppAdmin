import 'package:control_app_admin/core/format.dart';
import 'package:control_app_admin/screens/catalog/brands_screen.dart';
import 'package:control_app_admin/screens/catalog/product_images.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/pos/pos_settings_screen.dart';
import 'package:control_app_admin/screens/pos/purchase_files.dart';
import 'package:control_app_admin/screens/pos/purchases_screen.dart';
import 'package:control_app_admin/screens/pos/reports_screen.dart';
import 'package:control_app_admin/screens/pos/sales_screen.dart';
import 'package:control_app_admin/screens/pos/scan_screen.dart';
import 'package:control_app_admin/screens/pos/sell_screen.dart';
import 'package:control_app_admin/screens/pos/stock_screen.dart';
import 'package:control_app_admin/screens/pos/used_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/widgets/common.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'pos_test.dart' show base, err, product, sale, sellBoot;

/// مزامنة التطبيق مع تحديثات المتجر الأخيرة (ديسمبر 2026)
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

  testWidgets('تقارير الشركة المختصرة: رأس المال، الأرباح بعد التوصيل، حسب المنتج، المستحقات، حركة المخزون', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/reports/capital',
        (_) => {
          'inventory': {'cost_value': 900.0, 'units': 30, 'items': 4, 'missing_cost': 1},
          'equity': {'capital': 900.0, 'net_worth': 5000.0},
        },
      )
      ..on(
        'GET',
        '$base/reports/profit',
        (_) => {
          'revenue': 500,
          'cogs': 300,
          'gross_profit': 200,
          'delivery': {'count': 2, 'charged': 4, 'cost': 6, 'net': -2},
          'fees': 5,
          'expenses': 50,
          'expenses_by_category': [
            {'name': 'إيجار', 'amount': 50},
          ],
          'net_profit': 143,
          'orders': 7,
        },
      )
      ..on(
        'GET',
        '$base/reports/breakdown',
        (_) => {
          'rows': [
            {'id': 5, 'name': 'سماعة', 'qty': 2, 'revenue': 20, 'profit': 4, 'margin': 20},
            {'id': 6, 'name': 'شاحن', 'qty': 1, 'revenue': 10, 'profit': 7, 'margin': 70},
          ],
        },
      )
      ..on(
        'GET',
        '$base/customers',
        (_) => {
          'customers': [
            {'id': 9, 'name': 'أحمد', 'phone': '96550001111', 'due': 12.5},
          ],
          'due_total': 12.5,
          'no_customer_due': 3,
          'page': 1,
          'pages': 1,
        },
      )
      ..on(
        'GET',
        '$base/movements',
        (_) => {
          'movements': [
            {
              'id': 1,
              'type': 'pos_sale',
              'type_label': 'بيع',
              'product': 'سماعة',
              'change': -2,
              'after': 3,
              'ref': 'S-1',
              'ref_type': 'sale',
              'ref_id': 77,
              'party': 'أحمد',
              'at': '2026-12-12 10:00:00',
            },
            {'id': 2, 'type': 'deleted', 'type_label': 'حذف', 'product': 'قديم', 'change': -1, 'after': 0, 'at': '2026-12-12 09:00:00'},
          ],
          'total': 2,
          'page': 1,
          'pages': 1,
        },
      );
    await t.pumpWidget(env.wrap(const ReportsScreen()));
    await t.pumpAndSettle();
    // رأس المال أول تبويب = البضاعة بسعر التكلفة (وليس صافي قيمة المحل)
    expect(find.text('900.000 د.ك'), findsOneWidget);
    expect(find.text('5,000.000 د.ك'), findsNothing);
    expect(find.text('اليوم'), findsNothing);
    expect(find.text('الرقابة'), findsNothing);
    await tap(t, find.text('الأرباح'));
    // الربح بعد التوصيل = 200 + (−2) = 198
    expect(find.text('198.000 د.ك'), findsWidgets);
    expect(find.text('أجرة المندوب والشحن'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('net_profit')), matching: find.text('143.000 د.ك')), findsOneWidget);
    expect(env.server.calls('GET', '$base/reports/profit').single.url.queryParameters['from'], endsWith('-01'));
    // من/إلى يعيد التحميل
    expect(find.byKey(const Key('range_from')), findsOneWidget);
    await tap(t, find.text('حسب المنتج'));
    expect(find.text('ربح 11.000 د.ك'), findsOneWidget);
    expect(env.server.calls('GET', '$base/reports/breakdown').single.url.queryParameters['by'], 'product');
    await tap(t, find.text('المستحقات'));
    expect(find.text('15.500 د.ك'), findsOneWidget); // 12.5 + 3 بدون عميل
    expect(find.text('فواتير بدون اسم عميل'), findsOneWidget);
    expect(find.byKey(const Key('range_from')), findsNothing);
    await tap(t, find.text('حركة المخزون'));
    expect(find.text('2 حركة'), findsOneWidget);
    expect(find.text('#S-1 · أحمد'), findsOneWidget);
    expect(find.text('حذف منتج'), findsOneWidget);
    await t.tap(find.descendant(of: find.byKey(const Key('move_types')), matching: find.text('شراء')));
    await t.pumpAndSettle();
    expect(env.server.calls('GET', '$base/movements').last.url.queryParameters['type'], 'purchase,purchase_cancel');
  });

  testWidgets('المخزون: بدون القيمة بسعر البيع والربح المتوقع وبدون تبويب الانتهاء', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/inventory/value',
      (_) => {
        'value': {'cost_value': 100.0, 'retail_value': 150.0, 'expected_profit': 50.0, 'units': 9, 'items': 3},
      },
    );
    await t.pumpWidget(env.wrap(const StockScreen()));
    await t.pumpAndSettle();
    expect(find.text('القيمة بالتكلفة'), findsOneWidget);
    expect(find.text('القيمة بسعر البيع'), findsNothing);
    expect(find.text('الربح المتوقع'), findsNothing);
    expect(find.text('الانتهاء'), findsNothing);
  });

  testWidgets('البيع عند الاستلام مع توصيل مندوب: الرسوم تنضاف للإجمالي والأجرة تُرسل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/sell/boot',
        (_) => {
          ...sellBoot(),
          'settings': {
            'show_images': false,
            'credit': true,
            'delivery': {'fee': 2.0, 'cost': 3.0},
          },
        },
      )
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1)],
          'total': 1,
          'page': 1,
          'pages': 1,
        },
      )
      ..on('POST', '$base/sales', (_) => {'message': 'تم', 'sale': sale()});
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sp_1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pay_btn')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dlv_box')), findsNothing);
    await t.tap(find.byKey(const Key('choice_cod')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('dlv_box')), findsOneWidget);
    // 10 + توصيل 2
    expect((t.widget(find.byKey(const Key('checkout_total'))) as Text).data, '12.000 د.ك');
    expect(find.text('المطلوب (منها توصيل 2.000 د.ك)'), findsOneWidget);
    expect(find.text('−1.000 د.ك'), findsOneWidget); // صافي التوصيل 2 − 3
    await tap(t, find.byKey(const Key('checkout_ok')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/sales').single);
    expect(b['cod'], true);
    expect(b['delivery'], {'enabled': true, 'fee': 2.0, 'cost': 3.0});
    expect((b['payments'] as List).first['amount'], 12.0);
  });

  testWidgets('صفحة الفاتورة: رسوم التوصيل وأجرة المندوب والربح بعد التوصيل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/sales/77',
      (_) => {
        'sale': {...sale(), 'total': 22.0, 'delivery_fee': 2.0, 'delivery_cost': 3.0, 'profit': 5.0},
      },
    );
    await t.pumpWidget(env.wrap(const SaleDetailScreen(id: 77)));
    await t.pumpAndSettle();
    await t.dragUntilVisible(find.byKey(const Key('sale_delivery_fee')), find.byType(ListView).first, const Offset(0, -300));
    await t.dragUntilVisible(find.byKey(const Key('sale_delivery_cost')), find.byType(ListView).first, const Offset(0, -300));
    expect(find.text('الربح بعد التوصيل'), findsOneWidget);
  });

  testWidgets('بعد التحصيل: رسالة الشكر يرسلها المتجر (sales/{id}/thanks)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/sales/77', (_) => {'sale': sale(due: 8)})
      ..on('POST', '$base/sales/77/pay', (_) => {'message': 'تم', 'sale': sale()})
      ..on('POST', '$base/sales/77/thanks', (_) => {'message': 'تم إرسال الرسالة.', 'sent': true});
    await t.pumpWidget(env.wrap(const SaleDetailScreen(id: 77)));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('collect_btn')));
    await tap(t, find.byKey(const Key('collect_ok')));
    expect(find.byKey(const Key('thanks_sheet')), findsOneWidget);
    await t.tap(find.byKey(const Key('paper_a4')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('thanks_phone')), '50001111');
    await tap(t, find.byKey(const Key('thanks_send')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/sales/77/thanks').single);
    expect(b['amount'], 8.0);
    expect(b['pdf'], true);
    expect(b['paper'], 'a4');
    expect(b['phone'], '96550001111');
  });

  testWidgets('فواتير المحل: حذف نهائي جماعي للمالك', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/sales',
        (_) => {
          'sales': [
            {'id': 1, 'number': 'S-1', 'status': 'completed', 'total': 5, 'paid': 5, 'refunded': 0, 'count': 1, 'created_at': '2026-12-12 10:00:00'},
            {'id': 2, 'number': 'S-2', 'status': 'completed', 'total': 7, 'paid': 7, 'refunded': 0, 'count': 1, 'created_at': '2026-12-12 10:00:00'},
          ],
          'page': 1,
          'pages': 1,
          'summary': {},
        },
      )
      ..on('POST', '$base/sales/bulk-delete', (_) => {'deleted': 2, 'failed': 0, 'message': 'تم حذف 2 فاتورة.'});
    await t.pumpWidget(env.wrap(const SalesScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('select_all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('bulk_delete')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف نهائي'));
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('POST', '$base/sales/bulk-delete').single)['ids'], unorderedEquals([1, 2]));
  });

  testWidgets('الموردين: المطلوب منك أو من المورد بوضوح', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/suppliers',
      (_) => {
        'suppliers': [
          {'id': 1, 'name': 'مورد أ', 'purchases': 100, 'paid': 60, 'balance': 40},
          {'id': 2, 'name': 'مورد ب', 'purchases': 50, 'paid': 55, 'balance': -5},
          {'id': 3, 'name': 'مورد ج', 'purchases': 20, 'paid': 20, 'balance': 0},
        ],
        'total_due': 40,
      },
    );
    await t.pumpWidget(env.wrap(const SuppliersScreen()));
    await t.pumpAndSettle();
    expect(find.text('قيمة المشتريات كاملة'), findsOneWidget);
    expect(find.text('170.000 د.ك'), findsOneWidget);
    expect(find.text('مطلوب منك للمورد'), findsOneWidget);
    expect(find.text('مطلوب من المورد لك'), findsOneWidget);
    expect(find.text('خالص'), findsOneWidget);
  });

  testWidgets('فاتورة شراء: حذف نهائي للمالك (purge)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/purchases/4',
        (_) => {
          'purchase': {'id': 4, 'number': 'P-4', 'status': 'received', 'items': [], 'total': 10, 'paid': 0, 'remaining': 10},
        },
      )
      ..on('POST', '$base/purchases/4/purge', (_) => {'message': 'تم الحذف'});
    await t.pumpWidget(env.wrap(const PurchaseScreen(id: 4)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pu_menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف نهائي'));
    await t.pumpAndSettle();
    await t.tap(find.text('حذف نهائي').last);
    await t.pumpAndSettle();
    expect(env.server.calls('POST', '$base/purchases/4/purge'), hasLength(1));
  });

  testWidgets('فاتورة شراء: إرفاق صورة فاتورة المورد ثم حذفها', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    PurchaseAttachments.debugPicker = (source) async => (Uint8List.fromList([1, 2, 3]), 'inv.jpg');
    addTearDown(() => PurchaseAttachments.debugPicker = null);
    env.server
      ..on(
        'GET',
        '$base/purchases/4',
        (_) => {
          'purchase': {
            'id': 4,
            'number': 'P-4',
            'status': 'received',
            'items': [],
            'total': 10,
            'paid': 0,
            'remaining': 10,
            'attachments': [
              {'file': 'a1.pdf', 'name': 'old.pdf', 'type': 'pdf'},
            ],
          },
        },
      )
      ..on(
        'POST',
        '$base/purchases/files',
        (_) => {
          'file': {'file': 'b2.jpg', 'name': 'inv.jpg', 'type': 'image'},
        },
      )
      ..on('POST', '$base/purchases/4/files', (r) => {'attachments': env.server.bodyOf(r)['attachments']});
    await t.pumpWidget(env.wrap(const PurchaseScreen(id: 4)));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('att_add')));
    await t.tap(find.byKey(const Key('att_gallery')));
    await t.pumpAndSettle();
    final up = env.server.calls('POST', '$base/purchases/files').single;
    expect(up.headers['content-type'], startsWith('multipart/form-data'));
    expect(env.server.bodyOf(env.server.calls('POST', '$base/purchases/4/files').single)['attachments'], [
      {'file': 'a1.pdf', 'name': 'old.pdf'},
      {'file': 'b2.jpg', 'name': 'inv.jpg'},
    ]);
    expect(find.byKey(const Key('att_b2.jpg')), findsOneWidget);
    await tap(t, find.byKey(const Key('att_del_a1.pdf')));
    await t.tap(find.text('حذف').last);
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('POST', '$base/purchases/4/files').last)['attachments'], [
      {'file': 'b2.jpg', 'name': 'inv.jpg'},
    ]);
    expect(find.byKey(const Key('att_a1.pdf')), findsNothing);
  });

  testWidgets('فاتورة شراء: تصفّح المنتجات حسب العلامة وتحديد الكل ثم إضافتها', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/suppliers', (_) => {'suppliers': []})
      ..on(
        'GET',
        '$base/sell/boot',
        (_) => {
          'brands': [
            {'id': 7, 'name': 'سوني'},
          ],
          'categories': [
            {'id': 3, 'name': 'ألعاب', 'parent_id': null},
          ],
        },
      )
      ..on('GET', '$base/sell/products', (r) {
        final brand = r.url.queryParameters['brand'];
        final list = brand == '7' ? [product(1, cost: 5), product(2)] : [product(1, cost: 5), product(2), product(3)];
        return {'products': list, 'total': list.length, 'page': 1, 'pages': 1};
      });
    await t.pumpWidget(env.wrap(const PurchaseEditor()));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pu_browse')));
    expect(find.byKey(const Key('pb_3')), findsOneWidget);
    t.widget<FilterChips>(find.byKey(const Key('pb_brands'))).onChanged('7');
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['brand'], '7');
    expect(find.byKey(const Key('pb_3')), findsNothing);
    await t.tap(find.byKey(const Key('pb_all')));
    await t.pumpAndSettle();
    expect(find.text('إضافة 2 للفاتورة'), findsOneWidget);
    await t.tap(find.byKey(const Key('pb_2')));
    await t.pumpAndSettle();
    expect(find.text('إضافة 1 للفاتورة'), findsOneWidget);
    await t.tap(find.byKey(const Key('pb_done')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pl_cost_1')), findsOneWidget);
    expect(find.byKey(const Key('pl_cost_2')), findsNothing);
  });

  testWidgets('فاتورة شراء: تعديل SKU من بطاقة المنتج بمسح الكاميرا', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/suppliers', (_) => {'suppliers': []})
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1, cost: 5)],
          'total': 1,
          'page': 1,
          'pages': 1,
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/products/10',
        (_) => {
          'product': {'id': 10, 'price': 12.0, 'sale_price': null, 'stock_qty': 4, 'sku': null},
        },
      )
      ..on('PATCH', '/api/mobile/admin/products/10/quick', (_) => {'message': 'تم الحفظ.'});
    await t.pumpWidget(env.wrap(const PurchaseEditor()));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pu_search')), 'منتج');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pu_res_1')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pl_sku_1')));
    skuScanner = (_) async => 'RM12-512';
    addTearDown(() => skuScanner = null);
    await t.tap(find.byKey(const Key('sku_scan')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sku_save')));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('PATCH', '/api/mobile/admin/products/10/quick').single);
    expect(b, {'price': 12.0, 'sale_price': '', 'stock_qty': 4, 'stock_seen': 4, 'sku': 'RM12-512'});
    expect(find.text('SKU: RM12-512'), findsOneWidget);
  });

  testWidgets('تعديل العلامة لا يمسح SEO، وتعديل الكاشير يحفظ ربط حسابه', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/brands',
        (_) => {
          'brands': [
            {'id': 3, 'name': 'Sony', 'name_ar': 'سوني', 'slug': 'sony', 'description': '', 'color': null, 'is_active': true, 'products': 4},
          ],
        },
      )
      ..on('POST', '/api/mobile/admin/brands/3', (_) => {'message': 'تم'})
      ..on(
        'GET',
        '$base/cashiers',
        (_) => {
          'cashiers': [
            {'id': 2, 'name': 'سارة', 'role': 'cashier', 'is_active': true, 'admin_id': 9},
          ],
        },
      )
      ..on('POST', '$base/cashiers', (_) => {'message': 'تم'});
    await t.pumpWidget(env.wrap(const BrandsScreen()));
    await t.pumpAndSettle();
    await t.tap(find.text('سوني · Sony'));
    await t.pumpAndSettle();
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/brands/3').single);
    expect(b.containsKey('meta_title'), isFalse);
    expect(b.containsKey('meta_description'), isFalse);
    expect(b['name_ar'], 'سوني');

    await t.pumpWidget(env.wrap(const CashiersScreen()));
    await t.pumpAndSettle();
    await t.tap(find.text('سارة'));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('cashier_save')));
    expect(env.server.bodyOf(env.server.calls('POST', '$base/cashiers').single)['admin_id'], 9);
  });

  testWidgets('الأجهزة المستعملة: القائمة + إضافة جهاز بسيريال ممسوح وصورة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    usedScanner = (_) async => '356789012345678';
    mediaDevicePicker = (_) async => [
      (Uint8List.fromList([1, 2]), 'p.jpg'),
    ];
    MediaPrefs.lastFolder = null;
    addTearDown(() {
      usedScanner = null;
      mediaDevicePicker = null;
    });
    env.server
      ..on(
        'GET',
        '$base/used',
        (_) => {
          'devices': [
            {
              'id': 4,
              'variant_id': 40,
              'name': 'آيفون 13',
              'ram': '4GB',
              'serials': ['A1'],
              'available': ['A1'],
              'sold': [],
              'price': 150.0,
              'cost': 120.0,
              'stock': 1,
              'date': '2026-12-13',
            },
          ],
          'summary': {'count': 1, 'sell': 150.0, 'capital': 120.0},
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/media',
        (_) => {
          'folders': [],
          'files': [],
          'all_folders': [
            {'id': 7, 'parent_id': null, 'name': 'مستعمل'},
          ],
        },
      )
      ..on(
        'POST',
        '/api/mobile/admin/media',
        (_) => {
          'file': {'id': 77},
        },
      )
      ..on(
        'POST',
        '$base/used',
        (_) => {
          'message': 'تمت إضافة الجهاز.',
          'device': {'id': 5},
        },
      );
    await t.pumpWidget(env.wrap(const UsedDevicesScreen()));
    await t.pumpAndSettle();
    expect(find.text('آيفون 13'), findsOneWidget);
    expect(find.text('A1'), findsOneWidget);
    await t.tap(find.byKey(const Key('used_add')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('used_image')));
    await t.pumpAndSettle();
    // تصوير / من الصور / من مكتبة الصور
    expect(find.byKey(const Key('img_library')), findsOneWidget);
    await t.tap(find.text('تصوير الجهاز'));
    await t.pumpAndSettle();
    // المجلدات كشبكة ← الدخول لمجلد «مستعمل» ← ارفع هنا
    expect(find.byKey(const Key('folder_grid')), findsOneWidget);
    await tap(t, find.byKey(const Key('folder_7')));
    await tap(t, find.byKey(const Key('folder_pick')));
    expect(env.server.calls('POST', '/api/mobile/admin/media').single.body, contains('name="folder_id"\r\n\r\n7'));
    await t.enterText(find.byKey(const Key('used_name')), 'سامسونج S22');
    await t.enterText(find.byKey(const Key('used_cost')), '٩٠');
    await t.enterText(find.byKey(const Key('used_price')), '120');
    await tap(t, find.byKey(const Key('used_scan')));
    await tap(t, find.byKey(const Key('used_save')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/used').single);
    expect(b, {'name': 'سامسونج S22', 'ram': '', 'cost': 90.0, 'price': 120.0, 'qty': 1, 'serials': '356789012345678', 'media_id': 77, 'warranty': false});
    expect(find.byKey(const Key('used_add')), findsOneWidget);
  });

  testWidgets('المنتجات: فلتر «فيها تكلفة» مع الملخص والتكلفة تحت السعر', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/products',
      (req) => {
        'products': [
          {'id': 1, 'name': 'سماعة', 'price': 10, 'cost': 6, 'stock': 3, 'low_stock': 1, 'is_visible': true},
        ],
        'page': 1,
        'pages': 1,
        'total': 1,
        'sees_cost': true,
        'cost_summary': req.url.queryParameters['filter'] == 'has_cost' ? {'units': 3, 'cost_value': 18, 'retail_value': 30} : null,
        'capital': {'value': 1234.5, 'units': 40, 'missing_cost': 2},
      },
    );
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('التكلفة 6.000'), findsOneWidget);
    expect(t.widget<FilterChips>(find.byKey(const Key('product_filter'))).options.any((o) => o.$1 == 'has_cost' && o.$2 == 'فيها تكلفة'), isTrue);
    t.widget<FilterChips>(find.byKey(const Key('product_filter'))).onChanged('has_cost');
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['filter'], 'has_cost');
    expect(find.byKey(const Key('cost_summary')), findsOneWidget);
    // رأس مال كل المنتجات + رابط «بدون تكلفة»
    expect(find.textContaining('رأس المال 1,234.500'), findsOneWidget);
    await t.tap(find.byKey(const Key('capital_missing')));
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['filter'], 'no_cost');
  });

  testWidgets('طلب المتجر: بطاقة أجرة التوصيل وتعديلها', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/orders/5',
        (_) => {
          'order': {
            'id': 5,
            'number': '123456',
            'status': 'new',
            'total': 12,
            'items': [],
            'address': {},
            'history': [],
            'delivery_cost': {'value': 3.0, 'fee': 2.0, 'net': -1.0, 'default': 3.0},
          },
        },
      )
      ..on(
        'PUT',
        '/api/mobile/admin/orders/5/delivery-cost',
        (_) => {
          'message': 'تم حفظ أجرة التوصيل.',
          'delivery_cost': {'value': 1.5, 'fee': 2.0, 'net': 0.5},
        },
      );
    await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 5)));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('delivery_cost_card')));
    expect(find.text('صافي التوصيل'), findsOneWidget);
    await tap(t, find.byKey(const Key('dcost_edit')));
    await t.enterText(find.byType(TextField).last, '1.5');
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/orders/5/delivery-cost').single)['delivery_cost'], 1.5);
    expect(find.textContaining('0.500'), findsOneWidget);
  });
  testWidgets('صور المنتج: اختيار مجلد أو إنشاء جديد ← رفع الصور ← تُحفظ مع المنتج', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    MediaPrefs.lastFolder = null;
    mediaDevicePicker = (src) async => [
      (Uint8List.fromList([1, 2, 3]), 'a.jpg'),
      (Uint8List.fromList([4, 5]), 'b.jpg'),
    ];
    addTearDown(() => mediaDevicePicker = null);
    var n = 100;
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'GET',
        '/api/mobile/admin/media',
        (_) => {
          'folders': [],
          'files': [],
          'all_folders': [
            {'id': 3, 'parent_id': null, 'name': 'سماعات'},
            {'id': 4, 'parent_id': 3, 'name': 'سوني'},
          ],
        },
      )
      ..on(
        'POST',
        '/api/mobile/admin/media/folders',
        (_) => {
          'folder': {'id': 9, 'name': 'شواحن'},
        },
      )
      ..on('POST', '/api/mobile/admin/media', (_) {
        n++;
        return {
          'file': {'id': n, 'url': '/storage/media/$n.jpg', 'thumb': '/storage/media/t$n.jpg', 'alt': 'شاحن'},
        };
      })
      ..on(
        'POST',
        '/api/mobile/admin/products',
        (_) => {
          'message': 'تم',
          'product': {'id': 1},
        },
      );
    await t.pumpWidget(env.wrap(const ProductEditScreen()));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'شاحن');
    await tap(t, find.byKey(const Key('img_add')));
    await tap(t, find.byKey(const Key('img_gallery')));
    // تصفّح: المجلد الفرعي لا يظهر إلا بعد الدخول لأبيه، والمجلد الجديد يُنشأ داخل المجلد الحالي
    expect(find.byKey(const Key('folder_3')), findsOneWidget);
    expect(find.byKey(const Key('folder_4')), findsNothing);
    await tap(t, find.byKey(const Key('folder_3')));
    await tap(t, find.byKey(const Key('folder_4')));
    expect(find.text('ارفع هنا: سوني'), findsOneWidget);
    await tap(t, find.byKey(const Key('folder_new')));
    await t.enterText(find.byType(TextField).last, 'شواحن');
    await t.tap(find.text('حفظ').last);
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/media/folders').single), {'name': 'شواحن', 'parent_id': 4});
    expect(find.text('ارفع هنا: شواحن'), findsOneWidget);
    await tap(t, find.byKey(const Key('folder_pick')));
    final ups = env.server.calls('POST', '/api/mobile/admin/media');
    expect(ups, hasLength(2));
    expect(ups.first.body, contains('name="folder_id"\r\n\r\n9'));
    expect(utf8.decode(ups.first.bodyBytes), allOf(contains('name="alt"'), contains('\r\n\r\nشاحن\r\n')));
    expect(find.text('صور المنتج (2)'), findsOneWidget);
    expect(find.text('الرئيسية'), findsOneWidget);
    expect(MediaPrefs.lastFolder, 9);
    // الثانية تصبح الرئيسية
    await tap(t, find.byKey(const Key('img_1')));
    await tap(t, find.byKey(const Key('img_main')));
    await t.enterText(find.byType(TextFormField).at(3), '5');
    await tap(t, find.text('حفظ').last);
    final body = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products').single);
    expect(body['images'], [
      {'url': '/storage/media/102.jpg', 'media_id': 102, 'alt': 'شاحن'},
      {'url': '/storage/media/101.jpg', 'media_id': 101, 'alt': 'شاحن'},
    ]);
  });
  testWidgets('المنتجات: المخفي من قائمة اللوحة يرجع للقائمة تلقائياً (عدا المستعمل)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'GET',
        '/api/mobile/admin/products',
        (r) => r.url.queryParameters['filter'] == 'hidden_dash'
            ? {
                'products': [
                  {'id': 5, 'name': 'سماعة', 'in_dashboard': false},
                  {'id': 6, 'name': 'آيفون مستعمل', 'in_dashboard': false},
                ],
                'page': 1,
                'pages': 1,
                'total': 2,
              }
            : {'products': [], 'page': 1, 'pages': 1, 'total': 0},
      )
      ..on(
        'GET',
        '$base/used',
        (_) => {
          'devices': [
            {'id': 6},
          ],
        },
      )
      ..on('POST', '$base/products/5/flags', (_) => {'message': 'تم الحفظ.'});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('POST', '$base/products/5/flags').single), {'in_dashboard': true});
    expect(env.server.calls('POST', '$base/products/6/flags'), isEmpty);
    // زر العلامات ظاهر دائماً
    expect(find.byKey(const Key('brand_filter')), findsOneWidget);
  });

  testWidgets('المنتجات: فلتر العلامة التجارية (سريع + قائمة بالبحث)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/brands',
        (_) => {
          'brands': [
            {'id': 1, 'name': 'Sony', 'name_ar': 'سوني', 'products': 3},
            {'id': 2, 'name': 'Anker', 'name_ar': '', 'products': 7},
            {'id': 3, 'name': 'Empty', 'name_ar': 'فارغة', 'products': 0},
          ],
        },
      )
      ..on('GET', '/api/mobile/admin/products', (_) => {'products': [], 'page': 1, 'pages': 1, 'total': 0});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    // الأكثر منتجات أولاً، والعلامة بدون منتجات لا تظهر
    expect(find.byKey(const Key('brand_3')), findsNothing);
    expect(t.getTopLeft(find.byKey(const Key('brand_2'))).dx, greaterThan(t.getTopLeft(find.byKey(const Key('brand_1'))).dx)); // RTL
    await tap(t, find.byKey(const Key('brand_1')));
    expect(env.server.calls('GET', '/api/mobile/admin/products').last.url.queryParameters['brand'], '1');
    await tap(t, find.byKey(const Key('brand_1'))); // ضغطة ثانية = إلغاء
    expect(env.server.calls('GET', '/api/mobile/admin/products').last.url.queryParameters.containsKey('brand'), isFalse);
    await tap(t, find.byKey(const Key('brand_filter')));
    await t.enterText(find.byKey(const Key('brand_search')), 'ank');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('brand_pick_1')), findsNothing);
    await tap(t, find.byKey(const Key('brand_pick_2')));
    expect(env.server.calls('GET', '/api/mobile/admin/products').last.url.queryParameters['brand'], '2');
  });
  testWidgets('رأس المال حسب المنتج: الكمية × سعر الشراء + المجموع النهائي مع المستعمل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/reports/capital-products',
      (_) => {
        'items': [
          {'id': 1, 'name': 'سماعة', 'qty': 4, 'cost': 2.5, 'capital': 10.0, 'used': false},
          {'id': 2, 'name': 'آيفون 13', 'qty': 1, 'cost': 120.0, 'capital': 120.0, 'used': true, 'ram': '128GB'},
          {'id': 3, 'name': 'كيبل', 'qty': 3, 'cost': null, 'capital': 0.0, 'used': false},
        ],
        'total': 130.0,
        'units': 8,
        'used_total': 120.0,
        'missing_cost': 1,
      },
    );
    await t.pumpWidget(env.wrap(const Scaffold(body: CapitalProducts())));
    await t.pumpAndSettle();
    expect(find.text('سعر الشراء'), findsWidgets);
    expect(find.descendant(of: find.byKey(const Key('cp_total')), matching: find.text('130.000 د.ك')), findsOneWidget);
    expect(find.text('128GB'), findsOneWidget);
    expect(find.textContaining('بدون سعر شراء'), findsOneWidget);
    await tap(t, find.descendant(of: find.byKey(const Key('cp_kind')), matching: find.text('الأجهزة المستعملة')));
    expect(find.text('مجموع رأس مال المستعمل'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('cp_total')), matching: find.text('120.000 د.ك')), findsOneWidget);
    expect(find.text('سماعة'), findsNothing);
    await tap(t, find.descendant(of: find.byKey(const Key('cp_kind')), matching: find.text('المنتجات')));
    expect(find.descendant(of: find.byKey(const Key('cp_total')), matching: find.text('10.000 د.ك')), findsOneWidget);
  });
  testWidgets('المنتجات: زر الباركود في البحث يفتح الكاميرا ويبحث بالرمز', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    productSkuScanner = (_) async => '6291234567890';
    addTearDown(() => productSkuScanner = null);
    env.server
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on('GET', '/api/mobile/admin/products', (_) => {'products': [], 'page': 1, 'pages': 1, 'total': 0});
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('search_scan')));
    expect(env.server.calls('GET', '/api/mobile/admin/products').last.url.queryParameters['q'], '6291234567890');
    expect(find.text('6291234567890'), findsOneWidget);
    expect(find.byKey(const Key('search_scan')), findsNothing); // صار زر المسح ✕
  });
  testWidgets('مكتبة الصور: صورة الجهاز المستعمل من مجلد معيّن، وتغيير صورة المنتج من المكتبة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    MediaPrefs.lastFolder = null;
    env.server
      ..on('GET', '/api/mobile/admin/media', (r) {
        final f = r.url.queryParameters['folder'];
        return f == '3'
            ? {
                'breadcrumbs': [
                  {'id': 3, 'name': 'سماعات'},
                ],
                'folders': [],
                'files': [
                  {'id': 31, 'url': '/m/31.jpg', 'thumb': '/m/t31.jpg', 'alt': 'سماعة'},
                  {'id': 32, 'url': '/m/32.jpg', 'thumb': '/m/t32.jpg'},
                ],
              }
            : {
                'breadcrumbs': [],
                'folders': [
                  {'id': 3, 'name': 'سماعات', 'files': 2, 'folders': 0},
                ],
                'files': [],
              };
      })
      ..on(
        'POST',
        '$base/used',
        (_) => {
          'message': 'تم',
          'device': {'id': 5},
        },
      )
      ..on('GET', '$base/used', (_) => {'devices': [], 'summary': {}});
    await t.pumpWidget(
      env.wrap(
        Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(c, MaterialPageRoute<void>(builder: (_) => const UsedDeviceEditor())),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('open'));
    await tap(t, find.byKey(const Key('used_image')));
    await tap(t, find.byKey(const Key('img_library')));
    // المجلدات شبكة ← الدخول للمجلد ← ضغطة على الصورة تختارها مباشرة
    await tap(t, find.byKey(const Key('mf_3')));
    expect(find.byKey(const Key('media_upload_here')), findsOneWidget);
    await tap(t, find.byKey(const Key('mi_32')));
    await t.enterText(find.byKey(const Key('used_name')), 'آيفون');
    await t.enterText(find.byKey(const Key('used_cost')), '90');
    await t.enterText(find.byKey(const Key('used_price')), '120');
    await tap(t, find.byKey(const Key('used_save')));
    expect(env.server.bodyOf(env.server.calls('POST', '$base/used').single)['media_id'], 32);
    expect(MediaPrefs.lastFolder, 3);

    // صورة المنتج: «تغيير الصورة» من المكتبة (المجلد الأخير يفتح مباشرة)
    env.server
      ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
      ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
      ..on(
        'POST',
        '/api/mobile/admin/products/9',
        (_) => {
          'message': 'تم',
          'product': {'id': 9},
        },
      );
    await t.pumpWidget(
      env.wrap(
        const ProductEditScreen(
          product: {
            'id': 9,
            'name_ar': 'سماعة',
            'price': 10,
            'stock_qty': 1,
            'images': [
              {'url': '/m/old.jpg', 'media_id': 5, 'alt': 'قديمة'},
            ],
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('img_0')));
    await tap(t, find.byKey(const Key('img_replace')));
    await tap(t, find.byKey(const Key('img_library')));
    await tap(t, find.byKey(const Key('mi_31')));
    await tap(t, find.text('حفظ').last);
    expect(env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/9').single)['images'], [
      {'url': '/m/31.jpg', 'media_id': 31, 'alt': 'سماعة'},
    ]);
  });

  testWidgets('المستعمل: الضمان بالأشهر + البحث بالـ IMEI يظهر المباع وفاتورته', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/used', (r) {
        final q = r.url.queryParameters['q'] ?? '';
        return {
          'devices': [
            {
              'id': 4,
              'name': 'آيفون 13',
              'serials': ['A1', '3567'],
              'available': ['A1'],
              'sold': ['3567'],
              'sold_in': {
                '3567': {'id': 12, 'number': 'S-12'},
              },
              if (q.isNotEmpty) 'match': ['3567'],
              'warranty_months': 6,
              'price': 150.0,
              'cost': 120.0,
              'stock': 1,
            },
          ],
          'summary': {'count': 1},
        };
      })
      ..on('GET', '$base/sales/12', (_) => {'sale': sale()})
      ..on('POST', '$base/used', (_) => {'message': 'تم'});
    await t.pumpWidget(env.wrap(const UsedDevicesScreen()));
    await t.pumpAndSettle();
    expect(find.text('🛡️ ضمان 6 أشهر'), findsOneWidget);
    await t.enterText(find.byKey(const Key('used_search')), '3567');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['q'], '3567');
    expect(find.byKey(const Key('used_match_3567')), findsOneWidget);
    expect(find.text('مباع ← فاتورة #S-12'), findsOneWidget);
    await tap(t, find.byKey(const Key('used_sale_3567')).last);
    expect(env.server.calls('GET', '$base/sales/12'), isNotEmpty);
    Navigator.of(t.element(find.byType(SaleDetailScreen))).pop();
    await t.pumpAndSettle();
    // إضافة جهاز بضمان 12 شهر
    await tap(t, find.byKey(const Key('used_add')));
    await t.enterText(find.byKey(const Key('used_name')), 'بكسل 8');
    await t.enterText(find.byKey(const Key('used_price')), '80');
    await tap(t, find.byKey(const Key('used_warranty')));
    await tap(t, find.byKey(const Key('used_wm_12')));
    await tap(t, find.byKey(const Key('used_save')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/used').single);
    expect(b['warranty'], true);
    expect(b['warranty_months'], 12);
    expect(warrantyText(1), 'شهر');
    expect(warrantyText(24), 'سنتين');
  });

  testWidgets('فاتورة شراء: IMEI لكل منتج يُحفظ مع الفاتورة، وحالة كل سيريال في التفاصيل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '$base/suppliers', (_) => {'suppliers': []})
      ..on(
        'GET',
        '$base/sell/products',
        (_) => {
          'products': [product(1, cost: 5)],
          'total': 1,
          'page': 1,
          'pages': 1,
        },
      )
      ..on(
        'POST',
        '$base/purchases',
        (_) => {
          'message': 'تم',
          'purchase': {'id': 3},
        },
      )
      ..on(
        'GET',
        '$base/purchases/3',
        (_) => {
          'purchase': {
            'id': 3,
            'number': 'PO-3',
            'status': 'received',
            'total': 10,
            'items': [
              {
                'name': 'منتج 1',
                'qty': 2,
                'unit_cost': 5,
                'serials': ['111', '222', '333'],
                'serial_sales': {
                  '111': {'id': 12, 'number': 'S-12'},
                  '333': {'order': true, 'id': 40, 'number': '1040'},
                },
              },
            ],
          },
        },
      );
    await t.pumpWidget(env.wrap(const PurchaseEditor()));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pu_search')), 'منتج');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pu_res_1')));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('pl_imei_1')));
    await t.enterText(find.byKey(const Key('imei_field')), '111\n222');
    await t.pumpAndSettle();
    // الكمية 1 والأرقام 2 ← الحفظ معطّل
    expect(t.widget<FilledButton>(find.byKey(const Key('imei_save'))).onPressed, isNull);
    await t.enterText(find.byKey(const Key('imei_field')), '111');
    await t.pumpAndSettle();
    skuScanner = (_) async => '222';
    addTearDown(() => skuScanner = null);
    await t.tap(find.byKey(const Key('imei_scan')));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.byKey(const Key('imei_save'))).onPressed, isNull);
    await tap(t, find.text('إلغاء'));
    await tap(t, find.byKey(const Key('pl_plus_1')));
    await tap(t, find.byKey(const Key('pl_imei_1')));
    await t.enterText(find.byKey(const Key('imei_field')), '111\n٢٢٢');
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('imei_save')));
    expect(find.text('IMEI 2/2'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('pu_save_receive')), 300, scrollable: find.byType(Scrollable).first);
    await tap(t, find.byKey(const Key('pu_save_receive')));
    final b = env.server.bodyOf(env.server.calls('POST', '$base/purchases').single);
    expect((b['items'] as List).single['serials'], ['111', '222']);
    // التفاصيل: 111 مباع ← فاتورة، 222 في المخزون
    await t.pumpWidget(env.wrap(const PurchaseScreen(id: 3)));
    await t.pumpAndSettle();
    expect(find.text('مباع ← فاتورة #S-12'), findsOneWidget);
    expect(find.byKey(const Key('pu_sn_222')), findsOneWidget);
    expect(find.text('في المخزون'), findsOneWidget);
    // مباع في طلب أونلاين ← يفتح الطلب
    expect(find.text('مباع ← طلب #1040'), findsOneWidget);
    await tap(t, find.byKey(const Key('pu_sn_333')));
    expect(find.byType(OrderDetailScreen), findsOneWidget);
  });

  testWidgets('البحث بالـ IMEI في المبيعات والمشتريات يظهر السطر المطابق', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/sales',
        (r) => {
          'sales': [
            {
              'id': 7,
              'number': 'S-7',
              'total': 100,
              'due': 0,
              if ((r.url.queryParameters['q'] ?? '').isNotEmpty)
                'hits': [
                  {'serial': '3567', 'name': 'آيفون 13'},
                ],
            },
          ],
          'page': 1,
          'pages': 1,
        },
      )
      ..on(
        'GET',
        '$base/purchases',
        (r) => {
          'purchases': [
            {
              'id': 3,
              'number': 'PO-3',
              'status': 'received',
              'units': 2,
              'total': 10,
              'hits': [
                {'serial': '3567', 'name': 'آيفون 13'},
                {'name': 'شاحن', 'qty': 2},
              ],
            },
          ],
          'page': 1,
          'pages': 1,
        },
      );
    await t.pumpWidget(env.wrap(const SalesScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('IMEI 3567'), findsNothing);
    await t.enterText(find.byType(TextField).first, '3567');
    await t.pump(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    expect(env.server.requests.last.url.queryParameters['q'], '3567');
    expect(find.text('🔎 IMEI 3567 — آيفون 13'), findsOneWidget);
    await t.pumpWidget(env.wrap(const PurchasesScreen()));
    await t.pumpAndSettle();
    expect(find.text('🔎 IMEI 3567 — آيفون 13'), findsOneWidget);
    expect(find.text('🔎 شاحن × 2'), findsOneWidget);
  });

  testWidgets('المنتجات: فلتر «بدون وصف بحث» (seo=no_desc) والشارة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/products',
      (r) => {
        'products': [
          {'id': 1, 'name': 'سماعة', 'price': 10, 'stock': 3, 'low_stock': 1, 'is_visible': true, 'no_desc': true},
          {'id': 2, 'name': 'شاحن', 'price': 5, 'stock': 3, 'low_stock': 1, 'is_visible': true, 'no_desc': false},
        ],
        'page': 1,
        'pages': 1,
        'total': 2,
      },
    );
    await t.pumpWidget(env.wrap(const ProductsScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('no_desc_1')), findsOneWidget);
    expect(find.byKey(const Key('no_desc_2')), findsNothing);
    t.widget<FilterChips>(find.byKey(const Key('product_filter'))).onChanged('no_desc');
    await t.pumpAndSettle();
    final q = env.server.calls('GET', '/api/mobile/admin/products').last.url.queryParameters;
    expect(q['seo'], 'no_desc');
    expect(q['filter'], isNull);
  });

  testWidgets('طلب المتجر: IMEI لكل منتج (كتابة + مسح) والضمان من/إلى', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    imeiScanner = (_) async => '999';
    addTearDown(() => imeiScanner = null);
    Map<String, dynamic> order(List<String> sn) => {
      'id': 5,
      'number': '1005',
      'status': 'processing',
      'total': 300,
      'address': {},
      'history': [],
      'items': [
        {'id': 51, 'name': 'آيفون 15', 'qty': 2, 'price': 150, 'total': 300, 'serials': sn, 'warranty_months': 12, 'warranty_start': '2026-12-14', 'warranty_until': '2027-12-14'},
      ],
      'edit_items': [
        {'id': 51, 'name': 'آيفون 15', 'qty': 2, 'price': 150, 'total': 300},
      ],
    };
    env.server
      ..on('GET', '/api/mobile/admin/orders/5', (_) => {'order': order([])})
      ..on('PUT', '/api/mobile/admin/orders/5/serials', (r) {
        final it = (env.server.bodyOf(r)['items'] as List).single as Map;
        return {'order': order((it['serials'] as List).cast<String>()), 'message': 'تم حفظ أرقام IMEI / السيريال.'};
      });
    await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 5)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('+ IMEI'), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    expect(find.text('🛡️ ضمان سنة · 2026-12-14 ← 2027-12-14'), findsOneWidget);
    expect(find.text('+ IMEI'), findsOneWidget);
    await tap(t, find.byKey(const Key('oi_imei_51')));
    await t.enterText(find.byKey(const Key('imei_field')), '111');
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('imei_scan')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('imei_scan')));
    await t.pumpAndSettle();
    expect(find.text('الرقم موجود مسبقاً.'), findsOneWidget);
    await t.tap(find.byKey(const Key('imei_save')));
    await t.pumpAndSettle();
    expect(env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/orders/5/serials').single), {
      'items': [
        {
          'id': 51,
          'serials': ['111', '999'],
        },
      ],
    });
    expect(find.text('IMEI 111'), findsOneWidget);
    expect(find.text('IMEI 999'), findsOneWidget);
    expect(find.text('تعديل IMEI'), findsOneWidget);
  });

  testWidgets('تعديل المنتج: مدة الضمان بالأشهر', (t) async {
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
    await t.pumpWidget(
      env.wrap(
        Builder(
          builder: (c) => TextButton(
            onPressed: () =>
                Navigator.of(c)
                    .push(MaterialPageRoute<void>(builder: (_) => const ProductEditScreen(product: {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'stock_qty': 3, 'warranty_months': 3, 'images': []}))),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('pe_warranty')));
    expect(find.widgetWithText(TextFormField, '3'), findsWidgets);
    await t.enterText(find.byKey(const Key('pe_warranty')), '٦');
    await tap(t, find.text('حفظ').last);
    final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').single);
    expect(b['warranty_months'], '6');
  });

  testWidgets('طلب محذوف (إشعار قديم): رسالة «هذا الطلب انحذف» بدل الخطأ', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '/api/mobile/admin/orders/7', (_) => err(404, {'message': 'الطلب غير موجود.'}));
    await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 7)));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('order_gone')), findsOneWidget);
    expect(find.text('هذا الطلب انحذف'), findsOneWidget);
    expect(find.byKey(const Key('change_status')), findsNothing);
  });

  test('التاريخ بدون وقت (الكفالة من/إلى) يظهر بدل «—»', () {
    expect(Fmt.date('2026-12-14', ar: false, time: false), '2026/12/14');
    expect(Fmt.date('2027-12-14', ar: false, time: false), '2027/12/14');
    expect(Fmt.date(null), '—');
  });

  test('تقريب الإجمالي مثل الخادم (PosConfig::round)', () {
    expect(posRound(12.345, const {}), 12.345);
    expect(posRound(12.345, const {'step': 'none', 'mode': 'nearest'}), 12.345);
    expect(posRound(12.345, const {'step': '0.1', 'mode': 'nearest'}), 12.3);
    expect(posRound(12.36, const {'step': '0.1', 'mode': 'nearest'}), 12.4);
    expect(posRound(12.39, const {'step': '0.1', 'mode': 'down'}), 12.3);
    expect(posRound(12.75, const {'step': '0.5', 'mode': 'nearest'}), 13.0);
    expect(posRound(12.3, const {'step': 1, 'mode': 'down'}), 12.0);
  });

  testWidgets('شاشة البيع: IMEI الممسوح يُقرأ من الكائن {serial} + التقريب في الإجمالي', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    sellScanner = (_) async => '3567';
    addTearDown(() => sellScanner = null);
    env.server
      ..on('GET', '$base/sell/boot', (_) {
        final b = sellBoot();
        b['settings'] = {
          ...(b['settings'] as Map),
          'rounding': {'step': '0.1', 'mode': 'nearest'},
        };
        return b;
      })
      ..on('GET', '$base/sell/products', (_) => {'products': [], 'total': 0, 'page': 1, 'pages': 1})
      ..on(
        'GET',
        '$base/sell/lookup',
        (_) => {
          'product': {
            ...product(2, price: 1.26, serial: true),
            'serial': {'id': 5, 'serial': '3567', 'status': 'in_stock'},
          },
        },
      );
    await t.pumpWidget(env.wrap(const SellScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('sell_scan')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('open_cart')));
    await t.pumpAndSettle();
    expect(find.text('IMEI/سيريال: 1/1'), findsOneWidget);
    expect(find.textContaining('{id'), findsNothing);
    expect(find.text('التقريب'), findsOneWidget);
    expect(find.textContaining('1.300'), findsWidgets);
  });
}
