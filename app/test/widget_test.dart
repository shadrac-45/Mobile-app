import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ember_bank/app.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/features/auth/splash_screen.dart';

class _FakeTokenStorage extends TokenStorage {
  String? _access;
  String? _refresh;
  String? _baseUrl;

  @override
  Future<String?> readAccessToken() async => _access;

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
  }

  @override
  Future<String> getOrCreateDeviceFingerprint() async => 'test-device-fp';

  @override
  Future<String?> readCustomApiBaseUrl() async => _baseUrl;

  @override
  Future<void> saveCustomApiBaseUrl(String url) async => _baseUrl = url;
}

void main() {
  testWidgets('EmberBankApp launches into SplashScreen then transitions to Sign In', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
        ],
        child: const EmberBankApp(),
      ),
    );
    await tester.pump();
    // Opening splash animation renders immediately with official Ember Bank branding.
    expect(find.byType(SplashScreen), findsOneWidget);

    // Advance past the 2.7s splash sequence + 120ms auth check + 420ms fade transition.
    await tester.pump(const Duration(milliseconds: 2800));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Sign in to continue'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Create an Account'), findsOneWidget);
  });
}
