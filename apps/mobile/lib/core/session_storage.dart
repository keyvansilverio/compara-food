import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abstração de armazenamento de sessão separando segredos/PII de preferências simples.
abstract class SessionStorage {
  Future<String?> readSecure(String key);
  Future<void> writeSecure(String key, String value);
  Future<void> deleteSecure(String key);
  Future<bool?> readBool(String key);
  Future<void> writeBool(String key, bool value);
  Future<void> removeLegacyPref(String key);
}

/// Implementação padrão usando Keychain/Keystore (`FlutterSecureStorage`) para tokens e PII.
class FlutterSessionStorage implements SessionStorage {
  FlutterSessionStorage({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secureStorage;

  @override
  Future<String?> readSecure(String key) => _secureStorage.read(key: key);

  @override
  Future<void> writeSecure(String key, String value) =>
      _secureStorage.write(key: key, value: value);

  @override
  Future<void> deleteSecure(String key) => _secureStorage.delete(key: key);

  @override
  Future<bool?> readBool(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key);
  }

  @override
  Future<void> writeBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  @override
  Future<void> removeLegacyPref(String key) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }
}

/// Armazenamento em memória para testes unitários e de widget sem plugins nativos.
class InMemorySessionStorage implements SessionStorage {
  final Map<String, String> _secure = {};
  final Map<String, bool> _bools = {};

  @override
  Future<String?> readSecure(String key) async => _secure[key];

  @override
  Future<void> writeSecure(String key, String value) async => _secure[key] = value;

  @override
  Future<void> deleteSecure(String key) async => _secure.remove(key);

  @override
  Future<bool?> readBool(String key) async => _bools[key];

  @override
  Future<void> writeBool(String key, bool value) async => _bools[key] = value;

  @override
  Future<void> removeLegacyPref(String key) async {}
}
