import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api_client.dart';

/// إشعارات الآيفون (APNs) عبر جسر أصلي في AppDelegate.swift:
/// يطلب الإذن، يستلم رمز الجهاز ويرسله للمتجر، ويفتح القسم المرتبط عند الضغط على الإشعار
class PushService extends ChangeNotifier {
  PushService(this.api, {MethodChannel? channel}) : _ch = channel ?? const MethodChannel('com.topadstore.admin/push') {
    _ch.setMethodCallHandler(_onNative);
  }

  final ApiClient api;
  final MethodChannel _ch;

  String? token;
  String env = 'production';
  String permission = 'unknown'; // granted | denied | notDetermined | unknown
  bool registered = false;
  bool serverReady = false;
  Map<String, bool> prefs = {for (final e in events) e: true};
  String? error;

  static const events = ['order_new', 'order_status', 'order_updated', 'low_stock', 'review_new', 'pos_sale', 'pos_alert'];

  /// عند الضغط على إشعار: يُستدعى مع بيانات الإشعار (type, order_id, product_id, review_id, sale_id)
  void Function(Map<String, dynamic> data)? onOpen;

  /// إشعار وصل والتطبيق مفتوح
  void Function(String title, String body, Map<String, dynamic> data)? onForeground;

  Map<String, dynamic>? _pendingOpen;

  Future<dynamic> _onNative(MethodCall call) async {
    final args = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : <String, dynamic>{};
    switch (call.method) {
      case 'onToken':
        token = args['token']?.toString();
        env = args['env']?.toString() == 'sandbox' ? 'sandbox' : 'production';
        await syncToken();
      case 'onTokenError':
        error = args['error']?.toString();
        notifyListeners();
      case 'onNotificationTap':
        _open(Map<String, dynamic>.from((args['data'] ?? {}) as Map));
      case 'onForeground':
        onForeground?.call(args['title']?.toString() ?? '', args['body']?.toString() ?? '', Map<String, dynamic>.from((args['data'] ?? {}) as Map));
    }
    return null;
  }

  void _open(Map<String, dynamic> data) {
    if (onOpen != null) {
      onOpen!(data);
    } else {
      _pendingOpen = data;
    }
  }

  /// بعد الدخول: إن ضغط المدير على إشعار والتطبيق مغلق نفتح القسم الآن
  Future<void> attach(void Function(Map<String, dynamic>) open) async {
    onOpen = open;
    try {
      final initial = await _ch.invokeMethod<Map>('getInitialNotification');
      if (initial != null) _pendingOpen ??= Map<String, dynamic>.from(initial);
    } on MissingPluginException {
      // بيئة الاختبار
    } on PlatformException {
      //
    }
    if (_pendingOpen != null) {
      final d = _pendingOpen!;
      _pendingOpen = null;
      open(d);
    }
  }

  Future<void> refreshPermission() async {
    try {
      permission = await _ch.invokeMethod<String>('getPermission') ?? 'unknown';
      if (permission == 'granted') await _ch.invokeMethod('register');
    } on MissingPluginException {
      permission = 'unknown';
    } on PlatformException {
      permission = 'unknown';
    }
    notifyListeners();
  }

  /// يطلب الإذن من المستخدم (مرة واحدة من iOS) ثم يسجّل الجهاز لدى APNs
  Future<bool> requestPermission() async {
    try {
      final ok = await _ch.invokeMethod<bool>('requestPermission') ?? false;
      permission = ok ? 'granted' : 'denied';
      notifyListeners();
      return ok;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<void> setBadge(int n) async {
    try {
      await _ch.invokeMethod('setBadge', {'count': n});
    } catch (_) {}
  }

  /// يرسل رمز الجهاز للمتجر (بعد الدخول، وعند تغيّر الرمز)
  Future<void> syncToken() async {
    if (api.token == null || token == null) {
      notifyListeners();
      return;
    }
    try {
      final r = await api.post('device', {'apns_token': token, 'apns_env': env});
      _apply(r);
    } on ApiException catch (e) {
      error = e.message;
    }
    notifyListeners();
  }

  Future<void> loadFromMe(Map<String, dynamic> me) async {
    final p = me['push'];
    if (p is Map) _apply(Map<String, dynamic>.from(p));
    notifyListeners();
  }

  Future<String> savePrefs(Map<String, bool> next) async {
    final r = await api.post('device', {'prefs': next});
    _apply(r);
    notifyListeners();
    return r['message']?.toString() ?? '';
  }

  Future<String> test() async => (await api.post('push/test'))['message']?.toString() ?? '';

  void _apply(Map<String, dynamic> r) {
    if (r['prefs'] is Map) {
      prefs = {for (final e in events) e: (r['prefs'] as Map)[e] != false};
    }
    if (r.containsKey('registered')) registered = r['registered'] == true;
    if (r.containsKey('server_ready')) serverReady = r['server_ready'] == true;
  }
}
