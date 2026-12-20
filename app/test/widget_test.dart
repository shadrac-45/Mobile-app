import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_bank/app.dart';
import 'package:nova_bank/core/providers.dart';
import 'package:nova_bank/core/storage/token_storage.dart';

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
  testWidgets('NovaBankApp renders sign-in screen cleanly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
        ],
        child: const NovaBankApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Nova Bank'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Create Account'), findsOneWidget);
  });
}
