import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'store.dart';

/// Encrypted with a key held by the Android Keystore.
class SecureStorage implements KeyValue {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}
