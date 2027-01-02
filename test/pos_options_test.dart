import 'dart:convert';

import 'package:control_app_admin/core/theme.dart';
import 'package:control_app_admin/screens/pos/option_picker.dart';
import 'package:control_app_admin/screens/pos/pos_core.dart';
import 'package:control_app_admin/screens/pos/sell_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

const _base = '/api/mobile/admin/systempos';

Map<String, dynamic> _v(int id, String key, String name, int stock, {double price = 9.9, bool ext = false}) => {
  'key': key,
  'variant_id': id,
  'product_id': 7,
  'name': 'مسكة جوال مغناطيسية مع ستاند',
  'variant': name,
  'price': price,
  'stock': stock,
  'low_stock': 2,
  'is_service': false,
  'image': null,
  'track_serial': false,
  if (ext) 'is_external': true,
};

Map<String, dynamic> _group(List<Map<String, dynamic>> groups, List<Map<String, dynamic>> vs, {bool from = false}) => {
  ...vs.first,
  'variant_id': null,
  'variant': null,
  'from': from,
  'price': vs.map((v) => v['price'] as double).reduce((a, b) => a < b ? a : b),
  'stock': vs.fold<int>(0, (a, v) => a + (v['stock'] as int)),
  'options': {'groups': groups, 'variants': vs, 'match': null},
}..remove('key');

const _colors = {
  'name': 'اللون',
  'type': 'c',
  'vals': [
    {'id': 'v1', 't': 'أزرق', 'c': '#2459a8'},
    {'id': 'v2', 't': 'برتقالي', 'c': '#f2661f'},
    {'id': 'v3', 't': 'أسود', 'c': '#17181a'},
    {'id': 'v4', 't': 'أبيض', 'c': '#f4f4f2'},
    {'id': 'v5', 't': 'برغندي', 'c': '#6b1f2e'},
  ],
};

Map<String, dynamic> gripProduct() => _group([_colors], [_v(71, 'v1', 'أزرق', 4), _v(72, 'v2', 'برتقالي', 0), _v(73, 'v3', 'أسود', 1), _v(74, 'v4', 'أبيض', 6), _v(75, 'v5', 'برغندي', 3)]);

Map<String, dynamic> phoneProduct() => _group(
  [
    {
      'name': 'اللون',
      'type': 'c',
      'vals': [
        {'id': 'v1', 't': 'أسود', 'c': '#17181a'},
        {'id': 'v2', 't': 'فضي', 'c': '#c5c9ce'},
      ],
    },
    {
      'name': 'الرام',
      'type': 't',
      'vals': [
        {'id': 'v8', 't': '16 رام'},
      ],
    },
    {
      'name': 'السعة',
      'type': 't',
      'vals': [
        {'id': 'v10', 't': '256 جيجا'},
        {'id': 'v11', 't': '512 جيجا'},
      ],
    },
  ],
  [
    _v(81, 'v1-v8-v10', 'أسود / 16 رام / 256 جيجا', 2, price: 300),
    _v(82, 'v1-v8-v11', 'أسود / 16 رام / 512 جيجا', 0, price: 350),
    _v(83, 'v2-v8-v10', 'فضي / 16 رام / 256 جيجا', 0, price: 300),
    _v(84, 'v2-v8-v11', 'فضي / 16 رام / 512 جيجا', 3, price: 355),
  ],
  from: true,
);

void main() {
  setUp(() {
    Pos.cashier = null;
    Pos.role = null;
  });

  Future<TestEnv> open(WidgetTester t, List<Map<String, dynamic>> products, {Size size = const Size(390, 844), bool images = true, double scale = 1}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final env = TestEnv();
    env.server
      ..on(
        'GET',
        '$_base/sell/boot',
        (_) => {
          'settings': {'show_images': images},
          'held': 0,
          'supervisor': true,
          'categories': [],
          'brands': [],
        },
      )
      ..on('GET', '$_base/sell/products', (_) => {'products': products, 'total': products.length, 'page': 1, 'pages': 1});
    await t.pumpWidget(
      env.wrap(
        Theme(
          data: AppTheme.build(Brightness.light),
          child: Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const SellScreen())),
        ),
      ),
    );
    await t.pumpAndSettle();
    return env;
  }

  Future<void> tap(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key(key)), warnIfMissed: false);
    await t.pumpAndSettle();
  }

  Cart cart(WidgetTester t) {
    t.widget<FilledButton>(find.byKey(const Key('open_cart'))).onPressed!();
    return (t.state(find.byType(SellScreen)) as dynamic).cart as Cart;
  }

  testWidgets('منتج بألوان: بطاقة واحدة، واللون المختار هو الذي يدخل الفاتورة', (t) async {
    final env = await open(t, [gripProduct(), _v(5, '', '', 3)]);
    expect(env.server.calls('GET', '$_base/sell/products').single.url.queryParameters['group'], '1');
    expect(find.text('مسكة جوال مغناطيسية مع ستاند'), findsNWidgets(2));
    expect(find.text('+1'), findsOneWidget);
    await tap(t, 'sg_7');
    expect(find.text('اختر اللون'), findsOneWidget);
    expect(find.text('المتوفر 4'), findsOneWidget);
    // النافد لا يُختار والنافذة تبقى
    await tap(t, 'so_0_v2');
    expect(find.text('اختر اللون'), findsOneWidget);
    expect(find.text('نفد'), findsOneWidget);
    await tap(t, 'so_0_v3');
    expect(find.text('اختر اللون'), findsNothing);
    final c = cart(t);
    expect([c.lines.single.variantId, c.lines.single.name], [73, 'مسكة جوال مغناطيسية مع ستاند — أسود']);
    expect(c.payload()['items'], [
      {'variant_id': 73, 'qty': 1, 'discount': 0.0},
    ]);
  });

  testWidgets('إغلاق النافذة بدون اختيار لا يضيف شيئاً، والعادي يدخل بضغطة', (t) async {
    await open(t, [gripProduct(), _v(5, '', '', 3)]);
    await tap(t, 'sg_7');
    await t.tapAt(const Offset(200, 20));
    await t.pumpAndSettle();
    expect(find.text('الفاتورة فارغة'), findsOneWidget);
    await tap(t, 'sp_5');
    expect(find.text('1 قطعة'), findsOneWidget);
  });

  testWidgets('لون ورام وسعة: القيمة الوحيدة محددة، والنافد مع الاختيار يتعطل، وآخر اختيار يضيف', (t) async {
    await open(t, [phoneProduct()]);
    expect(find.textContaining('من 300.000'), findsOneWidget);
    await tap(t, 'sg_7');
    await tap(t, 'so_0_v2');
    expect(find.text('اختر الخيارات'), findsOneWidget);
    // فضي 256 نافد لكن الأسود متوفر: ليس «نفد»، والضغط يلغي الفضي ولا يضيف شيئاً
    expect(find.text('غير متوفر مع اختيارك'), findsOneWidget);
    expect(find.text('نفد'), findsNothing);
    await tap(t, 'so_2_v10');
    expect(find.text('اختر الخيارات'), findsOneWidget);
    await tap(t, 'so_2_v10'); // ضغطة ثانية تلغي الاختيار
    await tap(t, 'so_2_v10');
    expect(find.text('اختر الخيارات'), findsOneWidget);
    await tap(t, 'so_0_v1');
    expect(find.text('اختر الخيارات'), findsNothing);
    final c = cart(t);
    expect([c.lines.single.variantId, c.total], [81, 300.0]);
  });

  testWidgets('قارئ البلوتوث: خانة البحث ترجع بعد اختيار الخيار', (t) async {
    await open(t, [gripProduct()]);
    final f = t.widget<TextField>(find.byKey(const Key('sell_search'))).focusNode!..requestFocus();
    await t.pump();
    await tap(t, 'sg_7');
    await tap(t, 'so_0_v1');
    expect(f.hasFocus, isTrue);
  });

  testWidgets('خارجي: متوفر وغير متوفر بدون كميات', (t) async {
    await open(t, [
      _group([_colors], [_v(71, 'v1', 'أزرق', 9999, ext: true), _v(72, 'v2', 'برتقالي', 0, ext: true)]),
    ]);
    await tap(t, 'sg_7');
    expect(find.textContaining('9999'), findsNothing);
    expect(find.text('غير متوفر'), findsWidgets);
  });

  testWidgets('متجر لم يُحدَّث (بدون options): القائمة كما كانت', (t) async {
    await open(t, [_v(71, 'v1', 'أزرق', 4), _v(73, 'v3', 'أسود', 1)]);
    expect(find.byType(SellOptionDots), findsNothing);
    await tap(t, 'sp_73');
    expect(cart(t).lines.single.variantId, 73);
  });

  testWidgets('كل المقاسات والخطوط بدون فائض', (t) async {
    // الخط الحقيقي: خط الاختبار مربعات أعرض من الحروف
    await t.runAsync(() async {
      for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List) {
        final l = FontLoader(f['family'] as String);
        for (final x in f['fonts'] as List) {
          l.addFont(rootBundle.load(x['asset'] as String));
        }
        await l.load();
      }
    });
    for (final size in const [Size(320, 568), Size(390, 844), Size(844, 390), Size(820, 1180)]) {
      for (final images in [true, false]) {
        for (final scale in [1.0, 1.3]) {
          await open(t, [gripProduct(), phoneProduct()..['product_id'] = 8], size: size, images: images, scale: scale);
          expect(t.takeException(), isNull, reason: 'شبكة $size $images $scale');
          for (final k in ['sg_7', 'sg_8']) {
            await tap(t, k);
            expect(find.byKey(const Key('so_0_v1')), findsOneWidget);
            expect(t.takeException(), isNull, reason: '$k $size $images $scale');
            await t.tapAt(const Offset(5, 5));
            await t.pumpAndSettle();
          }
          await t.pumpWidget(const SizedBox());
        }
      }
    }
  });
}
