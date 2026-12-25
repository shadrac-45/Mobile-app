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

  Future<BiometricAccountConfig?> readBiometricConfig() async {
    final enabled = (await _storage.read(key: _bioEnabledKey)) == 'true';
    final userId = await _storage.read(key: _bioUserIdKey);
    final fullName = await _storage.read(key: _bioFullNameKey);
    final mobile = await _storage.read(key: _bioMobileKey);
    final refresh = await _storage.read(key: _bioRefreshKey);
    if (!enabled ||
        userId == null ||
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
    await _storage.write(key: _bioEnabledKey, value: 'true');
    await _storage.write(key: _bioUserIdKey, value: userId);
    await _storage.write(key: _bioFullNameKey, value: fullName);
    await _storage.write(key: _bioMobileKey, value: mobileNumber);
    await _storage.write(key: _bioRefreshKey, value: refreshToken);
  }

  Future<void> clearBiometricConfig() async {
    await _storage.delete(key: _bioEnabledKey);
    await _storage.delete(key: _bioUserIdKey);
    await _storage.delete(key: _bioFullNameKey);
    await _storage.delete(key: _bioMobileKey);
    await _storage.delete(key: _bioRefreshKey);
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
    final normalized = AppConfig.normalizeBaseUrl(url);
    if (normalized.isEmpty) {
      await _storage.delete(key: _apiBaseUrlKey);
    } else {
      await _storage.write(key: _apiBaseUrlKey, value: normalized);
    }
  }
}
