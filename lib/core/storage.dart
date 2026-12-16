import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// التخزين: التوكن ورمز الجهاز الموثوق في Keychain (مشفّر)، والإعدادات العادية في SharedPreferences
abstract class AppStorage {
  Future<String?> readSecret(String key);
  Future<void> writeSecret(String key, String? value);
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceStorage implements AppStorage {
  static const _ios = IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device, synchronizable: false);

  /// المكان القديم المشترك: إذا ثبّت نسخة ثانية من التطبيق (شركة ثانية) بنفس شهادة التوقيع،
  /// كان التطبيقان يقرآن ويمسحان نفس التوكن، فالخروج من واحد يُخرج الثاني.
  static const _legacy = FlutterSecureStorage(iOptions: _ios);
  static const _secretKeys = ['token', 'device_id', 'trust_token'];

  Future<FlutterSecureStorage>? _box;
  Future<FlutterSecureStorage> get _secure => _box ??= _open();

  /// لكل تطبيق مكان خاص في Keychain باسم عشوائي محفوظ في إعدادات التطبيق نفسه (لا تُشارك بين التطبيقات).
  Future<FlutterSecureStorage> _open() async {
    final p = await SharedPreferences.getInstance();
    var ns = p.getString('keychain_ns') ?? '';
    if (ns.isNotEmpty) {
      return FlutterSecureStorage(
        iOptions: IOSOptions(accountName: ns, accessibility: _ios.accessibility, synchronizable: false),
      );
    }
    final upgrade = p.getKeys().isNotEmpty; // تحديث لنسخة مثبتة: ننقل الجلسة حتى لا يحتاج دخول من جديد
    final r = Random.secure();
    ns = 'topad_admin_${List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join()}';
    final box = FlutterSecureStorage(
      iOptions: IOSOptions(accountName: ns, accessibility: _ios.accessibility, synchronizable: false),
    );
    if (upgrade) {
      for (final k in _secretKeys) {
        try {
          final v = await _legacy.read(key: k);
          if (v != null) await box.write(key: k, value: v);
        } catch (_) {}
      }
    }
    await p.setString('keychain_ns', ns);
    return box;
  }

  @override
  Future<String?> readSecret(String key) async => (await _secure).read(key: key);

  @override
  Future<void> writeSecret(String key, String? value) async {
    final s = await _secure;
    value == null ? await s.delete(key: key) : await s.write(key: key, value: value);
  }

  @override
  Future<String?> read(String key) async => (await SharedPreferences.getInstance()).getString(key);

  @override
  Future<void> write(String key, String? value) async {
    final p = await SharedPreferences.getInstance();
    value == null ? await p.remove(key) : await p.setString(key, value);
  }
}

/// للاختبارات
class MemoryStorage implements AppStorage {
  final Map<String, String> secrets = {};
  final Map<String, String> values = {};

  @override
  Future<String?> readSecret(String key) async => secrets[key];

  @override
  Future<void> writeSecret(String key, String? value) async => value == null ? secrets.remove(key) : secrets[key] = value;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async => value == null ? values.remove(key) : values[key] = value;
}
