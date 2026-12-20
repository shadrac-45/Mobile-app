import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _accessKey = 'nova_access_token';
  static const _refreshKey = 'nova_refresh_token';
  static const _deviceFpKey = 'nova_device_fingerprint';
  static const _apiBaseUrlKey = 'nova_api_base_url';

  final FlutterSecureStorage _storage;

  Future<String?> readAccessToken() => _storage.read(key: _accessKey);

  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
  }

  Future<void> clearTokens() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }

  Future<String> getOrCreateDeviceFingerprint() async {
    final existing = await _storage.read(key: _deviceFpKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final generated = 'android-${const Uuid().v4()}';
    await _storage.write(key: _deviceFpKey, value: generated);
    return generated;
  }

  Future<String?> readCustomApiBaseUrl() => _storage.read(key: _apiBaseUrlKey);

  Future<void> saveCustomApiBaseUrl(String url) async {
    final trimmed = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) {
      await _storage.delete(key: _apiBaseUrlKey);
    } else {
      await _storage.write(key: _apiBaseUrlKey, value: trimmed);
    }
  }
}
