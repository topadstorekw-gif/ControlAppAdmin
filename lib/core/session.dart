import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api_client.dart';
import 'storage.dart';
import 'theme.dart';

/// حالة التطبيق: المتجر، المدير المسجّل وصلاحياته، اللغة
class Session extends ChangeNotifier {
  Session({required this.api, required this.storage}) {
    api.onUnauthorized = () => expire();
  }

  final ApiClient api;
  final AppStorage storage;

  static const defaultStore = 'https://topadstore.com';
  static const appVersion = '1.0.0';

  bool ready = false;
  Map<String, dynamic>? admin;
  Map<String, dynamic> permissions = {};
  Locale locale = const Locale('ar');
  String font = AppFont.defaultId;
  ThemeMode themeMode = ThemeMode.system;
  String storeUrl = defaultStore;
  String gate = '';
  String deviceId = '';
  String? sessionExpiredMessage;

  bool get signedIn => api.token != null && admin != null;
  String get role => (admin?['role'] ?? 'staff').toString();
  bool can(String perm) => permissions[perm] == true;

  Future<void> load() async {
    storeUrl = await storage.read('store_url') ?? defaultStore;
    gate = await storage.read('gate') ?? '';
    final lang = await storage.read('lang');
    locale = Locale(lang == 'en' ? 'en' : 'ar');
    font = AppFont.of(await storage.read('font')).id;
    themeMode = switch (await storage.read('theme')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    deviceId = await storage.readSecret('device_id') ?? '';
    if (deviceId.isEmpty) {
      final r = Random.secure();
      deviceId = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
      await storage.writeSecret('device_id', deviceId);
    }
    api.baseUrl = storeUrl;
    api.lang = locale.languageCode;
    api.token = await storage.readSecret('token');
    if (api.token != null) {
      try {
        final me = await api.get('auth/me');
        _setAdmin(me);
      } on ApiException catch (e) {
        if (e.isAuth) {
          await _clear();
        } else {
          // بدون إنترنت: نفتح بالبيانات المحفوظة ونعيد المحاولة لاحقاً
          admin = {'name': await storage.read('admin_name') ?? '', 'role': await storage.read('admin_role') ?? 'staff'};
          permissions = _cachedPerms(await storage.read('admin_role') ?? 'staff');
        }
      }
    }
    ready = true;
    notifyListeners();
  }

  Future<void> setLocale(String code) async {
    locale = Locale(code);
    api.lang = code;
    await storage.write('lang', code);
    notifyListeners();
  }

  Future<void> setFont(String id) async {
    font = AppFont.of(id).id;
    await storage.write('font', font);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    await storage.write('theme', m.name);
    notifyListeners();
  }

  /// يرجع null عند الدخول، أو {pending, email_hint} عند طلب رمز التحقق
  Future<Map<String, dynamic>?> login({required String url, required String gate, required String login, required String password, String deviceName = 'iPhone'}) async {
    storeUrl = ApiClient.normalizeBase(url);
    this.gate = gate.trim().replaceAll('/', '');
    api.baseUrl = storeUrl;
    api.token = null;
    final res = await api.post('auth/login', {
      'login': login.trim(),
      'password': password,
      if (this.gate.isNotEmpty) 'gate': this.gate,
      'device_id': deviceId,
      'device_name': deviceName,
      'platform': 'ios',
      'app_version': appVersion,
      'trust_token': await storage.readSecret('trust_token') ?? '',
    });
    await storage.write('store_url', storeUrl);
    await storage.write('gate', this.gate);
    if (res['two_factor'] == true) return res;
    await _complete(res);
    return null;
  }

  Future<void> verify(String pending, String code, {String deviceName = 'iPhone'}) async {
    final res = await api.post('auth/verify', {'pending': pending, 'code': code, 'device_id': deviceId, 'device_name': deviceName, 'platform': 'ios', 'app_version': appVersion});
    await _complete(res);
  }

  Future<void> resend(String pending) => api.post('auth/resend', {'pending': pending});

  Future<void> _complete(Map<String, dynamic> res) async {
    api.token = res['token'] as String;
    await storage.writeSecret('token', api.token);
    if (res['trust_token'] is String) await storage.writeSecret('trust_token', res['trust_token'] as String);
    _setAdmin(res);
    sessionExpiredMessage = null;
    notifyListeners();
  }

  void _setAdmin(Map<String, dynamic> res) {
    admin = Map<String, dynamic>.from(res['admin'] as Map);
    permissions = Map<String, dynamic>.from((res['permissions'] ?? {}) as Map);
    storage.write('admin_name', admin?['name']?.toString());
    storage.write('admin_role', admin?['role']?.toString());
  }

  Future<void> refreshMe() async {
    final me = await api.get('auth/me');
    _setAdmin(me);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('auth/logout');
    } catch (_) {}
    await _clear();
    notifyListeners();
  }

  Future<void> expire() async {
    if (api.token == null) return;
    await _clear();
    sessionExpiredMessage = 'انتهت الجلسة. سجّل الدخول من جديد.';
    notifyListeners();
  }

  Future<void> _clear() async {
    api.token = null;
    api.extraHeaders.clear(); // جلسة الكاشير (X-POS-User) تنتهي مع الخروج

    admin = null;
    permissions = {};
    await storage.writeSecret('token', null);
  }

  static Map<String, dynamic> _cachedPerms(String role) {
    final manage = role == 'owner' || role == 'manager';
    return {
      'role': role,
      'orders_view': true,
      'orders_status': true,
      'orders_edit': manage,
      'orders_delete': manage,
      'products_view': true,
      'products_edit': manage,
      'stock_edit': manage,
      'customers_view': true,
      'customers_edit': manage,
      'reviews_view': true,
      'reviews_manage': manage,
      'settings_view': true,
      'settings_edit': manage,
      'payments_edit': manage,
      'store_status_edit': manage,
      'notifications_manage': manage,
      'app_push_send': manage,
      'activity_view': manage,
      'security_manage': role == 'owner',
      'backups': role == 'owner',
      'apns_manage': role == 'owner',
      'system_migrate': role == 'owner',
    };
  }
}
