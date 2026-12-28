import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/features/auth/auth_models.dart';

class BiometricSignInResult {
  const BiometricSignInResult({
    required this.success,
    this.outcome,
    this.errorMessage,
  });

  final bool success;
  final BiometricAuthOutcome? outcome;
  final String? errorMessage;
}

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
    this.biometricCapabilities,
    this.biometricEnabled = false,
    this.biometricUserId,
    this.biometricUserName,
    this.biometricMobileMasked,
    this.shouldPromptEnableBiometrics = false,
    this.sessionPendingOnlineVerification = false,
  });

  final bool initialized;
  final bool isAuthenticated;
  final CustomerProfile? profile;
  final ThemeMode themeMode;
  final String textScale;
  final bool reduceTransparency;
  final bool reduceMotion;
  final bool hideBalanceOnSignin;
  final BiometricCapabilities? biometricCapabilities;
  final bool biometricEnabled;
  final String? biometricUserId;
  final String? biometricUserName;
  final String? biometricMobileMasked;
  final bool shouldPromptEnableBiometrics;
  final bool sessionPendingOnlineVerification;

  bool get biometricAvailable => biometricCapabilities?.isAvailable ?? false;

  bool get canUseBiometricSignIn =>
      biometricEnabled &&
      biometricUserId != null &&
      biometricUserId!.isNotEmpty &&
      biometricAvailable;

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
    BiometricCapabilities? biometricCapabilities,
    bool? biometricEnabled,
    String? biometricUserId,
    String? biometricUserName,
    String? biometricMobileMasked,
    bool clearBiometricBinding = false,
    bool? shouldPromptEnableBiometrics,
    bool? sessionPendingOnlineVerification,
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
      biometricCapabilities:
          biometricCapabilities ?? this.biometricCapabilities,
      biometricEnabled:
          clearBiometricBinding ? false : (biometricEnabled ?? this.biometricEnabled),
      biometricUserId:
          clearBiometricBinding ? null : (biometricUserId ?? this.biometricUserId),
      biometricUserName: clearBiometricBinding
          ? null
          : (biometricUserName ?? this.biometricUserName),
      biometricMobileMasked: clearBiometricBinding
          ? null
          : (biometricMobileMasked ?? this.biometricMobileMasked),
      shouldPromptEnableBiometrics:
          shouldPromptEnableBiometrics ?? this.shouldPromptEnableBiometrics,
      sessionPendingOnlineVerification: sessionPendingOnlineVerification ??
          this.sessionPendingOnlineVerification,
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
  BiometricAuthService get _biometrics => ref.read(biometricServiceProvider);

  Future<void> refreshBiometricCapabilities() async {
    final caps = await _biometrics.checkCapabilities();
    final bioConfig = await ref.read(tokenStorageProvider).readBiometricConfig();
    state = state.copyWith(
      biometricCapabilities: caps,
      biometricEnabled: bioConfig?.enabled ?? false,
      biometricUserId: bioConfig?.userId,
      biometricUserName: bioConfig?.fullName,
      biometricMobileMasked: bioConfig?.maskedMobile,
      clearBiometricBinding: bioConfig == null,
    );
  }

  Future<void> restoreSession() async {
    final storage = ref.read(tokenStorageProvider);
    // Warm up server URL discovery and device fingerprint cache while splash runs.
    unawaited(_api.warmUp().catchError((Object _) => null));
    unawaited(
      storage.getOrCreateDeviceFingerprint().catchError((Object _) => ''),
    );

    final startup = await Future.wait<Object?>([
      _biometrics.checkCapabilities(),
      storage.readBiometricConfig(),
    ]);
    final caps = startup[0] as BiometricCapabilities;
    final bioConfig = startup[1] as dynamic;

    // When biometric login is enabled for a saved account, do not silently
    // bypass the lock screen — require Biometrics or PIN on Sign In.
    if (bioConfig != null && bioConfig.enabled == true) {
      state = state.copyWith(
        initialized: true,
        isAuthenticated: false,
        biometricCapabilities: caps,
        biometricEnabled: true,
        biometricUserId: bioConfig.userId as String?,
        biometricUserName: bioConfig.fullName as String?,
        biometricMobileMasked: bioConfig.maskedMobile as String?,
      );
      return;
    }

    final token = await storage.readAccessToken();
    if (token == null || token.isEmpty) {
      state = state.copyWith(
        initialized: true,
        isAuthenticated: false,
        biometricCapabilities: caps,
        clearBiometricBinding: true,
      );
      return;
    }
    try {
      final data = await _api.get('/v1/me') as Map<String, dynamic>;
      _applyProfile(
        CustomerProfile.fromJson(data),
        initialized: true,
        isAuthenticated: true,
      );
      state = state.copyWith(
        biometricCapabilities: caps,
        sessionPendingOnlineVerification: false,
      );
    } on ApiException catch (e) {
      if (e.isAuthRejected) {
        await storage.clearTokens();
        state = state.copyWith(
          initialized: true,
          isAuthenticated: false,
          clearProfile: true,
          biometricCapabilities: caps,
          sessionPendingOnlineVerification: false,
        );
      } else {
        // Offline, DNS drop, or temporary 5xx restart: keep stored tokens intact
        // and re-verify automatically when connectivity returns.
        state = state.copyWith(
          initialized: true,
          isAuthenticated: false,
          biometricCapabilities: caps,
          sessionPendingOnlineVerification: true,
        );
      }
    }
  }

  /// Re-validates the stored session automatically when network connectivity returns.
  Future<void> onNetworkRestored() async {
    if (state.isAuthenticated) {
      try {
        await refreshProfile();
      } on ApiException catch (e) {
        if (e.isAuthRejected) {
          await ref.read(tokenStorageProvider).clearTokens();
          state = state.copyWith(
            isAuthenticated: false,
            clearProfile: true,
            sessionPendingOnlineVerification: false,
          );
        }
      }
      return;
    }
    if (state.sessionPendingOnlineVerification) {
      await restoreSession();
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
    await _saveAuthSession(body, evaluateBiometricPrompt: true);
    return const SignInResult(otpRequired: false);
  }

  Future<BiometricAuthOutcome> enableBiometricLogin() async {
    final profile = state.profile;
    final storage = ref.read(tokenStorageProvider);
    final refreshToken = await storage.readRefreshToken();
    if (profile == null || refreshToken == null || refreshToken.isEmpty) {
      return BiometricAuthOutcome.error;
    }

    final caps = await _biometrics.checkCapabilities();
    state = state.copyWith(biometricCapabilities: caps);
    if (!caps.hasHardware) return BiometricAuthOutcome.notSupported;
    if (!caps.hasEnrolledBiometrics) return BiometricAuthOutcome.notEnrolled;

    final outcome = await _biometrics.authenticate(
      reason: 'Verify your identity to enable biometric login for Ember Bank',
    );
    if (outcome != BiometricAuthOutcome.authenticated) {
      return outcome;
    }

    await storage.saveBiometricConfig(
      userId: profile.id,
      fullName: profile.fullName,
      mobileNumber: profile.mobileNumber,
      refreshToken: refreshToken,
    );
    try {
      await _api.patch(
        '/v1/auth/devices/current/biometric',
        data: {'enabled': true},
      );
    } catch (_) {
      // Non-blocking device-preference sync.
    }
    state = state.copyWith(
      biometricEnabled: true,
      biometricUserId: profile.id,
      biometricUserName: profile.fullName,
      biometricMobileMasked: _maskMobile(profile.mobileNumber),
      shouldPromptEnableBiometrics: false,
    );
    return BiometricAuthOutcome.authenticated;
  }

  Future<void> disableBiometricLogin() async {
    final storage = ref.read(tokenStorageProvider);
    final hasSession = (await storage.readAccessToken())?.isNotEmpty == true;
    await storage.clearBiometricConfig();
    if (hasSession) {
      try {
        await _api.patch(
          '/v1/auth/devices/current/biometric',
          data: {'enabled': false},
        );
      } catch (_) {
        // Non-blocking device-preference sync.
      }
    }
    state = state.copyWith(
      clearBiometricBinding: true,
      shouldPromptEnableBiometrics: false,
    );
  }

  Future<void> dismissBiometricPrompt() async {
    final userId = state.profile?.id;
    if (userId != null && userId.isNotEmpty) {
      await ref.read(tokenStorageProvider).markBiometricPromptDismissed(userId);
    }
    state = state.copyWith(shouldPromptEnableBiometrics: false);
  }

  Future<BiometricSignInResult> signInWithBiometrics() async {
    final storage = ref.read(tokenStorageProvider);
    final config = await storage.readBiometricConfig();
    if (config == null || !config.enabled) {
      return const BiometricSignInResult(
        success: false,
        outcome: BiometricAuthOutcome.error,
        errorMessage:
            'Biometric login is not enabled yet. Sign in with your mobile number and PIN.',
      );
    }

    final caps = await _biometrics.checkCapabilities();
    state = state.copyWith(biometricCapabilities: caps);
    if (!caps.hasHardware) {
      return BiometricSignInResult(
        success: false,
        outcome: BiometricAuthOutcome.notSupported,
        errorMessage: BiometricAuthOutcome.notSupported.userMessage,
      );
    }
    if (!caps.hasEnrolledBiometrics) {
      return BiometricSignInResult(
        success: false,
        outcome: BiometricAuthOutcome.notEnrolled,
        errorMessage: BiometricAuthOutcome.notEnrolled.userMessage,
      );
    }

    // Must verify with device OS FIRST — never call network on failure/cancel.
    final outcome = await _biometrics.authenticate(
      reason: 'Authenticate to sign in to Ember Bank (${config.fullName})',
    );
    if (outcome != BiometricAuthOutcome.authenticated) {
      return BiometricSignInResult(
        success: false,
        outcome: outcome,
        errorMessage: outcome.userMessage,
      );
    }

    try {
      final refreshed = await _api.post(
        '/v1/auth/refresh',
        auth: false,
        data: {'refresh_token': config.refreshToken},
      ) as Map<String, dynamic>;

      final newAccess = refreshed['access_token']?.toString() ?? '';
      final newRefresh = refreshed['refresh_token']?.toString() ?? '';
      if (newAccess.isEmpty || newRefresh.isEmpty) {
        throw const ApiException(
          statusCode: 401,
          code: 'INVALID_SESSION',
          title: 'Session expired',
          detail: 'Please sign in with your mobile number and PIN.',
        );
      }

      await storage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );

      final meData = await _api.get('/v1/me') as Map<String, dynamic>;
      final profile = CustomerProfile.fromJson(meData);

      // Guard: ensure biometric session strictly matches the bound account.
      if (profile.id != config.userId) {
        await storage.clearTokens();
        await storage.clearBiometricConfig();
        state = state.copyWith(
          isAuthenticated: false,
          clearProfile: true,
          clearBiometricBinding: true,
        );
        return const BiometricSignInResult(
          success: false,
          outcome: BiometricAuthOutcome.error,
          errorMessage:
              'Account mismatch detected. Biometric login has been reset — please sign in with your PIN.',
        );
      }

      await storage.saveBiometricConfig(
        userId: profile.id,
        fullName: profile.fullName,
        mobileNumber: profile.mobileNumber,
        refreshToken: newRefresh,
      );

      _applyProfile(
        profile,
        initialized: true,
        isAuthenticated: true,
      );
      state = state.copyWith(
        biometricEnabled: true,
        biometricUserId: profile.id,
        biometricUserName: profile.fullName,
        biometricMobileMasked: _maskMobile(profile.mobileNumber),
        shouldPromptEnableBiometrics: false,
      );
      return const BiometricSignInResult(
        success: true,
        outcome: BiometricAuthOutcome.authenticated,
      );
    } on ApiException catch (e) {
      await storage.clearTokens();
      if (e.statusCode == 401 || e.statusCode == 403) {
        await storage.clearBiometricConfig();
        state = state.copyWith(
          clearBiometricBinding: true,
          isAuthenticated: false,
          clearProfile: true,
        );
        return const BiometricSignInResult(
          success: false,
          outcome: BiometricAuthOutcome.error,
          errorMessage:
              'Your biometric session has expired. Please sign in with your mobile number and PIN to re-enable it.',
        );
      }
      return BiometricSignInResult(
        success: false,
        outcome: BiometricAuthOutcome.error,
        errorMessage: e.detail,
      );
    }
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
    bool promptBiometricsLater = true,
  }) async {
    final body = await _api.post(
      '/v1/auth/register/verify',
      auth: false,
      data: {'challenge_id': challengeId, 'otp_code': otpCode},
    ) as Map<String, dynamic>;
    await _saveAuthSession(
      body,
      evaluateBiometricPrompt: promptBiometricsLater,
    );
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
    await _saveAuthSession(body, evaluateBiometricPrompt: true);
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
    final bioConfig = await storage.readBiometricConfig();
    final keepBioBinding =
        !allDevices && bioConfig != null && bioConfig.enabled;

    if (!keepBioBinding) {
      try {
        await _api.post('/v1/auth/sign-out', data: {'all_devices': allDevices});
      } on ApiException {
        // Ignore network/expiry errors on sign-out and clear local credentials.
      }
      await storage.clearTokens();
      if (allDevices) {
        await storage.clearBiometricConfig();
        state = state.copyWith(
          initialized: true,
          isAuthenticated: false,
          clearProfile: true,
          clearBiometricBinding: true,
          shouldPromptEnableBiometrics: false,
        );
        return;
      }
    } else {
      // Lock the active session locally while preserving the encrypted
      // biometric refresh token so the user can re-authenticate via OS prompt.
      await storage.clearTokens();
    }

    state = state.copyWith(
      initialized: true,
      isAuthenticated: false,
      clearProfile: true,
      shouldPromptEnableBiometrics: false,
    );
  }

  Future<void> _saveAuthSession(
    Map<String, dynamic> body, {
    required bool evaluateBiometricPrompt,
  }) async {
    final storage = ref.read(tokenStorageProvider);
    final accessToken = body['access_token'].toString();
    final refreshToken = body['refresh_token'].toString();
    final profile = CustomerProfile.fromJson(body['user'] as Map<String, dynamic>);

    final persisted = await Future.wait<Object?>([
      storage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      ),
      storage.readBiometricConfig(),
    ]);
    final existingBio = persisted[1] as dynamic;
    if (existingBio != null && existingBio.userId != profile.id) {
      // Never leave another account's biometric binding active.
      await storage.clearBiometricConfig();
      state = state.copyWith(clearBiometricBinding: true);
    } else if (existingBio != null && existingBio.userId == profile.id) {
      await storage.saveBiometricConfig(
        userId: profile.id,
        fullName: profile.fullName,
        mobileNumber: profile.mobileNumber,
        refreshToken: refreshToken,
      );
      state = state.copyWith(
        biometricEnabled: true,
        biometricUserId: profile.id,
        biometricUserName: profile.fullName,
        biometricMobileMasked: _maskMobile(profile.mobileNumber),
      );
    }

    final caps =
        state.biometricCapabilities ?? await _biometrics.checkCapabilities();
    var prompt = false;
    if (evaluateBiometricPrompt && caps.isAvailable) {
      final boundForThisUser =
          existingBio != null && existingBio.userId == profile.id;
      final dismissed = await storage.isBiometricPromptDismissed(profile.id);
      prompt = !boundForThisUser && !dismissed;
    }

    _applyProfile(
      profile,
      initialized: true,
      isAuthenticated: true,
    );
    state = state.copyWith(
      biometricCapabilities: caps,
      shouldPromptEnableBiometrics: prompt,
    );
  }

  static String _maskMobile(String mobile) {
    final cleaned = mobile.trim();
    if (cleaned.length <= 4) return cleaned;
    return '•••• ${cleaned.substring(cleaned.length - 4)}';
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
