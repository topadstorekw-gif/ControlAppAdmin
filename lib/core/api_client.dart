import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// خطأ من الخادم برسالة جاهزة للعرض (الخادم يرجع الرسائل بالعربي)
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.code, this.fields, this.data = const {}});

  final String message;
  final int status;
  final String? code;
  final Map<String, dynamic>? fields;

  /// كل ما في error من الخادم (مثل key و stock مع option_stock_changed)
  final Map<String, dynamic> data;

  bool get isAuth => status == 401;
  bool get isForbidden => status == 403;
  bool get isNetwork => status == 0;

  @override
  String toString() => message;
}

/// اتصال HTTPS بواجهات المتجر: /api/mobile/* بتوكن Bearer
class ApiClient {
  ApiClient({http.Client? client, this.onUnauthorized}) : _client = client ?? http.Client();

  final http.Client _client;
  String baseUrl = '';
  String? token;
  String lang = 'ar';
  void Function()? onUnauthorized;

  /// رؤوس إضافية (مثل X-POS-User لجلسة الكاشير في نقطة البيع)
  final Map<String, String> extraHeaders = {};

  static const timeout = Duration(seconds: 25);

  /// يقبل https فقط (http مسموح فقط للتطوير المحلي)
  static String normalizeBase(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    s = s.replaceAll(RegExp(r'/+$'), '');
    return s;
  }

  static bool isSecure(String base) {
    final u = Uri.tryParse(base);
    if (u == null) return false;
    if (u.scheme == 'https') return true;
    return u.scheme == 'http' && (u.host == 'localhost' || u.host == '127.0.0.1' || u.host == '10.0.2.2');
  }

  Uri uri(String path, [Map<String, dynamic>? query]) {
    final p = path.startsWith('/') ? path : '/api/mobile/$path';
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) q[k] = v.toString();
    });
    return Uri.parse('$baseUrl$p').replace(queryParameters: q.isEmpty ? null : q);
  }

  /// رابط كامل لصورة أو ملف من المتجر (uploads/.. أو رابط كامل)
  String absolute(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return '$baseUrl/${path.replaceFirst(RegExp(r'^/+'), '')}';
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json; charset=utf-8',
    'Accept-Language': lang,
    'X-Requested-With': 'ControlAppAdmin',
    if (token != null) 'Authorization': 'Bearer $token',
    'X-Admin-Token': ?token,
    ...extraHeaders,
  };

  Future<Map<String, dynamic>> get(String path, [Map<String, dynamic>? query]) => _send('GET', path, query: query);

  /// تحميل ملف (مثل الفاتورة PDF) بنفس التوكن ورسائل الأخطاء العربية
  Future<Uint8List> getBytes(String path, [Map<String, dynamic>? query]) async {
    if (baseUrl.isEmpty) throw ApiException('اكتب رابط المتجر أولاً.');
    if (!isSecure(baseUrl)) throw ApiException('يجب أن يبدأ رابط المتجر بـ https:// لحماية بياناتك.');
    final req = http.Request('GET', uri(path, query))..headers.addAll({..._headers, 'Accept': 'application/pdf, application/json'});
    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 60)));
    } on TimeoutException {
      throw ApiException('انتهت مهلة الاتصال. تأكد من الإنترنت وحاول مرة أخرى.');
    } on SocketException {
      throw ApiException('لا يوجد اتصال بالإنترنت أو تعذّر الوصول إلى المتجر.');
    } on http.ClientException catch (e) {
      throw ApiException('تعذّر الاتصال: ${e.message}');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return res.bodyBytes;
    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    // الخطأ: JSON أو صفحة HTML عربية فيها السبب
    var msg = _defaultMessage(res.statusCode);
    final body = utf8.decode(res.bodyBytes, allowMalformed: true);
    try {
      final d = jsonDecode(body);
      if (d is Map && d['error'] is Map && d['error']['message'] is String) msg = d['error']['message'] as String;
    } catch (_) {
      final text = body.replaceAll(RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>'), ' ').replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isNotEmpty && text.length < 600) msg = text;
    }
    throw ApiException(msg, status: res.statusCode);
  }

  /// رفع ملف (multipart) — مثل صورة/PDF فاتورة المورد
  Future<Map<String, dynamic>> upload(String path, String field, List<int> bytes, String filename, {Map<String, String>? fields}) => _send(
    'POST',
    path,
    file: http.MultipartFile.fromBytes(field, bytes, filename: filename),
    fields: fields,
  );

  Future<Map<String, dynamic>> post(String path, [Object? body]) => _send('POST', path, body: body);
  Future<Map<String, dynamic>> put(String path, [Object? body]) => _send('PUT', path, body: body);
  Future<Map<String, dynamic>> patch(String path, [Object? body]) => _send('PATCH', path, body: body);
  Future<Map<String, dynamic>> delete(String path, [Object? body]) => _send('DELETE', path, body: body);

  Future<Map<String, dynamic>> _send(String method, String path, {Map<String, dynamic>? query, Object? body, http.MultipartFile? file, Map<String, String>? fields}) async {
    if (baseUrl.isEmpty) throw ApiException('اكتب رابط المتجر أولاً.');
    if (!isSecure(baseUrl)) throw ApiException('يجب أن يبدأ رابط المتجر بـ https:// لحماية بياناتك.');
    final http.BaseRequest req;
    if (file != null) {
      req = http.MultipartRequest(method, uri(path, query))
        ..headers.addAll({..._headers}..remove('Content-Type'))
        ..fields.addAll(fields ?? {})
        ..files.add(file);
    } else {
      req = http.Request(method, uri(path, query))..headers.addAll(_headers);
      if (body != null) (req as http.Request).body = jsonEncode(body);
    }
    http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(file != null ? const Duration(seconds: 90) : timeout));
    } on TimeoutException {
      throw ApiException('انتهت مهلة الاتصال. تأكد من الإنترنت وحاول مرة أخرى.');
    } on SocketException {
      throw ApiException('لا يوجد اتصال بالإنترنت أو تعذّر الوصول إلى المتجر.');
    } on HandshakeException {
      throw ApiException('شهادة الأمان (SSL) للمتجر غير صالحة.');
    } on http.ClientException catch (e) {
      throw ApiException('تعذّر الاتصال: ${e.message}');
    }
    dynamic data;
    try {
      data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (data is Map<String, dynamic>) return data;
      if (data is List) return {'data': data};
      throw ApiException('رد غير متوقع من الخادم. تأكد أن رابط المتجر صحيح وأن المتجر محدّث.', status: res.statusCode);
    }
    final err = data is Map ? data['error'] : null;
    var msg = err is Map && err['message'] is String ? err['message'] as String : (data is Map && data['message'] is String ? data['message'] as String : _defaultMessage(res.statusCode));
    // التطبيق لا يستخدم CSRF؛ 419 أو «المسار غير موجود» يعني أن المتجر لم يُحدَّث بعد بواجهات التطبيق
    final outdated = res.statusCode == 419 || (res.statusCode == 404 && !path.startsWith('/') && !path.startsWith('admin/') && (err is! Map || err['code'] == null));
    if (outdated) msg = outdatedStoreMessage;
    final ex = ApiException(
      msg,
      status: res.statusCode,
      code: err is Map ? err['code']?.toString() : null,
      fields: err is Map && err['fields'] is Map ? Map<String, dynamic>.from(err['fields'] as Map) : null,
      data: err is Map ? Map<String, dynamic>.from(err) : const {},
    );
    if (res.statusCode == 401 && token != null && !path.startsWith('auth/')) onUnauthorized?.call();
    throw ex;
  }

  static const outdatedStoreMessage = 'المتجر غير محدّث بواجهات تطبيق الإدارة. ارفع آخر نسخة من المتجر على السيرفر ثم اضغط «تحديث الآن» في لوحة التحكم على الويب، وبعدها سجّل الدخول من التطبيق.';

  static String _defaultMessage(int status) => switch (status) {
    401 => 'انتهت الجلسة. سجّل الدخول من جديد.',
    403 => 'ليست لديك صلاحية لهذا الإجراء.',
    404 => 'غير موجود. تأكد أن المتجر محدّث بآخر نسخة (واجهات التطبيق).',
    419 => 'انتهت صلاحية الطلب. حاول مرة أخرى.',
    422 => 'تحقق من البيانات المدخلة.',
    429 => 'طلبات كثيرة. انتظر قليلاً ثم حاول.',
    >= 500 => 'خطأ في الخادم. حاول بعد قليل.',
    _ => 'حدث خطأ غير متوقع ($status).',
  };
}
