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
  static const _secure = FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device, synchronizable: false));

  @override
  Future<String?> readSecret(String key) => _secure.read(key: key);

  @override
  Future<void> writeSecret(String key, String? value) => value == null ? _secure.delete(key: key) : _secure.write(key: key, value: value);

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
