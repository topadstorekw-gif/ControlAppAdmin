import 'package:control_app_admin/screens/settings/whatsapp_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

Map<String, dynamic> _cfg({String provider = 'ultramsg'}) => {
  'notifications': {
    'whatsapp_enabled': true,
    'provider': provider,
    'evo_url': '',
    'evo_instance': 'topad',
    'ultramsg_instance': 'instance1',
    'meta_phone_id': '',
    'meta_lang': 'ar',
    'meta_tpl_merchant': '',
    'meta_tpl_placed': '',
    'meta_tpl_status': '',
    'meta_tpl_otp': '',
    'merchant_whatsapp': true,
    'merchant_numbers': ['+96550000000'],
    'merchant_push': false,
    'merchant_email': false,
    'merchant_emails': [],
    'customer_placed': true,
    'customer_invoice': false,
    'customer_status': true,
    'tpl_merchant': 'طلب جديد {number}',
    'tpl_placed': 'شكراً {name}',
    'tpl_status': 'طلبك {status}',
    'has_ultramsg_token': true,
    'has_meta_token': false,
    'has_evo_key': false,
  },
  'whatsapp_ready': true,
};

void main() {
  Future<void> phone(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844) * 3;
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  testWidgets('واتساب: تعديل نص رسالة العميل والحفظ بدون إرسال التوكن', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on('GET', '/api/mobile/admin/notifications', (_) => _cfg())
      ..on('PUT', '/api/mobile/admin/notifications', (_) => {..._cfg(), 'message': 'تم حفظ إعدادات الإشعارات.'});
    await t.pumpWidget(env.wrap(const WhatsAppScreen()));
    await t.pumpAndSettle();
    expect(find.text('واتساب يعمل ✓'), findsOneWidget);
    final placed = find.byKey(const Key('wa_f_tpl_placed'));
    await t.scrollUntilVisible(placed, 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(placed);
    await t.pumpAndSettle();
    await t.enterText(placed, 'أهلاً ');
    await t.pump();
    // إدراج متغير في مكان المؤشر
    final v = find.byKey(const Key('var_{number}'));
    await t.scrollUntilVisible(v, 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(v);
    await t.pumpAndSettle();
    await t.tap(v);
    await t.pump();
    await t.tap(find.byKey(const Key('save_wa')));
    await t.pumpAndSettle();
    final b = env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/notifications').single);
    expect(b['tpl_placed'], 'أهلاً {number}');
    expect(b['ultramsg_token'], '');
    expect(b['ultramsg_instance'], 'instance1');
    expect(b['merchant_numbers'], ['+96550000000']);
    expect(b['customer_status'], true);
    expect(b.keys.where((k) => k.startsWith('has_')), isEmpty);
  });

  testWidgets('واتساب: Evolution يعرض حالة الربط ورمز QR', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    // صورة PNG صغيرة (1×1) بصيغة data URI
    const png = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    env.server
      ..on('GET', '/api/mobile/admin/notifications', (_) => _cfg(provider: 'evolution'))
      ..on('GET', '/api/mobile/admin/notifications/evolution', (_) => {'state': 'close'})
      ..on('POST', '/api/mobile/admin/notifications/evolution/connect', (_) => {'qr': png, 'pairing': 'ABCD-1234', 'state': 'connecting'});
    await t.pumpWidget(env.wrap(const WhatsAppScreen()));
    await t.pumpAndSettle();
    expect(find.textContaining('غير مربوط'), findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('evo_connect')), 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.byKey(const Key('evo_connect')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('evo_connect')));
    await t.pumpAndSettle();
    expect(find.byType(Image), findsWidgets);
    expect(find.textContaining('ABCD-1234'), findsOneWidget);
    expect(find.textContaining('بانتظار المسح…'), findsOneWidget);
    // يتحقق تلقائياً ويخفي الرمز عند الربط
    env.server.on('GET', '/api/mobile/admin/notifications/evolution', (_) => {'state': 'open'});
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.textContaining('مربوط ✓'), findsOneWidget);
    expect(find.textContaining('ABCD-1234'), findsNothing);
  });

  testWidgets('واتساب: Meta يخفي نصوص الرسائل ويعرض أسماء القوالب', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '/api/mobile/admin/notifications', (_) => _cfg());
    await t.pumpWidget(env.wrap(const WhatsAppScreen()));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('provider_meta')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('wa_f_meta_tpl_placed')), findsOneWidget);
    expect(find.byKey(const Key('wa_f_tpl_placed')), findsNothing);
  });

  testWidgets('واتساب: الموظف يعرض فقط', (t) async {
    await phone(t);
    final env = TestEnv(role: 'staff');
    env.server.on('GET', '/api/mobile/admin/notifications', (_) => _cfg());
    await t.pumpWidget(env.wrap(const WhatsAppScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('save_wa')), findsNothing);
    expect(t.widget<SwitchListTile>(find.byKey(const Key('wa_whatsapp_enabled'))).onChanged, isNull);
  });
}
