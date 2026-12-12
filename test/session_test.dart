import 'dart:convert';

import 'package:control_app_admin/core/api_client.dart';
import 'package:control_app_admin/core/session.dart';
import 'package:control_app_admin/core/storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

void main() {
  late FakeServer server;
  late MemoryStorage storage;
  late Session session;

  setUp(() async {
    server = FakeServer();
    storage = MemoryStorage();
    session = Session(
      api: ApiClient(client: server.client),
      storage: storage,
    );
    await session.load();
  });

  test('تسجيل الدخول المباشر يحفظ التوكن في التخزين الآمن فقط', () async {
    server.on(
      'POST',
      '/api/mobile/auth/login',
      (_) => {
        'token': 'T1',
        'admin': {'id': 1, 'name': 'Ali', 'role': 'manager'},
        'permissions': perms('manager'),
      },
    );
    final pending = await session.login(url: 'shop.test', gate: '/secret/', login: 'ali', password: 'pw');
    expect(pending, isNull);
    expect(session.signedIn, true);
    expect(session.role, 'manager');
    expect(session.can('stock_edit'), true);
    expect(session.can('security_manage'), false);
    expect(storage.secrets['token'], 'T1');
    expect(storage.values.values, isNot(contains('T1')));
    expect(storage.values.values, isNot(contains('pw')));
    final body = server.bodyOf(server.requests.single);
    expect(body['gate'], 'secret');
    expect(body['device_id'], session.deviceId);
    expect(session.storeUrl, 'https://shop.test');
  });

  test('التحقق بخطوتين: رمز البريد ثم trust_token', () async {
    server
      ..on('POST', '/api/mobile/auth/login', (_) => {'two_factor': true, 'pending': 'P', 'email_hint': 'a***@x.com'})
      ..on(
        'POST',
        '/api/mobile/auth/verify',
        (_) => {
          'token': 'T2',
          'trust_token': 'TR',
          'admin': {'id': 2, 'name': 'O', 'role': 'owner'},
          'permissions': perms('owner'),
        },
      );
    final p = await session.login(url: 'https://shop.test', gate: '', login: 'o', password: 'pw');
    expect(p?['pending'], 'P');
    expect(session.signedIn, false);
    await session.verify('P', '123456');
    expect(session.signedIn, true);
    expect(storage.secrets['trust_token'], 'TR');
    expect(server.bodyOf(server.calls('POST', '/api/mobile/auth/verify').single)['code'], '123456');
  });

  test('خطأ كلمة المرور يظهر رسالة الخادم', () async {
    server.on('POST', '/api/mobile/auth/login', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"بيانات الدخول غير صحيحة","code":"invalid"}}'), 422));
    expect(() => session.login(url: 'https://shop.test', gate: '', login: 'x', password: 'y'), throwsA(predicate((e) => e is ApiException && e.message == 'بيانات الدخول غير صحيحة')));
  });

  test('استعادة الجلسة عند فتح التطبيق + انتهاء الجلسة', () async {
    storage.secrets['token'] = 'SAVED';
    storage.values['store_url'] = 'https://shop.test';
    server.on(
      'GET',
      '/api/mobile/auth/me',
      (_) => {
        'admin': {'id': 3, 'name': 'S', 'role': 'staff'},
        'permissions': perms('staff'),
      },
    );
    final s2 = Session(
      api: ApiClient(client: server.client),
      storage: storage,
    );
    await s2.load();
    expect(s2.signedIn, true);
    expect(s2.can('orders_status'), true);
    expect(s2.can('products_edit'), false);

    server.on('GET', '/api/mobile/dashboard', (_) => http.Response.bytes(utf8.encode('{"error":{"code":"unauthenticated","message":"x"}}'), 401));
    await expectLater(s2.api.get('dashboard'), throwsA(isA<ApiException>()));
    await Future<void>.delayed(Duration.zero);
    expect(s2.signedIn, false);
    expect(s2.sessionExpiredMessage, isNotNull);
    expect(storage.secrets.containsKey('token'), false);
  });

  test('تسجيل الخروج يحذف التوكن', () async {
    server
      ..on(
        'POST',
        '/api/mobile/auth/login',
        (_) => {
          'token': 'T',
          'admin': {'id': 1, 'name': 'A', 'role': 'owner'},
          'permissions': perms('owner'),
        },
      )
      ..on('POST', '/api/mobile/auth/logout', (_) => {'ok': true});
    await session.login(url: 'https://shop.test', gate: '', login: 'a', password: 'b');
    session.api.extraHeaders['X-POS-User'] = 'cashier';
    await session.logout();
    expect(session.signedIn, false);
    expect(session.api.extraHeaders, isEmpty);
    expect(storage.secrets['token'], isNull);
    expect(server.calls('POST', '/api/mobile/auth/logout').single.headers['Authorization'], 'Bearer T');
  });

  test('بدون إنترنت: يفتح بالصلاحيات المحفوظة', () async {
    final offline = Session(
      api: ApiClient(client: _Offline()),
      storage: storage,
    );
    storage.secrets['token'] = 'T';
    storage.values['admin_role'] = 'staff';
    await offline.load();
    expect(offline.signedIn, true);
    expect(offline.can('store_status_edit'), false);
  });
}

class _Offline extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => throw http.ClientException('offline');
}
