import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_bank/core/network/api_client.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/features/auth/auth_models.dart';

class AuthState {
  const AuthState({
    this.initialized = false,
    this.isAuthenticated = false,
    this.profile,
    this.themeMode = ThemeMode.light,
    this.textScale = '1',
    this.reduceTransparency = false,
    this.reduceMotion = false,
    this.hideBalanceOnSignin = false,
  });

  final bool initialized;
  final bool isAuthenticated;
  final CustomerProfile? profile;
  final ThemeMode themeMode;
  final String textScale;
  final bool reduceTransparency;
  final bool reduceMotion;
  final bool hideBalanceOnSignin;

  AuthState copyWith({
    bool? initialized,
    bool? isAuthenticated,
    CustomerProfile? profile,
    bool clearProfile = false,
    ThemeMode? themeMode,
    String? textScale,
    bool? reduceTransparency,
    bool? reduceMotion,
    bool? hideBalanceOnSignin,
  }) {
    return AuthState(
      initialized: initialized ?? this.initialized,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      profile: clearProfile ? null : (profile ?? this.profile),
      themeMode: themeMode ?? this.themeMode,
      textScale: textScale ?? this.textScale,
      reduceTransparency: reduceTransparency ?? this.reduceTransparency,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      hideBalanceOnSignin: hideBalanceOnSignin ?? this.hideBalanceOnSignin,
    );
  }
}

ThemeMode _parseThemeMode(String value) {
  return switch (value) {
    'dark' => ThemeMode.dark,
    'system' => ThemeMode.system,
    _ => ThemeMode.light,
  };
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(restoreSession);
    return const AuthState();
  }

  ApiClient get _api => ref.read(apiClientProvider);

  Future<void> restoreSession() async {
    final storage = ref.read(tokenStorageProvider);
    final token = await storage.readAccessToken();
    if (token == null || token.isEmpty) {
      state = state.copyWith(initialized: true, isAuthenticated: false);
      return;
    }
    try {
      final data = await _api.get('/v1/me') as Map<String, dynamic>;
      _applyProfile(CustomerProfile.fromJson(data), initialized: true, isAuthenticated: true);
    } on ApiException {
      await storage.clearTokens();
      state = state.copyWith(
        initialized: true,
        isAuthenticated: false,
        clearProfile: true,
      );
    }
  }

  Future<void> refreshProfile() async {
    final data = await _api.get('/v1/me') as Map<String, dynamic>;
    _applyProfile(CustomerProfile.fromJson(data));
  }

  void _applyProfile(
    CustomerProfile profile, {
    bool? initialized,
    bool? isAuthenticated,
  }) {
    state = state.copyWith(
      initialized: initialized,
      isAuthenticated: isAuthenticated,
      profile: profile,
      themeMode: _parseThemeMode(profile.preferences.theme),
      textScale: profile.preferences.textScale,
      reduceTransparency: profile.preferences.reduceTransparency,
      reduceMotion: profile.preferences.reduceMotion,
      hideBalanceOnSignin: profile.preferences.hideBalanceOnSignin,
    );
  }

  Future<SignInResult> signIn({
    required String mobileNumber,
    required String pin,
  }) async {
    final storage = ref.read(tokenStorageProvider);
    final fp = await storage.getOrCreateDeviceFingerprint();
    final res = await _api.postWithStatus(
      '/v1/auth/sign-in',
      data: {
        'mobile_number': mobileNumber,
        'pin': pin,
        'device_fingerprint': fp,
        'device_name': 'Ember Bank Android',
      },
    );
    final body = res.data as Map<String, dynamic>;
    if (res.statusCode == 202 || body['otp_required'] == true) {
      return SignInResult(
        otpRequired: true,
        challengeId: body['challenge_id']?.toString(),
      );
    }
    await _saveAuthSession(body);
    return const SignInResult(otpRequired: false);
  }

  Future<String> register({
    required String fullName,
    required String mobileNumber,
    required String region,
    required String pin,
    required bool consentAccepted,
  }) async {
    final storage = ref.read(tokenStorageProvider);
    final fp = await storage.getOrCreateDeviceFingerprint();
    final body = await _api.post(
      '/v1/auth/register',
      auth: false,
      data: {
        'full_name': fullName,
        'mobile_number': mobileNumber,
        'region': region,
        'consent_accepted': consentAccepted,
        'pin': pin,
        'device_fingerprint': fp,
        'device_name': 'Ember Bank Android',
      },
    ) as Map<String, dynamic>;
    return body['registration_challenge_id'].toString();
  }

  Future<void> verifyRegistrationOtp({
    required String challengeId,
    required String otpCode,
  }) async {
    final body = await _api.post(
      '/v1/auth/register/verify',
      auth: false,
      data: {'challenge_id': challengeId, 'otp_code': otpCode},
    ) as Map<String, dynamic>;
    await _saveAuthSession(body);
  }

  Future<void> verifyDeviceBindOtp({
    required String challengeId,
    required String otpCode,
  }) async {
    final body = await _api.post(
      '/v1/auth/verify-code',
      auth: false,
      data: {'challenge_id': challengeId, 'otp_code': otpCode},
    ) as Map<String, dynamic>;
    await _saveAuthSession(body);
  }

  Future<void> requestPinReset(String mobileNumber) async {
    await _api.post(
      '/v1/auth/pin/reset/request',
      auth: false,
      data: {'mobile_number': mobileNumber},
    );
  }

  Future<String> verifyPinResetOtp({
    required String challengeId,
    required String otpCode,
  }) async {
    final body = await _api.post(
      '/v1/auth/verify-code',
      auth: false,
      data: {'challenge_id': challengeId, 'otp_code': otpCode},
    ) as Map<String, dynamic>;
    return body['reset_token'].toString();
  }

  Future<void> confirmPinReset({
    required String resetToken,
    required String newPin,
  }) async {
    await _api.post(
      '/v1/auth/pin/reset/confirm',
      auth: false,
      data: {'reset_token': resetToken, 'new_pin': newPin},
    );
  }

  Future<String?> fetchLatestDevOtp({String? challengeId, String? mobile}) async {
    final query = <String, dynamic>{};
    if (mobile != null && mobile.isNotEmpty) query['mobile_number'] = mobile;
    final list = await _api.get('/v1/dev/otp-inbox', queryParameters: query, auth: false)
        as List<dynamic>;
    for (final raw in list) {
      final item = raw as Map<String, dynamic>;
      if (challengeId != null && item['challenge_id']?.toString() == challengeId) {
        return item['otp_code']?.toString();
      }
      if (challengeId == null) {
        return item['otp_code']?.toString();
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchLatestDevResetChallenge(String mobile) async {
    final list = await _api.get(
      '/v1/dev/otp-inbox',
      queryParameters: {'mobile_number': mobile},
      auth: false,
    ) as List<dynamic>;
    for (final raw in list) {
      final item = raw as Map<String, dynamic>;
      if (item['purpose'] == 'PIN_RESET') return item;
    }
    return null;
  }

  Future<void> updateSettings(Map<String, dynamic> updates) async {
    final data = await _api.patch(
      '/v1/me/settings',
      data: updates,
    ) as Map<String, dynamic>;
    _applyProfile(CustomerProfile.fromJson(data));
  }

  Future<void> updateTheme(String theme) => updateSettings({'theme': theme});

  Future<void> signOut({bool allDevices = false}) async {
    final storage = ref.read(tokenStorageProvider);
    try {
      await _api.post('/v1/auth/sign-out', data: {'all_devices': allDevices});
    } on ApiException {
      // Ignore network/expiry errors on sign-out and clear local credentials.
    }
    await storage.clearTokens();
    state = state.copyWith(
      initialized: true,
      isAuthenticated: false,
      clearProfile: true,
    );
  }

  Future<void> _saveAuthSession(Map<String, dynamic> body) async {
    final storage = ref.read(tokenStorageProvider);
    await storage.saveTokens(
      accessToken: body['access_token'].toString(),
      refreshToken: body['refresh_token'].toString(),
    );
    _applyProfile(
      CustomerProfile.fromJson(body['user'] as Map<String, dynamic>),
      initialized: true,
      isAuthenticated: true,
    );
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
