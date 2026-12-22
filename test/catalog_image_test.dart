import 'dart:typed_data';

import 'package:control_app_admin/screens/catalog/brands_screen.dart';
import 'package:control_app_admin/screens/catalog/categories_screen.dart';
import 'package:control_app_admin/screens/catalog/product_images.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// شعار العلامة التجارية وصورة القسم من التطبيق (media_id / remove_image)
void main() {
  Future<TestEnv> open(WidgetTester t, Widget screen) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    MediaPrefs.lastFolder = null;
    mediaDevicePicker = (_) async => [
      (Uint8List.fromList([1, 2]), 'logo.png'),
    ];
    addTearDown(() => mediaDevicePicker = null);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/brands',
        (_) => {
          'brands': [
            {'id': 3, 'name': 'Sony', 'name_ar': 'سوني', 'slug': 'sony', 'logo': '/storage/s.png', 'media_id': 5, 'is_active': true, 'products': 4},
          ],
        },
      )
      ..on(
        'GET',
        '/api/mobile/admin/categories',
        (_) => {
          'categories': [
            {'id': 8, 'parent_id': null, 'name_ar': 'سماعات', 'slug': 'hp', 'image': '/storage/c.png', 'is_active': true, 'products': 2},
          ],
        },
      )
      ..on('GET', '/api/mobile/admin/media', (_) => {'folders': [], 'files': [], 'all_folders': []})
      ..on(
        'POST',
        '/api/mobile/admin/media',
        (_) => {
          'file': {'id': 77, 'url': '/storage/77.png', 'thumb': '/storage/t77.png'},
        },
      );
    for (final p in ['brands', 'brands/3', 'categories', 'categories/8']) {
      env.server.on('POST', '/api/mobile/admin/$p', (_) => {'message': 'تم'});
    }
    await t.pumpWidget(env.wrap(screen));
    await t.pumpAndSettle();
    return env;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> upload(WidgetTester t) async {
    await tap(t, find.byKey(const Key('single_image')));
    await tap(t, find.byKey(const Key('img_gallery')));
    await tap(t, find.byKey(const Key('folder_pick')));
  }

  for (final (name, screen, path, item, id) in [('علامة', const BrandsScreen() as Widget, 'brands', 'سوني · Sony', 3), ('قسم', const CategoriesScreen() as Widget, 'categories', 'سماعات', 8)]) {
    Map<String, dynamic> sent(TestEnv env, String p) => env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/$p').single);

    testWidgets('$name جديد: رفع صورة من الجوال ← media_id', (t) async {
      final env = await open(t, screen);
      await tap(t, find.byType(FloatingActionButton));
      expect(find.text('اضغط لإضافة صورة'), findsOneWidget);
      await upload(t);
      expect(find.text('اضغط للتغيير أو الحذف'), findsOneWidget);
      await tap(t, find.text('حفظ').last);
      final b = sent(env, path);
      expect(b['media_id'], 77);
      expect(b.containsKey('remove_image'), isFalse);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('تعديل $name: بدون لمس الصورة لا يُرسل شيء عنها', (t) async {
      final env = await open(t, screen);
      await tap(t, find.text(item));
      expect(find.text('اضغط للتغيير أو الحذف'), findsOneWidget);
      await tap(t, find.text('حفظ').last);
      final b = sent(env, '$path/$id');
      expect(b.containsKey('media_id'), isFalse);
      expect(b.containsKey('remove_image'), isFalse);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('تعديل $name: حذف الصورة ← remove_image، ثم صورة جديدة تلغي الحذف', (t) async {
      final env = await open(t, screen);
      await tap(t, find.text(item));
      await tap(t, find.byKey(const Key('single_image')));
      await tap(t, find.byKey(const Key('img_delete')));
      expect(find.text('اضغط لإضافة صورة'), findsOneWidget);
      await tap(t, find.text('حفظ').last);
      expect(sent(env, '$path/$id')['remove_image'], isTrue);
      env.server.requests.clear();
      await tap(t, find.text(item));
      await tap(t, find.byKey(const Key('single_image')));
      await tap(t, find.byKey(const Key('img_delete')));
      await upload(t);
      await tap(t, find.text('حفظ').last);
      final b = sent(env, '$path/$id');
      expect(b['media_id'], 77);
      expect(b.containsKey('remove_image'), isFalse);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('$name: زر الحفظ معطّل أثناء رفع الصورة', (t) async {
      final env = await open(t, screen);
      await tap(t, find.text(item));
      final field = t.widget<SingleImageField>(find.byType(SingleImageField));
      field.onBusy(true);
      await t.pump();
      expect(t.widget<FilledButton>(find.byType(FilledButton).last).onPressed, isNull);
      field.onBusy(false);
      await t.pump();
      expect(t.widget<FilledButton>(find.byType(FilledButton).last).onPressed, isNotNull);
      expect(env.server.calls('POST', '/api/mobile/admin/$path/$id'), isEmpty);
    });
  }
}
