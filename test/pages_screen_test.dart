import 'package:control_app_admin/screens/catalog/pages_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// «الصفحات والفوتر» كانت تطلع بيضا: columns يصل قائمة (List) وليس كائناً
void main() {
  const a = '/api/mobile/admin';
  const cols = ['لا تظهر في الفوتر', 'العمود الأول', 'العمود الثاني', 'الشريط السفلي (روابط قانونية)'];

  Future<TestEnv> open(WidgetTester t, dynamic columns, {String role = 'owner'}) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final env = TestEnv(role: role);
    env.server
      ..on(
        'GET',
        '$a/pages',
        (_) => {
          'pages': [
            {'id': 1, 'system_key': 'about', 'slug': 'about', 'title': 'من نحن', 'footer_column': 1, 'sort_order': 1, 'is_active': true, 'url': '/page/about'},
            {'id': 2, 'system_key': null, 'slug': 'terms', 'title': 'الشروط', 'footer_column': 0, 'sort_order': 2, 'is_active': false, 'url': '/page/terms'},
          ],
          'columns': columns,
          'footer': {
            'col1_title': 'تعرّف علينا',
            'show_quick': true,
            'show_track': true,
            'show_payments': true,
            'show_apps': true,
            'ios_url': '',
            'style': 'orange',
            'color': '#f2f3f5',
            'icons': [],
            'per_device': {'d': 'orange', 't': 'classic', 'm': 'classic'},
            'instagram': '@topad',
            'whatsapp': '',
          },
          'footer_devices': {'d': 'orange', 't': 'classic', 'm': 'classic'},
          'footer_icons': [],
          'footer_columns': [],
          'store': {},
        },
      )
      ..on(
        'GET',
        '$a/hero',
        (_) => {
          'hero': {'enabled': true, 'title': 'سطر\nسطر', 'text': '', 'button_text': '', 'button_link': '', 'image': 'uploads/h.jpg'},
        },
      )
      ..on('PUT', '$a/footer', (_) => {'message': 'تم'})
      ..on('PATCH', '$a/pages/1', (_) => {'message': 'تم'});
    await t.pumpWidget(env.wrap(const PagesScreen()));
    await t.pumpAndSettle();
    return env;
  }

  for (final (name, c) in [
    ('قائمة (الخادم الحالي)', cols as dynamic),
    ('كائن', {for (final (i, x) in cols.indexed) '$i': x}),
  ]) {
    testWidgets('تفتح وتعرض الصفحات ومكانها، والأماكن $name', (t) async {
      final env = await open(t, c);
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.text('الشروط'), 300, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      expect(find.text('من نحن'), findsOneWidget);
      expect(find.text('العمود الأول'), findsOneWidget);
      expect(find.text('لا تظهر في الفوتر'), findsOneWidget);
      await t.tap(find.byIcon(Icons.view_column_rounded).first);
      await t.pumpAndSettle();
      await t.tap(find.text('العمود الثاني').last, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(env.server.bodyOf(env.server.calls('PATCH', '$a/pages/1').single), {'footer_column': 2});
    });
  }

  testWidgets('حفظ الفوتر لا يرسل الشكل واللون والأيقونات (تبقى كما هي لكل جهاز)', (t) async {
    final env = await open(t, cols);
    await t.scrollUntilVisible(find.byKey(const Key('save_footer')), 300, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('save_footer')));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('PUT', '$a/footer').single);
    for (final k in ['style', 'color', 'icons', 'per_device', 'ios_url', 'show_apps']) {
      expect(b.containsKey(k), isFalse, reason: k);
    }
    expect([b['show_quick'], b['show_track'], b['show_payments'], b['col1_title'], b['instagram']], [true, true, true, 'تعرّف علينا', '@topad']);
  });
}
