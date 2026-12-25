import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/sign_in_screen.dart';
import 'package:ember_bank/features/home/home_screen.dart';
import 'package:ember_bank/features/settings/settings_screen.dart';

class _MemStorage extends TokenStorage {
  String? access;
  String? refresh;
  BiometricAccountConfig? bioConfig;
  String? dismissedUser;

  @override
  Future<String?> readAccessToken() async => access;
  @override
  Future<String?> readRefreshToken() async => refresh;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    access = null;
    refresh = null;
  }

  @override
  Future<BiometricAccountConfig?> readBiometricConfig() async => bioConfig;

  @override
  Future<void> saveBiometricConfig({
    required String userId,
    required String fullName,
    required String mobileNumber,
    required String refreshToken,
  }) async {
    bioConfig = BiometricAccountConfig(
      enabled: true,
      userId: userId,
      fullName: fullName,
      mobileNumber: mobileNumber,
      refreshToken: refreshToken,
    );
  }

  @override
  Future<void> clearBiometricConfig() async => bioConfig = null;

  @override
  Future<void> markBiometricPromptDismissed(String userId) async =>
      dismissedUser = userId;

  @override
  Future<bool> isBiometricPromptDismissed(String userId) async =>
      dismissedUser == userId;

  @override
  Future<String> getOrCreateDeviceFingerprint() async => 'fp-test';
}

class _FakeBiometricService extends BiometricAuthService {
  _FakeBiometricService({
    required this.caps,
    this.nextOutcome = BiometricAuthOutcome.authenticated,
  });

  BiometricCapabilities caps;
  BiometricAuthOutcome nextOutcome;
  int authenticateCalls = 0;

  @override
  Future<BiometricCapabilities> checkCapabilities() async => caps;

  @override
  Future<BiometricAuthOutcome> authenticate({required String reason}) async {
    authenticateCalls++;
    return nextOutcome;
  }
}

class _FakeApi extends ApiClient {
  _FakeApi({
    required this.storageRef,
    this.meUserId = 'u-alex',
    this.meName = 'Alex Mensah',
  }) : super(storage: storageRef);

  final _MemStorage storageRef;
  String meUserId;
  String meName;
  int refreshCalls = 0;

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
    if (path == '/v1/me') {
      return {
        'id': meUserId,
        'full_name': meName,
        'mobile_number': '0245550101',
        'email': 'alex@emberbank.demo',
        'region': 'Greater Accra',
        'preferences': {
          'theme': 'light',
          'text_scale': '1',
          'reduce_transparency': false,
          'reduce_motion': true,
          'hide_balance_on_signin': false,
          'alerts_enabled': true,
        },
      };
    }
    if (path == '/v1/accounts') return [];
    if (path == '/v1/transactions') return {'items': []};
    if (path == '/v1/alerts') return {'items': []};
    return {};
  }

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    bool auth = true,
    String? idempotencyKey,
  }) async {
    if (path == '/v1/auth/refresh') {
      refreshCalls++;
      return {
        'access_token': 'new-access-token',
        'refresh_token': 'new-refresh-token',
      };
    }
    return {};
  }
}

const _supportedCaps = BiometricCapabilities(
  isDeviceSupported: true,
  canCheckBiometrics: true,
  enrolledTypes: [BiometricType.fingerprint],
);

const _unsupportedCaps = BiometricCapabilities(
  isDeviceSupported: false,
  canCheckBiometrics: false,
  enrolledTypes: [],
);

void main() {
  test('1. Successful biometric sign-in opens the exact bound account', () async {
    final storage = _MemStorage()
      ..bioConfig = const BiometricAccountConfig(
        enabled: true,
        userId: 'u-alex',
        fullName: 'Alex Mensah',
        mobileNumber: '0245550101',
        refreshToken: 'old-refresh',
      );
    final bio = _FakeBiometricService(
      caps: _supportedCaps,
      nextOutcome: BiometricAuthOutcome.authenticated,
    );
    final api = _FakeApi(storageRef: storage);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(bio),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(authControllerProvider.notifier);
    await notifier.restoreSession();
    // Must not auto-authenticate silently before OS prompt.
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);

    final res = await notifier.signInWithBiometrics();
    expect(res.success, isTrue);
    expect(bio.authenticateCalls, 1);
    expect(api.refreshCalls, 1);
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(container.read(authControllerProvider).profile?.id, 'u-alex');
    expect(storage.bioConfig?.refreshToken, 'new-refresh-token');
  });

  test('2. Failed biometric auth refuses login and returns clear message', () async {
    final storage = _MemStorage()
      ..bioConfig = const BiometricAccountConfig(
        enabled: true,
        userId: 'u-alex',
        fullName: 'Alex Mensah',
        mobileNumber: '0245550101',
        refreshToken: 'old-refresh',
      );
    final bio = _FakeBiometricService(
      caps: _supportedCaps,
      nextOutcome: BiometricAuthOutcome.failed,
    );
    final api = _FakeApi(storageRef: storage);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(bio),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final res = await container.read(authControllerProvider.notifier).signInWithBiometrics();
    expect(res.success, isFalse);
    expect(res.outcome, BiometricAuthOutcome.failed);
    expect(res.errorMessage, contains('did not match'));
    expect(api.refreshCalls, 0);
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);
  });

  test('3. Cancelled biometric auth does not call refresh or authenticate', () async {
    final storage = _MemStorage()
      ..bioConfig = const BiometricAccountConfig(
        enabled: true,
        userId: 'u-alex',
        fullName: 'Alex Mensah',
        mobileNumber: '0245550101',
        refreshToken: 'old-refresh',
      );
    final bio = _FakeBiometricService(
      caps: _supportedCaps,
      nextOutcome: BiometricAuthOutcome.canceled,
    );
    final api = _FakeApi(storageRef: storage);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(bio),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final res = await container.read(authControllerProvider.notifier).signInWithBiometrics();
    expect(res.success, isFalse);
    expect(res.outcome, BiometricAuthOutcome.canceled);
    expect(res.errorMessage, contains('cancelled'));
    expect(api.refreshCalls, 0);
  });

  test('4. Account mismatch guard refuses login and clears stale binding', () async {
    final storage = _MemStorage()
      ..bioConfig = const BiometricAccountConfig(
        enabled: true,
        userId: 'u-alex',
        fullName: 'Alex Mensah',
        mobileNumber: '0245550101',
        refreshToken: 'old-refresh',
      );
    final bio = _FakeBiometricService(caps: _supportedCaps);
    final api = _FakeApi(
      storageRef: storage,
      meUserId: 'u-different-person',
      meName: 'Wrong User',
    );
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(bio),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final res = await container.read(authControllerProvider.notifier).signInWithBiometrics();
    expect(res.success, isFalse);
    expect(res.errorMessage, contains('mismatch'));
    expect(storage.bioConfig, isNull);
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);
  });

  testWidgets('5. Unsupported device hides biometric button and disables toggle in Settings', (tester) async {
    final storage = _MemStorage();
    final bio = _FakeBiometricService(caps: _unsupportedCaps);
    final api = _FakeApi(storageRef: storage);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(bio),
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: EmberTheme.light(),
          home: const SignInScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('biometric-login-button')), findsNothing);
    // Normal mobile + PIN fallback always present.
    expect(find.text('Sign In'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(bio),
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: EmberTheme.light(),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final sw = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('settings-biometric-switch')),
    );
    expect(sw.onChanged, isNull);
    expect(find.textContaining('unavailable'), findsOneWidget);
  });

  testWidgets('6. SignInScreen shows biometric button when enabled and handles failure with Retry', (tester) async {
    final storage = _MemStorage()
      ..bioConfig = const BiometricAccountConfig(
        enabled: true,
        userId: 'u-alex',
        fullName: 'Alex Mensah',
        mobileNumber: '0245550101',
        refreshToken: 'old-refresh',
      );
    final bio = _FakeBiometricService(
      caps: _supportedCaps,
      nextOutcome: BiometricAuthOutcome.failed,
    );
    final api = _FakeApi(storageRef: storage);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(bio),
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: EmberTheme.light(),
          home: const SignInScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byKey(const ValueKey('biometric-login-button')), findsOneWidget);
    expect(find.text('Sign in with Fingerprint'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('biometric-login-button')));
    await tester.tap(find.byKey(const ValueKey('biometric-login-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.textContaining('did not match'), findsOneWidget);
    expect(find.text('Try biometric again'), findsOneWidget);
  });

  testWidgets('7. HomeScreen shows optional enable biometric prompt and respects Maybe later', (tester) async {
    final storage = _MemStorage()
      ..access = 'acc'
      ..refresh = 'ref';
    final bio = _FakeBiometricService(caps: _supportedCaps);
    final api = _FakeApi(storageRef: storage);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(bio),
          apiClientProvider.overrideWithValue(api),
          authControllerProvider.overrideWith(() => _PromptAuthController()),
        ],
        child: MaterialApp(
          theme: EmberTheme.light(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.text('Would you like to enable biometric login for faster and more secure access?'),
      findsOneWidget,
    );
    expect(find.text('Enable biometric login'), findsOneWidget);
    expect(find.text('Maybe later'), findsOneWidget);

    await tester.tap(find.text('Maybe later'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Enable biometric login'), findsNothing);
  });

  test('8. Enable requires OS verification and Disable clears binding immediately', () async {
    final storage = _MemStorage()
      ..access = 'acc'
      ..refresh = 'ref-123';
    final bio = _FakeBiometricService(
      caps: _supportedCaps,
      nextOutcome: BiometricAuthOutcome.canceled,
    );
    final api = _FakeApi(storageRef: storage);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(bio),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(authControllerProvider.notifier);
    await notifier.restoreSession();

    // Cancelled enable must NOT save binding.
    final canceled = await notifier.enableBiometricLogin();
    expect(canceled, BiometricAuthOutcome.canceled);
    expect(storage.bioConfig, isNull);

    // Succeeding enable saves binding.
    bio.nextOutcome = BiometricAuthOutcome.authenticated;
    final ok = await notifier.enableBiometricLogin();
    expect(ok, BiometricAuthOutcome.authenticated);
    expect(storage.bioConfig?.userId, 'u-alex');

    // Disabling clears binding immediately.
    await notifier.disableBiometricLogin();
    expect(storage.bioConfig, isNull);
    expect(container.read(authControllerProvider).biometricEnabled, isFalse);
  });
}

class _PromptAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        initialized: true,
        isAuthenticated: true,
        biometricCapabilities: _supportedCaps,
        shouldPromptEnableBiometrics: true,
      );
}
