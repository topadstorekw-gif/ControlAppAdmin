import 'dart:convert';

import 'package:control_app_admin/screens/delivery_feedback.dart';
import 'package:control_app_admin/screens/orders_screen.dart';
import 'package:control_app_admin/screens/pos/pos_core.dart';
import 'package:control_app_admin/screens/pos/pos_customers_screen.dart';
import 'package:control_app_admin/screens/pos/pos_hub_screen.dart';
import 'package:control_app_admin/screens/pos/reports_screen.dart';
import 'package:control_app_admin/screens/pos/used_screen.dart';
import 'package:control_app_admin/screens/products_screen.dart';
import 'package:control_app_admin/screens/questions_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'pos_test.dart' show base, err;

/// مزامنة تحديثات المتجر (17 ديسمبر 2026): جرد المخزون PDF، نسيت رمز الكاشير، باركود المستعمل، جوال الخليج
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

  testWidgets('رأس المال: «جرد المخزون PDF» يرسل الاتجاه والفلتر والبحث', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '$base/reports/capital-products',
        (_) => {
          'items': [
            {'id': 1, 'name': 'سماعة', 'qty': 4, 'cost': 2.5, 'capital': 10.0, 'used': false},
            {'id': 2, 'name': 'آيفون 13', 'qty': 1, 'cost': 120.0, 'capital': 120.0, 'used': true},
          ],
          'total': 130.0,
          'units': 5,
          'used_total': 120.0,
          'missing_cost': 0,
        },
      )
      ..on('GET', '$base/reports/stocktake.pdf', (_) => http.Response.bytes(utf8.encode('%PDF-1.4 test'), 200, headers: {'content-type': 'application/pdf'}));
    await t.pumpWidget(env.wrap(const Scaffold(body: CapitalProducts())));
    await t.pumpAndSettle();
    await tap(t, find.descendant(of: find.byKey(const Key('cp_kind')), matching: find.text('الأجهزة المستعملة')));
    await t.enterText(find.byType(TextField).first, 'آيفون');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('cp_stocktake')));
    expect(find.text('جرد المخزون PDF'), findsWidgets);
    await tap(t, find.text('A4 عرضي'));
    await tap(t, find.byKey(const Key('st_share')));
    final q = env.server.calls('GET', '$base/reports/stocktake.pdf').single.url.queryParameters;
    expect(q['orientation'], 'landscape');
    expect(q['kind'], 'used');
    expect(q['q'], 'آيفون');
  });

  testWidgets('رمز الكاشير: المالك «نسيت الرمز؟» ← كلمة المرور ← pin/reset ثم يُعاد الطلب', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    var reset = false;
    env.server
      ..on('GET', '$base/boot', (req) {
        if (!reset) return err(423, {'message': 'أدخل رمز الكاشير (PIN).', 'code': 'pin_required'});
        return {
          'ready': true,
          'can': {'see_cost': true},
        };
      })
      ..on('POST', '$base/pin/reset', (req) {
        if (jsonDecode(req.body)['password'] != 'secret') {
          return err(422, {
            'message': 'تحقق من البيانات',
            'fields': {
              'password': ['كلمة المرور غير صحيحة.'],
            },
          });
        }
        reset = true;
        return {'message': 'تم إيقاف رمز الكاشير الإلزامي.'};
      });
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('رمز الكاشير (PIN)'), findsOneWidget);
    await t.tap(find.byKey(const Key('pin_forgot')));
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byKey(const Key('pin_reset_pass')), 'wrong');
    await t.tap(find.byKey(const Key('pin_reset_ok')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('كلمة المرور غير صحيحة.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('pin_reset_pass')), 'secret');
    await t.tap(find.byKey(const Key('pin_reset_ok')));
    await t.pumpAndSettle();
    expect(find.text('رمز الكاشير (PIN)'), findsNothing);
    expect(env.server.calls('GET', '$base/boot').length, 2);
    expect(env.api.extraHeaders.containsKey('X-POS-User'), isFalse);
    env.api.extraHeaders.clear();
  });

  testWidgets('رمز الكاشير: «نسيت الرمز؟» للمالك فقط', (t) async {
    await phone(t);
    final env = TestEnv(role: 'manager');
    env.server.on('GET', '$base/boot', (req) => err(423, {'message': 'أدخل رمز الكاشير (PIN).', 'code': 'pin_required'}));
    await t.pumpWidget(env.wrap(const PosHubScreen()));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('رمز الكاشير (PIN)'), findsOneWidget);
    expect(find.byKey(const Key('pin_forgot')), findsNothing);
  });

  testWidgets('الأجهزة المستعملة: الباركود يظهر في البطاقة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '$base/used',
      (_) => {
        'devices': [
          {
            'id': 4,
            'variant_id': 40,
            'name': 'آيفون 13',
            'serials': ['356789012345678'],
            'available': ['356789012345678'],
            'sold': [],
            'price': 150.0,
            'barcode': '356789012345678',
            'stock': 1,
            'date': '2026-12-17',
          },
        ],
        'summary': {'count': 1, 'sell': 150.0},
      },
    );
    await t.pumpWidget(env.wrap(const UsedDevicesScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('used_barcode_4')), findsOneWidget);
    expect(find.textContaining('باركود 356789012345678'), findsOneWidget);
  });

  testWidgets('الجوال: قائمة الدول خليجية فقط (ودولة الرقم المحفوظ)، وصفحة العميل تعرض الرقم المحلي مع شارة الدولة', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    await t.pumpWidget(
      env.wrap(
        Scaffold(
          body: PhoneInput(initial: '201012345678', onChanged: (_) {}),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byKey(const Key('cc_pick')));
    for (final c in gccCodes) {
      expect(find.byKey(Key('cc_$c')), findsOneWidget);
    }
    expect(find.byKey(const Key('cc_20')), findsOneWidget); // دولة الرقم المحفوظ تبقى
    expect(find.byKey(const Key('cc_962')), findsNothing);
    expect(find.text('+965'), findsNothing); // العلم + اسم الدولة فقط

    final env2 = TestEnv(role: 'owner');
    env2.server.on(
      'GET',
      '$base/customers/9',
      (_) => {
        'customer': {'id': 9, 'name': 'أحمد', 'phone': '96550001234', 'created_at': '2026-12-01'},
        'sales': [],
      },
    );
    await t.pumpWidget(env2.wrap(const PosCustomerScreen(id: 9)));
    await t.pumpAndSettle();
    final badge = find.byKey(const Key('pc_phone_badge'));
    expect(find.descendant(of: badge, matching: find.text('50001234')), findsOneWidget);
    expect(find.descendant(of: badge, matching: find.text('🇰🇼 +965')), findsOneWidget);
  });

  // ===== تقييم التوصيل و«قيّم طلبك» (متجر matjari 276c8ab / fd03442 / a5c7282) =====
  Map<String, dynamic> row(int id, int? r) => {
    'id': id,
    'number': '${1000 + id}',
    'status': 'completed',
    'status_ar': 'مكتمل',
    'customer': 'عميل $id',
    'total': 10,
    'created_at': '2026-12-17T10:00:00Z',
    'delivery_rating': r,
  };
  const sum = {'total': 4, 'days': 30, '3': 2, '2': 1, '1': 1};

  testWidgets('الطلبات: أيقونة تقييم التوصيل بجانب الطلب + ملخص آخر 30 يوماً', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/orders',
      (_) => {
        'orders': [row(1, 3), row(2, 1), row(3, null)],
        'page': 1,
        'pages': 1,
        'total': 3,
        'delivery_feedback': sum,
      },
    );
    await t.pumpWidget(env.wrap(const OrdersScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('feedback_summary')), findsOneWidget);
    expect(find.text('😊 2'), findsOneWidget);
    expect(find.text('سيئة 25%'), findsOneWidget);
    expect((t.widget(find.byKey(const Key('order_fb_1'))) as Text).data, '😊');
    expect((t.widget(find.byKey(const Key('order_fb_2'))) as Text).data, '😞');
    expect(find.byKey(const Key('order_fb_3')), findsNothing);
  });

  testWidgets('صفحة الطلب: بطاقة «تقييم التوصيل» مع ملاحظة العميل', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on(
      'GET',
      '/api/mobile/admin/orders/5',
      (_) => {
        'order': {
          'id': 5,
          'number': '1005',
          'status': 'completed',
          'total': 30,
          'address': {},
          'history': [],
          'items': [],
          'delivery_feedback': {'can': false, 'rating': 1, 'label': 'سيئة', 'emoji': '😞', 'note': 'المندوب تأخر ساعتين', 'at': '2026-12-17T19:00:00Z'},
        },
      },
    );
    await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 5)));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('order_feedback')), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('تجربة سيئة'), findsOneWidget);
    expect(find.text('«المندوب تأخر ساعتين»'), findsOneWidget);
  });

  testWidgets('تقييم التوصيل: يجمع الطلبات المكتملة المقيّمة من الصفحات، وفلتر 😞', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server.on('GET', '/api/mobile/admin/orders', (req) {
      expect(req.url.queryParameters['status'], 'completed');
      final p = req.url.queryParameters['page'];
      return {
        'orders': p == '1' ? [row(1, 3), row(2, null)] : [row(3, 1), row(4, 2)],
        'page': int.parse(p!),
        'pages': 2,
        'total': 4,
        'delivery_feedback': sum,
      };
    });
    await t.pumpWidget(env.wrap(const DeliveryFeedbackScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('fb_order_1')), findsOneWidget);
    expect(find.byKey(const Key('fb_order_2')), findsNothing); // بدون تقييم
    expect(find.byKey(const Key('fb_order_3')), findsOneWidget);
    expect(find.byKey(const Key('fb_order_4')), findsOneWidget);
    await tap(t, find.byKey(const Key('fb_sum_1')));
    expect(find.byKey(const Key('fb_order_3')), findsOneWidget);
    expect(find.byKey(const Key('fb_order_1')), findsNothing);
    expect(find.byKey(const Key('fb_order_4')), findsNothing);
  });

  testWidgets('«قيّم طلبك»: إيقاف وتغيير المدة يحفظ مع إعدادات الإشعارات الحالية', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    env.server
      ..on(
        'GET',
        '/api/mobile/admin/app-push',
        (_) => {
          'settings': {'enabled': true, 'order_status': false, 'review_request': true, 'review_hours': 24},
          'notifications': [],
        },
      )
      ..on('PUT', '/api/mobile/admin/app-push/settings', (_) => {'message': 'تم الحفظ'});
    await t.pumpWidget(env.wrap(const ReviewPushScreen()));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('rp_hours')), findsOneWidget);
    await tap(t, find.byKey(const Key('rp_switch')));
    await tap(t, find.byKey(const Key('rp_h_48')));
    await tap(t, find.byKey(const Key('rp_save')));
    expect(env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/app-push/settings').single), {'enabled': true, 'order_status': false, 'review_request': false, 'review_hours': 48});
  });

  testWidgets('الرئيسية: بطاقة «المتجر» بمربعات الاختصار (المالك 4، الموظف 2)', (t) async {
    await phone(t);
    final env = TestEnv(role: 'owner');
    await t.pumpWidget(env.wrap(const Scaffold(body: StoreShortcuts())));
    await t.pumpAndSettle();
    for (final k in ['feedback', 'feedback_bad', 'review_push', 'customer_push', 'questions']) {
      expect(find.byKey(Key('ss_$k')), findsOneWidget);
    }
    expect(find.text('تقييم التوصيل'), findsOneWidget);
    expect(find.text('قيّم طلبك'), findsOneWidget);
    final staff = TestEnv(role: 'staff');
    await t.pumpWidget(staff.wrap(const Scaffold(body: StoreShortcuts())));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ss_feedback')), findsOneWidget);
    expect(find.byKey(const Key('ss_questions')), findsOneWidget);
    expect(find.byKey(const Key('ss_review_push')), findsNothing);
  });

  group('«المندوب طالع لك»', () {
    Map<String, dynamic> order({String status = 'processing', Map? co}) => {
      'id': 7,
      'number': '1007',
      'status': status,
      'total': 30,
      'address': {},
      'history': [],
      'items': [],
      'courier_out': co ?? {'ready': true, 'devices': 2, 'sent_at': null, 'pickup': false},
    };

    testWidgets('الإرسال يحدّث البطاقة: «أُرسل» و«إرسال مرة ثانية»', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      env.server.on('GET', '/api/mobile/admin/orders/7', (_) => {'order': order()});
      env.server.on(
        'POST',
        '/api/mobile/admin/orders/7/courier-out',
        (_) => {
          'order': order(co: {'ready': true, 'devices': 2, 'sent_at': '2026-12-18T10:00:00Z', 'pickup': false}),
          'ok': true,
          'message': 'وصل إشعار «المندوب طالع لك» إلى جوال العميل.',
        },
      );
      await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 7)));
      await t.pumpAndSettle();
      expect(find.text('إرسال «المندوب طالع لك»'), findsOneWidget);
      expect(find.byKey(const Key('courier_sent')), findsNothing);
      await tap(t, find.byKey(const Key('courier_send')));
      expect(env.server.calls('POST', '/api/mobile/admin/orders/7/courier-out').length, 1);
      expect(find.byKey(const Key('courier_sent')), findsOneWidget);
      expect(find.text('إرسال مرة ثانية'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('خطأ الخادم (انتظر دقيقتين) يظهر ولا يتغير شي', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      env.server.on('GET', '/api/mobile/admin/orders/7', (_) => {'order': order()});
      env.server.on('POST', '/api/mobile/admin/orders/7/courier-out', (_) => err(429, {'message': 'أُرسل الإشعار قبل لحظات. انتظر دقيقتين قبل إعادة الإرسال.'}));
      await t.pumpWidget(env.wrap(const OrderDetailScreen(orderId: 7)));
      await t.pumpAndSettle();
      await tap(t, find.byKey(const Key('courier_send')));
      expect(find.textContaining('انتظر دقيقتين'), findsOneWidget);
      expect(find.byKey(const Key('courier_sent')), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('يختفي للاستلام من المحل والطلب المكتمل، ويتعطل بدون تطبيق العميل أو للموظف', (t) async {
      await phone(t);
      Future<void> open(Map<String, dynamic> o, {String role = 'owner'}) async {
        final env = TestEnv(role: role);
        env.server.on('GET', '/api/mobile/admin/orders/7', (_) => {'order': o});
        await t.pumpWidget(env.wrap(OrderDetailScreen(key: UniqueKey(), orderId: 7)));
        await t.pumpAndSettle();
      }

      ButtonStyleButton btn() => t.widget<ButtonStyleButton>(find.byKey(const Key('courier_send')));

      await open(order(co: {'ready': true, 'devices': 1, 'sent_at': null, 'pickup': true}));
      expect(find.byKey(const Key('courier_out')), findsNothing);
      await open(order(status: 'completed'));
      expect(find.byKey(const Key('courier_out')), findsNothing);
      await open(order(co: {'ready': true, 'devices': 0, 'sent_at': null, 'pickup': false}));
      expect(find.textContaining('لا يستخدم تطبيق المتجر'), findsOneWidget);
      expect(btn().onPressed, isNull);
      await open(order(co: {'ready': false, 'devices': 2, 'sent_at': null, 'pickup': false}));
      expect(find.textContaining('إشعارات التطبيق غير مفعّلة'), findsOneWidget);
      expect(btn().onPressed, isNull);
      await open(order(), role: 'staff');
      expect(find.byKey(const Key('courier_out')), findsOneWidget);
      expect(btn().onPressed, isNull);
    });
  });

  group('أسئلة المنتجات', () {
    Map<String, dynamic> qn(int id, {String status = 'pending', String? answer}) => {
      'id': id,
      'name': 'أبو محمد',
      'question': 'هل يدعم الشحن السريع؟',
      'answer': answer,
      'status': status,
      'created_at': '2026-12-18T09:00:00Z',
      'answered_at': answer == null ? null : '2026-12-18T10:00:00Z',
      'product': 'آيفون 16 برو',
      'slug': 'iphone-16-pro',
      'customer': 'محمد',
      'customer_email': 'm@x.test',
      'product_id': 3,
    };

    testWidgets('مربع «أسئلة المنتجات» يعرض عدد الأسئلة بانتظار الرد ويفتح الشاشة', (t) async {
      await phone(t);
      final env = TestEnv(role: 'staff');
      env.server.on(
        'GET',
        '/api/mobile/admin/questions',
        (_) => {
          'questions': [qn(1)],
          'total': 1,
          'pages': 1,
          'page': 1,
          'counts': {'pending': 3, 'published': 5, 'hidden': 0},
          'enabled': true,
        },
      );
      await t.pumpWidget(env.wrap(const Scaffold(body: StoreShortcuts())));
      await t.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('ss_questions_count')), matching: find.text('3')), findsOneWidget);
      await tap(t, find.byKey(const Key('ss_questions')));
      expect(find.text('أسئلة المنتجات'), findsWidgets);
      expect(find.byKey(const Key('qa_1')), findsOneWidget);
      expect(find.text('س: هل يدعم الشحن السريع؟'), findsOneWidget);
      expect(env.server.calls('GET', '/api/mobile/admin/questions').last.url.queryParameters['status'], 'pending');
    });

    testWidgets('الرد ينشر السؤال، والإخفاء والحذف، والفلتر، وتنبيه الأسئلة المطفية', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      var answered = false;
      env.server.on('GET', '/api/mobile/admin/questions', (r) {
        final st = r.url.queryParameters['status'];
        final rows = st == 'hidden' ? [qn(2, status: 'hidden', answer: 'نعم')] : [answered ? qn(1, status: 'published', answer: 'نعم خلال ساعتين') : qn(1)];
        return {
          'questions': rows,
          'total': 1,
          'pages': 1,
          'page': 1,
          'counts': {'pending': answered ? 0 : 1, 'published': 0, 'hidden': 1},
          'enabled': false,
        };
      });
      env.server.on('PUT', '/api/mobile/admin/questions/1', (r) {
        answered = true;
        return {'message': 'تم نشر الرد.', 'question': qn(1, status: 'published', answer: 'نعم خلال ساعتين')};
      });
      env.server.on('PUT', '/api/mobile/admin/questions/2', (_) => {'message': 'تم الحفظ.'});
      env.server.on('DELETE', '/api/mobile/admin/questions/2', (_) => {'message': 'تم حذف السؤال.'});
      await t.pumpWidget(env.wrap(const QuestionsScreen()));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('qa_off')), findsOneWidget);

      // الرد الفارغ ما ينرسل
      await tap(t, find.byKey(const Key('qa_answer_btn_1')));
      await tap(t, find.byKey(const Key('qa_answer_ok')));
      expect(env.server.calls('PUT', '/api/mobile/admin/questions/1'), isEmpty);
      await t.enterText(find.byKey(const Key('qa_answer')), 'نعم خلال ساعتين');
      await tap(t, find.byKey(const Key('qa_answer_ok')));
      expect(env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/questions/1').single), {'answer': 'نعم خلال ساعتين'});
      expect(find.byKey(const Key('qa_reply_1')), findsOneWidget);
      expect(find.text('تعديل الجواب'), findsOneWidget);

      // المخفي: إظهار + حذف بعد التأكيد
      await tap(t, find.text('مخفي  1', skipOffstage: false));
      expect(find.byKey(const Key('qa_2')), findsOneWidget);
      expect(find.byKey(const Key('qa_hide_2')), findsNothing);
      await tap(t, find.byKey(const Key('qa_show_2')));
      expect(env.server.bodyOf(env.server.calls('PUT', '/api/mobile/admin/questions/2').single), {'status': 'published'});
      await tap(t, find.byKey(const Key('qa_delete_2')));
      expect(find.text('حذف هذا السؤال نهائياً؟'), findsOneWidget);
      await tap(t, find.text('حذف').last);
      expect(env.server.calls('DELETE', '/api/mobile/admin/questions/2').length, 1);
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('حماية الكمية (stock_seen)', () {
    http.Response changed(int n) => err(409, {
      'message': 'الكمية تغيّرت إلى $n (بيع أو طلب بعد فتح النافذة). راجع الكمية ثم احفظ.',
      'code': 'stock_changed',
      'fields': {
        'stock_qty': ['x'],
      },
    });

    testWidgets('التحرير السريع: يرسل الكمية اللي شافها، ولو تغيّرت يعيد فتح النافذة بالكمية الحالية', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      var n = 0;
      env.server
        ..on(
          'GET',
          '/api/mobile/admin/products',
          (_) => {
            'products': [
              {'id': 8, 'name': 'سماعة', 'price': 9, 'stock': 4, 'low_stock': 1, 'is_visible': true, 'sku': 'HP-1'},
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
            'product': {'id': 8, 'stock_qty': 3},
          },
        )
        ..on('PATCH', '/api/mobile/admin/products/8/quick', (_) => ++n == 1 ? changed(3) : {'message': 'تم الحفظ.'});
      await t.pumpWidget(env.wrap(const ProductsScreen()));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('quick_8')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('quick_stock')), '10');
      await tap(t, find.byKey(const Key('quick_save')));
      final calls = env.server.calls('PATCH', '/api/mobile/admin/products/8/quick');
      expect(env.server.bodyOf(calls.first)['stock_seen'], 4);
      expect(env.server.bodyOf(calls.first)['stock_qty'], 10);
      // النافذة انفتحت مرة ثانية بالكمية الحالية
      expect(find.textContaining('الكمية تغيّرت إلى 3'), findsOneWidget);
      expect((t.widget(find.byKey(const Key('quick_stock'))) as TextField).controller!.text, '3');
      await t.enterText(find.byKey(const Key('quick_stock')), '8');
      await tap(t, find.byKey(const Key('quick_save')));
      final b = env.server.bodyOf(env.server.calls('PATCH', '/api/mobile/admin/products/8/quick').last);
      expect(b['stock_seen'], 3);
      expect(b['stock_qty'], 8);
      expect(find.byKey(const Key('quick_save')), findsNothing);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('تعديل المنتج: يرسل stock_seen، ولو المخزون تغيّر تتحدّث خانة الكمية وتطلع الرسالة', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
      var n = 0;
      env.server
        ..on('GET', '/api/mobile/admin/categories', (_) => {'categories': []})
        ..on('GET', '/api/mobile/admin/brands', (_) => {'brands': []})
        ..on(
          'GET',
          '/api/mobile/admin/products/5',
          (_) => {
            'product': {'id': 5, 'stock_qty': 1},
          },
        )
        ..on(
          'POST',
          '/api/mobile/admin/products/5',
          (_) => ++n == 1
              ? changed(1)
              : {
                  'message': 'تم الحفظ.',
                  'product': {'id': 5},
                },
        );
      await t.pumpWidget(env.wrap(const ProductEditScreen(product: {'id': 5, 'name_ar': 'سماعة', 'price': 10, 'stock_qty': 3, 'images': []})));
      await t.pumpAndSettle();
      await tap(t, find.text('حفظ').last);
      expect(env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').first)['stock_seen'], 3);
      expect(find.textContaining('الكمية تغيّرت إلى 1'), findsWidgets);
      expect(find.widgetWithText(TextFormField, '1'), findsWidgets);
      await tap(t, find.text('حفظ').last);
      final b = env.server.bodyOf(env.server.calls('POST', '/api/mobile/admin/products/5').last);
      expect(b['stock_seen'], 1);
      expect(b['stock_qty'], '1');
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('منتج جديد: بدون stock_seen', (t) async {
      await phone(t);
      final env = TestEnv(role: 'owner');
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
      await t.enterText(find.byType(TextFormField).first, 'منتج');
      await t.enterText(find.widgetWithText(TextFormField, 'السعر *').first, '5');
      await tap(t, find.text('حفظ').last);
      final calls = env.server.calls('POST', '/api/mobile/admin/products');
      expect(calls, hasLength(1));
      expect(env.server.bodyOf(calls.single).containsKey('stock_seen'), isFalse);
      await t.pump(const Duration(seconds: 5));
    });
  });
}
