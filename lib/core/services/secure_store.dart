import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'app_logger.dart';

/// Keys used with [SecureStore].
abstract final class SecureKeys {
  /// Uid of the account the local data was last linked to (guest → account).
  static const String linkedUid = 'linked_uid';
}

/// Small encrypted key/value store (Android Keystore backed) for opaque
/// references and tokens. Never stores raw purchase tokens or passwords.
abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
  Future<void> delete(String key);
  Future<void> deleteAll();
}

class FlutterSecureStore implements SecureStore {
  FlutterSecureStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(storageNamespace: 'daylight_secure'),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      AppLogger.warning('Secure storage read failed.', e);
      return null;
    }
  }

  @override
  Future<void> write(String key, String? value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}

/// In-memory store (tests, platforms without a keystore).
class MemorySecureStore implements SecureStore {
  final Map<String, String> _values = {};
  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
  @override
  Future<void> delete(String key) async => _values.remove(key);
  @override
  Future<void> deleteAll() async => _values.clear();
}
