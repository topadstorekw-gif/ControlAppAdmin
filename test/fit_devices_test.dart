import 'dart:convert';
import 'dart:typed_data';

import 'package:control_app_admin/screens/catalog/fit_devices_screen.dart';
import 'package:control_app_admin/screens/catalog/product_images.dart';
import 'package:control_app_admin/screens/more_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// أنواع الأجهزة «شنو جهازك؟»: الشاشة + «يناسب أي جهاز؟» في محرر المنتج
void main() {
  const a = '/api/mobile/admin';
  const path = '$a/fit-devices';

  http.Response err(int status, Map<String, dynamic> e) => http.Response.bytes(utf8.encode(jsonEncode({'error': e})), status, headers: {'content-type': 'application/json'});

  List<Map<String, dynamic>> devices() => [
    {'id': 3, 'name': 'آيفون 18 برو ماكس', 'name_en': 'iPhone 18 Pro Max', 'image': 'uploads/a.webp', 'image_thumb': 'uploads/a-thumb.webp', 'media_id': 5, 'is_active': true, 'products': 4},
    {'id': 5, 'name': 'آيفون دو', 'name_en': null, 'image': null, 'image_thumb': null, 'media_id': null, 'is_active': false, 'products': 0},
  ];

  void phone(WidgetTester t) {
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

  group('شاشة الأجهزة', () {
    Future<TestEnv> open(WidgetTester t, {String role = 'owner', String lang = 'ar', List<Map<String, dynamic>>? list, void Function(FakeServer s)? more}) async {
      phone(t);
      MediaPrefs.lastFolder = null;
      mediaDevicePicker = (_) async => [
        (Uint8List.fromList([1, 2]), 'phone.png'),
      ];
      addTearDown(() => mediaDevicePicker = null);
      final env = TestEnv(role: role, lang: lang);
      env.server
        ..on('GET', path, (_) => {'devices': list ?? devices()})
        ..on('GET', '$a/media', (_) => {'folders': [], 'files': [], 'all_folders': []})
        ..on(
          'POST',
          '$a/media',
          (_) => {
            'file': {'id': 77, 'url': '/storage/77.png', 'thumb': '/storage/t77.png'},
          },
        )
        ..on('POST', path, (_) => {'message': 'تم'})
        ..on('POST', '$path/3', (_) => {'message': 'تم'})
        ..on('PATCH', '$path/3/active', (_) => {'message': 'تم'})
        ..on('POST', '$path/3/move', (_) => {'devices': devices().reversed.toList()})
        ..on('DELETE', '$path/3', (_) => {'message': 'تم'});
      more?.call(env.server);
      await t.pumpWidget(env.wrap(const FitDevicesScreen()));
      await t.pumpAndSettle();
      return env;
    }

    Map<String, dynamic> sent(TestEnv env, String method, String p) => env.server.bodyOf(env.server.calls(method, p).single);

    testWidgets('القائمة: الاسم وعدد المنتجات والمخفي والشرح', (t) async {
      await open(t);
      expect(find.textContaining('«شنو جهازك؟»'), findsOneWidget);
      expect(find.text('آيفون 18 برو ماكس'), findsOneWidget);
      expect(find.text('4 منتج'), findsOneWidget);
      expect(find.text('0 منتج · مخفي'), findsOneWidget);
      expect(find.byIcon(Icons.phone_iphone_rounded), findsOneWidget);
    });

    testWidgets('بالإنجليزي: الاسم الإنجليزي، وبدونه الأساسي', (t) async {
      await open(t, lang: 'en');
      expect(find.text('Device types'), findsOneWidget);
      expect(find.text('iPhone 18 Pro Max'), findsOneWidget);
      expect(find.text('آيفون دو'), findsOneWidget);
    });

    testWidgets('إضافة: الاسم مطلوب، ثم اسم وصورة وظهور', (t) async {
      final env = await open(t, list: []);
      expect(find.textContaining('«شنو جهازك؟»'), findsOneWidget);
      await tap(t, find.byType(FloatingActionButton));
      await tap(t, find.text('حفظ').last);
      expect(find.text('اكتب اسم الجهاز'), findsOneWidget);
      expect(env.server.calls('POST', path), isEmpty);
      await t.enterText(find.byKey(const Key('fd_name')), ' آيفون 17 ');
      await tap(t, find.byKey(const Key('single_image')));
      await tap(t, find.byKey(const Key('img_gallery')));
      await tap(t, find.byKey(const Key('folder_pick')));
      await tap(t, find.byKey(const Key('fd_active')));
      await tap(t, find.text('حفظ').last);
      expect(sent(env, 'POST', path), {'name': 'آيفون 17', 'name_en': '', 'is_active': false, 'media_id': 77});
      expect(env.server.calls('GET', path).length, 2);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('تعديل: بدون لمس الصورة لا يُرسل شيء عنها، وحذفها ← remove_image', (t) async {
      final env = await open(t);
      await tap(t, find.text('آيفون 18 برو ماكس'));
      await tap(t, find.text('حفظ').last);
      expect(sent(env, 'POST', '$path/3'), {'name': 'آيفون 18 برو ماكس', 'name_en': 'iPhone 18 Pro Max', 'is_active': true});
      env.server.requests.clear();
      await tap(t, find.text('آيفون 18 برو ماكس'));
      await tap(t, find.byKey(const Key('single_image')));
      await tap(t, find.byKey(const Key('img_delete')));
      await tap(t, find.text('حفظ').last);
      expect(sent(env, 'POST', '$path/3')['remove_image'], isTrue);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('خطأ من الخادم يظهر تحت الخانة والنموذج يبقى مفتوحاً', (t) async {
      await open(
        t,
        more: (s) => s.on(
          'POST',
          '$path/3',
          (_) => err(422, {
            'message': 'تحقق من البيانات',
            'code': 'validation',
            'fields': {
              'name': ['الاسم مستخدم من قبل'],
            },
          }),
        ),
      );
      await tap(t, find.text('آيفون 18 برو ماكس'));
      await tap(t, find.text('حفظ').last);
      expect(find.text('الاسم مستخدم من قبل'), findsOneWidget);
      expect(find.byKey(const Key('fd_name')), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('إخفاء، ترتيب، وحذف بتأكيد أن المنتجات تبقى', (t) async {
      final env = await open(t);
      await tap(t, find.byType(Switch).first);
      expect(sent(env, 'PATCH', '$path/3/active'), {'is_active': false});
      await t.pump(const Duration(seconds: 5));
      await tap(t, find.byType(PopupMenuButton<String>).first);
      await tap(t, find.text('تحريك للأسفل'));
      expect(sent(env, 'POST', '$path/3/move'), {'dir': 'down'});
      await tap(t, find.byType(PopupMenuButton<String>).first);
      await tap(t, find.text('حذف'));
      expect(find.textContaining('المنتجات تبقى كما هي'), findsOneWidget);
      await tap(t, find.text('إلغاء'));
      expect(env.server.calls('DELETE', '$path/3'), isEmpty);
      await tap(t, find.byType(PopupMenuButton<String>).first);
      await tap(t, find.text('حذف'));
      await tap(t, find.widgetWithText(FilledButton, 'حذف'));
      expect(env.server.calls('DELETE', '$path/3').length, 1);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('الموظف: عرض فقط', (t) async {
      await open(t, role: 'staff');
      expect(find.text('آيفون 18 برو ماكس'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await tap(t, find.text('آيفون 18 برو ماكس'));
      expect(find.byKey(const Key('fd_name')), findsNothing);
    });

    testWidgets('متجر أقدم (404): رسالة واضحة بدون زر إضافة', (t) async {
      await open(t, more: (s) => s.routes.remove('GET $path'));
      expect(find.textContaining('تحتاج تحديث المتجر'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('المزيد: «أنواع الأجهزة» بعد العلامات', (t) async {
      t.view.physicalSize = const Size(390, 3600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(TestEnv().wrap(const MoreScreen()));
      await t.pumpAndSettle();
      final gap = t.getTopLeft(find.text('أنواع الأجهزة')).dy - t.getTopLeft(find.text('العلامات التجارية')).dy;
      expect(gap, inInclusiveRange(1, 80));
    });
  });

  group('محرر المنتج', () {
    const base = {'id': 9, 'name_ar': 'كفر', 'price': 3, 'stock_qty': 1, 'images': [], 'brand_id': null, 'category_ids': []};

    Future<TestEnv> open(WidgetTester t, Map<String, dynamic>? product, {dynamic Function(http.Request)? list}) async {
      phone(t);
      final env = TestEnv();
      Map<String, dynamic> saved(_) => {
        'message': 'تم',
        'product': {'id': 9},
      };
      env.server
        ..on(
          'GET',
          '$a/categories',
          (_) => {
            'categories': [
              {'id': 1, 'name_ar': 'كفرات هواتف'},
            ],
          },
        )
        ..on('GET', '$a/brands', (_) => {'brands': []})
        ..on('GET', '$a/products', (_) => {'products': []})
        ..on('GET', path, list ?? (_) => {'devices': devices()})
        ..on('POST', '$a/products', saved)
        ..on('POST', '$a/products/9', saved);
      await t.pumpWidget(env.wrap(ProductEditScreen(product: product)));
      await t.pumpAndSettle();
      return env;
    }

    Future<Map<String, dynamic>> save(WidgetTester t, TestEnv env, [String p = '$a/products/9']) async {
      await tap(t, find.text('حفظ').last);
      final b = env.server.bodyOf(env.server.calls('POST', p).single);
      await t.pump(const Duration(seconds: 5));
      return b;
    }

    Finder chip(int id) => find.byKey(Key('pe_device_$id'));
    final title = find.text('يناسب أي جهاز؟');

    testWidgets('المحفوظ محدد، والمخفي معلّم ويمكن اختياره، والجديد يُرسل', (t) async {
      final env = await open(t, {
        ...base,
        'device_ids': [3],
      });
      expect(title, findsOneWidget);
      expect(t.widget<FilterChip>(chip(3)).selected, isTrue);
      expect(t.widget<FilterChip>(chip(5)).selected, isFalse);
      expect(find.text('آيفون دو · مخفي'), findsOneWidget);
      await tap(t, chip(5));
      expect((await save(t, env))['device_ids'], [3, 5]);
    });

    testWidgets('إلغاء كل الأجهزة بيد المستخدم ← []', (t) async {
      final env = await open(t, {
        ...base,
        'device_ids': [3],
      });
      await tap(t, chip(3));
      expect((await save(t, env))['device_ids'], isEmpty);
    });

    testWidgets('بدون تغيير الأجهزة: لا يُرسل device_ids (الخادم يُبقي المحفوظ)', (t) async {
      final env = await open(t, {
        ...base,
        'device_ids': [3],
      });
      expect((await save(t, env)).containsKey('device_ids'), isFalse);
    });

    testWidgets('جهاز محفوظ انحذف من المتجر لا يُرسل', (t) async {
      final env = await open(t, {
        ...base,
        'device_ids': [3, 99],
      });
      await tap(t, chip(5));
      expect((await save(t, env))['device_ids'], [3, 5]);
    });

    testWidgets('منتج بدون device_ids (خادم أقدم): الحقل مخفي ولا يُرسل', (t) async {
      final env = await open(t, {...base});
      expect(title, findsNothing);
      expect((await save(t, env)).containsKey('device_ids'), isFalse);
    });

    for (final (name, reply) in <(String, dynamic Function(http.Request))>[
      ('404', (_) => err(404, {'message': 'x', 'code': 'not_found'})),
      ('500', (_) => err(500, {'message': 'x'})),
      ('رد غريب', (_) => {'devices': 'x'}),
      ('بدون أجهزة', (_) => {'devices': []}),
    ]) {
      testWidgets('الأجهزة $name: الحقل مخفي، الأقسام تعمل، والمحفوظ لا يُرسل ولا يُمسح', (t) async {
        final env = await open(t, {
          ...base,
          'device_ids': [3],
        }, list: reply);
        expect(title, findsNothing);
        expect(find.text('كفرات هواتف'), findsOneWidget);
        expect((await save(t, env)).containsKey('device_ids'), isFalse);
      });
    }

    testWidgets('منتج جديد: يُرسل المختار', (t) async {
      final env = await open(t, null);
      await t.enterText(find.byType(TextFormField).first, 'كفر');
      await t.enterText(find.widgetWithText(TextFormField, 'السعر *').first, '5');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(t, chip(3));
      expect((await save(t, env, '$a/products'))['device_ids'], [3]);
    });
  });
}
