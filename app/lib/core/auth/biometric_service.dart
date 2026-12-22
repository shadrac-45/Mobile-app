import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Describes device biometric hardware and enrollment state.
class BiometricCapabilities {
  const BiometricCapabilities({
    required this.isDeviceSupported,
    required this.canCheckBiometrics,
    required this.enrolledTypes,
  });

  final bool isDeviceSupported;
  final bool canCheckBiometrics;
  final List<BiometricType> enrolledTypes;

  bool get hasHardware => isDeviceSupported || canCheckBiometrics;
  bool get hasEnrolledBiometrics => enrolledTypes.isNotEmpty;
  bool get isAvailable => hasHardware && hasEnrolledBiometrics;

  bool get hasFace => enrolledTypes.contains(BiometricType.face);
  bool get hasFingerprint =>
      enrolledTypes.contains(BiometricType.fingerprint) ||
      enrolledTypes.contains(BiometricType.strong) ||
      enrolledTypes.contains(BiometricType.weak);

  String get friendlyLabel {
    if (hasFace && hasFingerprint) return 'Fingerprint or Face ID';
    if (hasFace) return 'Face ID';
    if (hasFingerprint) return 'Fingerprint';
    return 'Biometrics';
  }

  String get statusDescription {
    if (!hasHardware) {
      return 'Biometric hardware is unavailable on this device. Use your mobile number and PIN.';
    }
    if (!hasEnrolledBiometrics) {
      return 'No fingerprint or face biometric is enrolled in your device settings.';
    }
    return '$friendlyLabel is supported and ready on this device.';
  }
}

enum BiometricAuthOutcome {
  authenticated,
  failed,
  canceled,
  notEnrolled,
  notSupported,
  lockedOut,
  error,
}

extension BiometricAuthOutcomeMessage on BiometricAuthOutcome {
  String get userMessage => switch (this) {
        BiometricAuthOutcome.authenticated => 'Biometric verification succeeded.',
        BiometricAuthOutcome.failed =>
          'Biometric verification did not match. Please try again or sign in with your PIN.',
        BiometricAuthOutcome.canceled =>
          'Biometric verification was cancelled. You can retry or sign in with your PIN.',
        BiometricAuthOutcome.notEnrolled =>
          'No biometrics are enrolled on this device. Enrol a fingerprint or face in device settings, or sign in with your PIN.',
        BiometricAuthOutcome.notSupported =>
          'Biometric authentication is not available on this device. Please sign in with your PIN.',
        BiometricAuthOutcome.lockedOut =>
          'Biometric authentication is temporarily locked due to too many attempts. Please sign in with your PIN.',
        BiometricAuthOutcome.error =>
          'Unable to complete biometric authentication. Please try again or use your PIN.',
      };
}

/// Delegates biometric verification strictly to the operating system via
/// `local_auth`. Ember Bank never stores fingerprint or face templates.
class BiometricAuthService {
  BiometricAuthService([LocalAuthentication? auth])
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  Future<BiometricCapabilities> checkCapabilities() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      final enrolled = canCheck
          ? await _auth.getAvailableBiometrics()
          : const <BiometricType>[];
      return BiometricCapabilities(
        isDeviceSupported: supported,
        canCheckBiometrics: canCheck,
        enrolledTypes: enrolled,
      );
    } on LocalAuthException {
      return const BiometricCapabilities(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledTypes: [],
      );
    } on PlatformException {
      return const BiometricCapabilities(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledTypes: [],
      );
    }
  }

  Future<BiometricAuthOutcome> authenticate({required String reason}) async {
    try {
      final caps = await checkCapabilities();
      if (!caps.hasHardware) return BiometricAuthOutcome.notSupported;
      if (!caps.hasEnrolledBiometrics) return BiometricAuthOutcome.notEnrolled;

      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      return ok
          ? BiometricAuthOutcome.authenticated
          : BiometricAuthOutcome.failed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback =>
          BiometricAuthOutcome.canceled,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet =>
          BiometricAuthOutcome.notEnrolled,
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          BiometricAuthOutcome.notSupported,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          BiometricAuthOutcome.lockedOut,
        _ => BiometricAuthOutcome.error,
      };
    } on PlatformException {
      return BiometricAuthOutcome.error;
    }
  }
}
