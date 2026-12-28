import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:uuid/uuid.dart';

/// Encrypted binding associating biometric login with one specific Ember Bank account.
/// Never stores raw PINs or biometric templates (OS handles biometric data).
class BiometricAccountConfig {
  const BiometricAccountConfig({
    required this.enabled,
    required this.userId,
    required this.fullName,
    required this.mobileNumber,
    required this.refreshToken,
  });

  final bool enabled;
  final String userId;
  final String fullName;
  final String mobileNumber;
  final String refreshToken;

  String get maskedMobile {
    final cleaned = mobileNumber.trim();
    if (cleaned.length <= 4) return cleaned;
    return '•••• ${cleaned.substring(cleaned.length - 4)}';
  }
}

class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _accessKey = 'ember_access_token';
  static const _refreshKey = 'ember_refresh_token';
  static const _deviceFpKey = 'ember_device_fingerprint';
  static const _apiBaseUrlKey = 'ember_api_base_url';

  static const _bioEnabledKey = 'ember_bio_enabled';
  static const _bioUserIdKey = 'ember_bio_user_id';
  static const _bioFullNameKey = 'ember_bio_full_name';
  static const _bioMobileKey = 'ember_bio_mobile';
  static const _bioRefreshKey = 'ember_bio_refresh_token';
  static const _bioPromptDismissedKey = 'ember_bio_prompt_dismissed_user';
  static const _selectedAccountTypeKey = 'ember_selected_account_type';

  final FlutterSecureStorage _storage;
  String? _cachedDeviceFingerprint;
  String? _cachedCustomApiBaseUrl;
  bool _customUrlLoaded = false;

  Future<String?> readAccessToken() => _storage.read(key: _accessKey);

  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await Future.wait([
      _storage.write(key: _accessKey, value: accessToken),
      _storage.write(key: _refreshKey, value: refreshToken),
    ]);
  }

  Future<void> clearTokens() async {
    await Future.wait([
      _storage.delete(key: _accessKey),
      _storage.delete(key: _refreshKey),
    ]);
  }

  Future<BiometricAccountConfig?> readBiometricConfig() async {
    final enabled = (await _storage.read(key: _bioEnabledKey)) == 'true';
    if (!enabled) return null;
    final values = await Future.wait([
      _storage.read(key: _bioUserIdKey),
      _storage.read(key: _bioFullNameKey),
      _storage.read(key: _bioMobileKey),
      _storage.read(key: _bioRefreshKey),
    ]);
    final userId = values[0];
    final fullName = values[1];
    final mobile = values[2];
    final refresh = values[3];
    if (userId == null ||
        userId.isEmpty ||
        refresh == null ||
        refresh.isEmpty) {
      return null;
    }
    return BiometricAccountConfig(
      enabled: true,
      userId: userId,
      fullName: fullName ?? 'Ember Bank Customer',
      mobileNumber: mobile ?? '',
      refreshToken: refresh,
    );
  }

  Future<void> saveBiometricConfig({
    required String userId,
    required String fullName,
    required String mobileNumber,
    required String refreshToken,
  }) async {
    await Future.wait([
      _storage.write(key: _bioEnabledKey, value: 'true'),
      _storage.write(key: _bioUserIdKey, value: userId),
      _storage.write(key: _bioFullNameKey, value: fullName),
      _storage.write(key: _bioMobileKey, value: mobileNumber),
      _storage.write(key: _bioRefreshKey, value: refreshToken),
    ]);
  }

  Future<void> clearBiometricConfig() async {
    await Future.wait([
      _storage.delete(key: _bioEnabledKey),
      _storage.delete(key: _bioUserIdKey),
      _storage.delete(key: _bioFullNameKey),
      _storage.delete(key: _bioMobileKey),
      _storage.delete(key: _bioRefreshKey),
    ]);
  }

  Future<void> markBiometricPromptDismissed(String userId) async {
    await _storage.write(key: _bioPromptDismissedKey, value: userId);
  }

  Future<bool> isBiometricPromptDismissed(String userId) async {
    final dismissed = await _storage.read(key: _bioPromptDismissedKey);
    return dismissed == userId;
  }

  Future<void> savePreferredAccountType(String accountTypeLabel) async {
    await _storage.write(key: _selectedAccountTypeKey, value: accountTypeLabel);
  }

  Future<String?> readPreferredAccountType() =>
      _storage.read(key: _selectedAccountTypeKey);

  Future<String> getOrCreateDeviceFingerprint() async {
    final cached = _cachedDeviceFingerprint;
    if (cached != null && cached.isNotEmpty) return cached;
    final existing = await _storage.read(key: _deviceFpKey);
    if (existing != null && existing.isNotEmpty) {
      _cachedDeviceFingerprint = existing;
      return existing;
    }
    final generated = 'android-${const Uuid().v4()}';
    await _storage.write(key: _deviceFpKey, value: generated);
    _cachedDeviceFingerprint = generated;
    return generated;
  }

  Future<String?> readCustomApiBaseUrl() async {
    if (_customUrlLoaded) return _cachedCustomApiBaseUrl;
    _cachedCustomApiBaseUrl = await _storage.read(key: _apiBaseUrlKey);
    _customUrlLoaded = true;
    return _cachedCustomApiBaseUrl;
  }

  Future<void> saveCustomApiBaseUrl(String url) async {
    final normalized = AppConfig.normalizeBaseUrl(url);
    if (normalized.isEmpty) {
      _cachedCustomApiBaseUrl = null;
      _customUrlLoaded = true;
      await _storage.delete(key: _apiBaseUrlKey);
    } else {
      _cachedCustomApiBaseUrl = normalized;
      _customUrlLoaded = true;
      await _storage.write(key: _apiBaseUrlKey, value: normalized);
    }
  }
}
