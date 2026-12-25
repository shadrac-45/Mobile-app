import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/features/onboarding/onboarding_flow_screen.dart';
import 'package:ember_bank/features/onboarding/onboarding_models.dart';

class _MemStorage extends TokenStorage {
  String? access;
  String? refresh;
  String? preferredAccountType;
  BiometricAccountConfig? bioConfig;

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
  Future<bool> isBiometricPromptDismissed(String userId) async => false;

  @override
  Future<void> savePreferredAccountType(String accountType) async {
    preferredAccountType = accountType;
  }

  @override
  Future<String?> readPreferredAccountType() async => preferredAccountType;

  @override
  Future<String> getOrCreateDeviceFingerprint() async => 'fp-onboarding-test';
}

class _FakeBiometricService extends BiometricAuthService {
  @override
  Future<BiometricCapabilities> checkCapabilities() async =>
      const BiometricCapabilities(
        isDeviceSupported: true,
        canCheckBiometrics: true,
        enrolledTypes: [BiometricType.fingerprint],
      );
}

class _FakeOnboardingApi extends ApiClient {
  _FakeOnboardingApi({required _MemStorage storage}) : super(storage: storage);

  Map<String, dynamic>? lastRegisterBody;
  Map<String, dynamic>? lastVerifyBody;

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    bool auth = true,
    String? idempotencyKey,
  }) async {
    if (path == '/v1/auth/register') {
      lastRegisterBody = Map<String, dynamic>.from(data as Map);
      return {'registration_challenge_id': 'chal-123'};
    }
    if (path == '/v1/auth/register/verify') {
      lastVerifyBody = Map<String, dynamic>.from(data as Map);
      return {
        'access_token': 'acc-new',
        'refresh_token': 'ref-new',
        'user': {
          'id': 'u-new',
          'full_name': 'Ama Mensah',
          'mobile_number': '0241234567',
          'region': 'Greater Accra',
        },
      };
    }
    return {};
  }

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async {
    if (path == '/v1/dev/otp-inbox') {
      return [
        {
          'challenge_id': 'chal-123',
          'mobile_number': '0241234567',
          'otp_code': '654321',
          'purpose': 'REGISTER',
        },
      ];
    }
    if (path == '/v1/me') {
      return {
        'id': 'u-new',
        'full_name': 'Ama Mensah',
        'mobile_number': '0241234567',
        'email': 'ama@example.com',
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
    if (path == '/v1/accounts') {
      return [
        {
          'id': 'acct-new',
          'account_number_masked': '•••• 8899',
          'available_balance_pesewas': 0,
        },
      ];
    }
    return {};
  }
}

Widget _wrapWithRouter({
  required _MemStorage storage,
  required _FakeOnboardingApi api,
  required Widget child,
}) {
  final router = GoRouter(
    initialLocation: '/register',
    routes: [
      GoRoute(path: '/register', builder: (_, _) => child),
      GoRoute(
        path: '/sign-in',
        builder: (_, _) => const Scaffold(body: Text('Sign In Route')),
      ),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: Text('Dashboard Route')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage),
      biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
      apiClientProvider.overrideWithValue(api),
    ],
    child: MaterialApp.router(theme: EmberTheme.light(), routerConfig: router),
  );
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  test(
    'isWeakDemoPin rejects weak/common/year PINs and accepts strong PIN',
    () {
      expect(isWeakDemoPin('1234'), isTrue);
      expect(isWeakDemoPin('0000'), isTrue);
      expect(isWeakDemoPin('1111'), isTrue);
      expect(isWeakDemoPin('2025'), isTrue);
      expect(isWeakDemoPin('123'), isTrue);
      expect(isWeakDemoPin('7391'), isFalse);
    },
  );

  testWidgets(
    'Stage 0 Welcome shows branding, ETA, Start, and Return to Login',
    (tester) async {
      final storage = _MemStorage();
      final api = _FakeOnboardingApi(storage: storage);

      await tester.pumpWidget(
        _wrapWithRouter(
          storage: storage,
          api: api,
          child: const OnboardingFlowScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Welcome to Ember Bank'), findsOneWidget);
      expect(find.textContaining('3–5 minutes'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('onboarding-start-button')),
        findsOneWidget,
      );
      expect(find.text('Return to Login'), findsOneWidget);

      await _tapVisible(tester, find.text('Return to Login'));
      expect(find.text('Sign In Route'), findsOneWidget);
    },
  );

  testWidgets(
    'Full 10-stage onboarding enforces validation, edit loop, Act 843 minimal backend payload, and success screen',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _MemStorage();
      final api = _FakeOnboardingApi(storage: storage);

      await tester.pumpWidget(
        _wrapWithRouter(
          storage: storage,
          api: api,
          child: const OnboardingFlowScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Stage 0 -> Stage 1
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('onboarding-start-button')),
      );
      expect(find.text('Step 1 of 8'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('ob-first-name')),
        'Ama',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ob-last-name')),
        'Mensah',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('ob-dob')));
      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(
        find.byKey(const ValueKey('ob-address')),
        '14 Independence Ave',
      );
      await tester.enterText(find.byKey(const ValueKey('ob-city')), 'Accra');
      await _tapVisible(tester, find.text('Continue'));

      // Stage 2: Contact & simulated email/phone OTP
      expect(find.text('Step 2 of 8'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('ob-mobile')),
        '0241234567',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ob-email')),
        'ama@example.com',
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-send-email-otp')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-verify-email-otp')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-send-phone-otp')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-verify-phone-otp')),
      );
      await _tapVisible(tester, find.text('Continue'));

      // Stage 3: Identity verification (Ghana Card, simulated capture)
      expect(find.text('Step 3 of 8'), findsOneWidget);
      expect(find.text('Ghana Card'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('ob-id-number')),
        'GHA-123456789-0',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('ob-capture-doc')));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-capture-selfie')),
      );
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-verify-id-success')),
      );
      expect(find.text('Verification successful'), findsOneWidget);
      await _tapVisible(tester, find.text('Continue'));

      // Stage 4: Employment & profile
      expect(find.text('Step 4 of 8'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('ob-occupation')),
        'Software Engineer',
      );
      await _tapVisible(tester, find.text('Continue'));

      // Stage 5: Security setup — rejects weak PIN 1234 first
      expect(find.text('Step 5 of 8'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('ob-password')),
        'StrongPass!23',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ob-confirm-password')),
        'StrongPass!23',
      );
      await tester.enterText(find.byKey(const ValueKey('ob-pin')), '1234');
      await tester.enterText(
        find.byKey(const ValueKey('ob-confirm-pin')),
        '1234',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ob-answer-1')),
        'Bingo',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ob-answer-2')),
        'GCTU Primary',
      );
      await _tapVisible(tester, find.text('Continue'));
      expect(find.textContaining('stronger PIN'), findsOneWidget);

      // Verify security answer field is obscured (masked)
      final answerField = tester.widget<TextField>(
        find.byKey(const ValueKey('ob-answer-1')),
      );
      expect(answerField.obscureText, isTrue);

      // Replace with strong PIN
      await tester.enterText(find.byKey(const ValueKey('ob-pin')), '7391');
      await tester.enterText(
        find.byKey(const ValueKey('ob-confirm-pin')),
        '7391',
      );
      await _tapVisible(tester, find.text('Continue'));

      // Stage 6: Account preferences (GHS default)
      expect(find.text('Step 6 of 8'), findsOneWidget);
      expect(find.textContaining('GHS'), findsOneWidget);
      await _tapVisible(tester, find.text('Continue'));

      // Stage 7: Terms & Consent (unchecked by default)
      expect(find.text('Step 7 of 8'), findsOneWidget);
      final cb = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('ob-terms-checkbox')),
      );
      expect(cb.value, isFalse);
      await _tapVisible(tester, find.text('Continue'));
      expect(
        find.text(
          'Please accept the Terms, Privacy Notice, and data processing consent to continue.',
        ),
        findsOneWidget,
      );

      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-terms-checkbox')),
      );
      await _tapVisible(tester, find.text('Continue'));

      // Stage 8: Final Review — test Edit shortcut returning directly to Review
      expect(find.text('Step 8 of 8'), findsOneWidget);
      expect(find.text('Edit'), findsNWidgets(6));
      await _tapVisible(tester, find.text('Edit').first);
      expect(find.text('Step 1 of 8'), findsOneWidget);
      expect(find.text('Save & Return to Review'), findsOneWidget);
      await _tapVisible(tester, find.text('Save & Return to Review'));
      expect(find.text('Step 8 of 8'), findsOneWidget);

      // Complete Registration
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('ob-complete-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Verify minimal backend payload ONLY (Ghana Data Protection Act, Act 843)
      final reg = api.lastRegisterBody;
      expect(reg, isNotNull);
      expect(
        reg!.keys.toSet(),
        equals({
          'full_name',
          'mobile_number',
          'region',
          'consent_accepted',
          'pin',
          'device_fingerprint',
          'device_name',
        }),
      );
      expect(reg['full_name'], 'Ama Mensah');
      expect(reg['mobile_number'], '0241234567');
      expect(reg['consent_accepted'], isTrue);
      expect(reg['pin'], '7391');
      // Explicitly verify NO sensitive/KYC fields left the device.
      expect(reg.containsKey('id_number'), isFalse);
      expect(reg.containsKey('ghana_card'), isFalse);
      expect(reg.containsKey('password'), isFalse);
      expect(reg.containsKey('security_questions'), isFalse);
      expect(reg.containsKey('email'), isFalse);
      expect(api.lastVerifyBody?['otp_code'], '654321');
      expect(storage.preferredAccountType, 'Savings account (Simulated)');

      // Stage 9: Account Creation Success Screen
      expect(find.text('Welcome, Ama!'), findsOneWidget);
      expect(find.text('•••• 8899'), findsOneWidget);
      expect(find.text('Opening balance'), findsOneWidget);
      expect(find.textContaining('0.00'), findsOneWidget);
      expect(find.textContaining('1,000'), findsNothing);
      expect(find.textContaining('Demonstration Account'), findsOneWidget);

      await _tapVisible(tester, find.byKey(const ValueKey('ob-go-dashboard')));
      expect(find.text('Dashboard Route'), findsOneWidget);
    },
  );
}
