import 'dart:convert';

import 'package:control_app_admin/core/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'helpers.dart';

void main() {
  group('ApiClient', () {
    test('يضيف /api/mobile ويرسل التوكن واللغة', () async {
      final s = FakeServer()..on('GET', '/api/mobile/dashboard', (_) => {'ok': true});
      final api = ApiClient(client: s.client)
        ..baseUrl = 'https://shop.test'
        ..token = 'abc'
        ..lang = 'en';
      final r = await api.get('dashboard', {'days': 7, 'empty': ''});
      expect(r['ok'], true);
      final req = s.requests.single;
      expect(req.url.toString(), 'https://shop.test/api/mobile/dashboard?days=7');
      expect(req.headers['Authorization'], 'Bearer abc');
      expect(req.headers['X-Admin-Token'], 'abc');
      expect(req.headers['Accept-Language'], 'en');
    });

    test('يرفض الروابط غير الآمنة http', () async {
      final api = ApiClient(client: FakeServer().client)..baseUrl = 'http://shop.test';
      expect(() => api.get('info'), throwsA(isA<ApiException>()));
      expect(ApiClient.isSecure('https://topadstore.com'), true);
      expect(ApiClient.isSecure('http://topadstore.com'), false);
      expect(ApiClient.isSecure('http://localhost:8000'), true);
    });

    test('normalizeBase يضيف https ويحذف الشرطة الأخيرة', () {
      expect(ApiClient.normalizeBase(' topadstore.com/ '), 'https://topadstore.com');
      expect(ApiClient.normalizeBase('https://a.com//'), 'https://a.com');
    });

    test('رسالة الخطأ من الخادم + انتهاء الجلسة', () async {
      final s = FakeServer()
        ..on('POST', '/api/mobile/admin/orders/5/status', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"الحالة غير صحيحة","code":"validation","fields":{"status":["x"]}}}'), 422))
        ..on('GET', '/api/mobile/dashboard', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"expired","code":"unauthenticated"}}'), 401));
      var expired = 0;
      final api = ApiClient(client: s.client, onUnauthorized: () => expired++)
        ..baseUrl = 'https://shop.test'
        ..token = 't';
      try {
        await api.post('admin/orders/5/status', {'status': 'bad'});
        fail('should throw');
      } on ApiException catch (e) {
        expect(e.status, 422);
        expect(e.message, 'الحالة غير صحيحة');
        expect(e.fields?['status'], isNotNull);
      }
      await expectLater(api.get('dashboard'), throwsA(isA<ApiException>()));
      expect(expired, 1);
    });

    test('absolute للصور', () {
      final api = ApiClient()..baseUrl = 'https://shop.test';
      expect(api.absolute('/uploads/a.jpg'), 'https://shop.test/uploads/a.jpg');
      expect(api.absolute('https://cdn/x.png'), 'https://cdn/x.png');
      expect(api.absolute(null), '');
    });

    test('متجر غير محدّث (419 أو مسار غير موجود) يعطي رسالة واضحة', () async {
      final s = FakeServer()
        ..on('POST', '/api/mobile/auth/login', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"انتهت صلاحية الصفحة. حدّثها وحاول مرة أخرى.","code":"csrf"}}'), 419))
        ..on('GET', '/api/mobile/info', (_) => http.Response.bytes(utf8.encode('{"error":{"message":"المسار غير موجود."}}'), 404));
      final api = ApiClient(client: s.client)..baseUrl = 'https://shop.test';
      for (final f in [() => api.post('auth/login', {}), () => api.get('info')]) {
        try {
          await f();
          fail('should throw');
        } on ApiException catch (e) {
          expect(e.message, ApiClient.outdatedStoreMessage);
        }
      }
    });
  });
}
