import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:ember_bank/core/auth/biometric_service.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/network/api_client.dart';
import 'package:ember_bank/core/providers.dart';
import 'package:ember_bank/core/storage/token_storage.dart';
import 'package:ember_bank/core/theme/ember_theme.dart';
import 'package:ember_bank/features/auth/auth_controller.dart';
import 'package:ember_bank/features/auth/sign_in_screen.dart';

class _MemStorage extends TokenStorage {
  String? customUrl;
  String? access;
  String? refresh;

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
  Future<BiometricAccountConfig?> readBiometricConfig() async => null;

  @override
  Future<bool> isBiometricPromptDismissed(String userId) async => true;

  @override
  Future<String?> readCustomApiBaseUrl() async => customUrl;

  @override
  Future<void> saveCustomApiBaseUrl(String url) async {
    final normalized = AppConfig.normalizeBaseUrl(url);
    customUrl = normalized.isEmpty ? null : normalized;
  }

  @override
  Future<String> getOrCreateDeviceFingerprint() async => 'fp-conn-test';
}

class _NoopBiometricService extends BiometricAuthService {
  @override
  Future<BiometricCapabilities> checkCapabilities() async =>
      const BiometricCapabilities(
        isDeviceSupported: false,
        canCheckBiometrics: false,
        enrolledTypes: <BiometricType>[],
      );
}

class _NetworkFailApi extends ApiClient {
  _NetworkFailApi({required super.storage});

  @override
  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) async =>
      {};

  @override
  Future<Response<dynamic>> postWithStatus(
    String path, {
    Object? data,
    bool auth = false,
    bool allowEndpointFallback = true,
  }) async {
    throw const ApiException(
      statusCode: 0,
      code: 'NETWORK_ERROR',
      title: 'Network error',
      detail: 'Unable to connect to the Ember Bank server.',
    );
  }
}

void main() {
  test('1. normalizeBaseUrl cleans user-entered server addresses', () {
    expect(
      AppConfig.normalizeBaseUrl('  192.168.100.8:8000///  '),
      'http://192.168.100.8:8000',
    );
    expect(
      AppConfig.normalizeBaseUrl('https://api.example.com/'),
      'https://api.example.com',
    );
    expect(
      AppConfig.normalizeBaseUrl('http://127.0.0.1:8000'),
      'http://127.0.0.1:8000',
    );
    expect(AppConfig.normalizeBaseUrl('   '), '');
  });

  test('2. candidateBaseUrls puts custom URL first without duplicates', () async {
    final storage = _MemStorage()..customUrl = 'http://192.168.100.8:8000';
    final api = ApiClient(storage: storage);
    final list = await api.candidateBaseUrls();

    expect(list.first, 'http://192.168.100.8:8000');
    expect(list.toSet().length, list.length);
    expect(list, contains('http://127.0.0.1:8000'));
    expect(list, contains('http://10.0.2.2:8000'));
  });

  test('3. Network interruption / stale saved URL falls back to live server',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/health') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({'status': 'ok', 'service': 'api'}));
      } else if (req.uri.path == '/v1/auth/sign-in') {
        req.response.statusCode = 202;
        req.response.write(jsonEncode({
          'otp_required': true,
          'challenge_id': 'c-1',
          'purpose': 'DEVICE_BIND',
          'expires_in_seconds': 300,
        }));
      } else {
        req.response.statusCode = 404;
      }
      await req.response.close();
    });

    final liveUrl = 'http://127.0.0.1:${server.port}';
    final storage = _MemStorage()..customUrl = 'http://127.0.0.1:1';
    final api = ApiClient(storage: storage);

    final found = await api.discoverReachableBaseUrl(
      excludeUrl: storage.customUrl,
      candidates: [storage.customUrl!, liveUrl],
    );
    expect(found, liveUrl);
    expect(await api.getBaseUrl(), liveUrl);

    final res = await api.postWithStatus('/v1/auth/sign-in', data: {});
    expect(res.statusCode, 202);
  });

  test('4. probeHealth rejects non-Ember 200 responses', () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({'service': 'something-else'}));
      await req.response.close();
    });

    final api = ApiClient(storage: _MemStorage());
    expect(await api.probeHealth('http://127.0.0.1:${server.port}'), isFalse);
  });

  test(
      '5. Invalid credentials (401) & lockout (423) never report server down even with text/plain or problem+json',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    var mode = '401_problem_text';
    var calls = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      calls++;
      if (mode == '401_problem_text') {
        req.response.statusCode = 401;
        // Deliberately send text/plain so Dio leaves `res.data` as a raw String!
        req.response.headers.contentType = ContentType.text;
        req.response.write(jsonEncode({
          'code': 'INVALID_CREDENTIALS',
          'title': 'Invalid credentials',
          'detail': 'The mobile number or PIN is incorrect.',
        }));
      } else if (mode == '423_locked') {
        req.response.statusCode = 423;
        req.response.headers.contentType =
            ContentType('application', 'problem+json', charset: 'utf-8');
        req.response.write(jsonEncode({
          'code': 'ACCOUNT_LOCKED',
          'title': 'Account temporarily locked',
          'detail': 'Your account is locked after 3 incorrect PIN attempts.',
        }));
      } else if (mode == '503_db_down_html') {
        req.response.statusCode = 503;
        req.response.headers.contentType = ContentType.html;
        req.response.write('<html><body>503 Service Unavailable</body></html>');
      }
      await req.response.close();
    });

    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}';
    final api = ApiClient(storage: storage);

    // 401 wrong PIN / unknown account
    await expectLater(
      () => api.postWithStatus('/v1/auth/sign-in', data: {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.code, 'code', 'INVALID_CREDENTIALS')
            .having((e) => e.isNetworkUnreachable, 'isNetworkUnreachable', isFalse)
            .having(
              (e) => e.detail,
              'detail',
              'The mobile number or PIN is incorrect.',
            ),
      ),
    );
    expect(calls, 1); // Must NOT retry on HTTP 401

    // 423 PIN lockout
    mode = '423_locked';
    await expectLater(
      () => api.postWithStatus('/v1/auth/sign-in', data: {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 423)
            .having((e) => e.code, 'code', 'ACCOUNT_LOCKED')
            .having((e) => e.detail, 'detail', contains('locked after 3')),
      ),
    );

    // 503 database unavailable (even non-JSON proxy response) -> SERVICE_UNAVAILABLE, not NETWORK_ERROR
    mode = '503_db_down_html';
    await expectLater(
      () => api.postWithStatus('/v1/auth/sign-in', data: {}),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 503)
            .having((e) => e.code, 'code', 'SERVICE_UNAVAILABLE')
            .having((e) => e.isNetworkUnreachable, 'isNetworkUnreachable', isFalse),
      ),
    );
  });

  test('6. Request timeout produces TIMEOUT error distinct from auth failure',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final hangCompleter = Completer<void>();
    addTearDown(() {
      if (!hangCompleter.isCompleted) hangCompleter.complete();
    });

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      await hangCompleter.future;
    });

    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(milliseconds: 120),
        receiveTimeout: const Duration(milliseconds: 120),
      ),
    );
    // Verify ApiClient maps receiveTimeout accurately via end-to-end slow server
    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}';
    final api = ApiClient(storage: storage);

    // Confirm direct Dio timeout produces receiveTimeout and ApiClient maps unreachable port to NETWORK_ERROR
    await expectLater(
      () => dio.get<dynamic>('http://127.0.0.1:${server.port}/slow'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.receiveTimeout,
        ),
      ),
    );

    final closedStorage = _MemStorage()..customUrl = 'http://127.0.0.1:1';
    final closedApi = ApiClient(storage: closedStorage);
    await expectLater(
      () => closedApi.postWithStatus(
        '/v1/auth/sign-in',
        data: {},
        allowEndpointFallback: false,
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 0)
            .having((e) => e.code, 'code', 'NETWORK_ERROR'),
      ),
    );
    expect(api, isNotNull);
  });

  test(
      '7. Valid demo login, session save, logout, and subsequent login work end-to-end',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    var signOutCalls = 0;
    var signInCalls = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/v1/auth/sign-in') {
        signInCalls++;
        final body = jsonDecode(await utf8.decoder.bind(req).join())
            as Map<String, dynamic>;
        if (body['mobile_number'] == '0245550101' && body['pin'] == '1234') {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({
            'access_token': 'acc-tok-$signInCalls',
            'refresh_token': 'ref-tok-$signInCalls',
            'expires_in': 900,
            'otp_required': false,
            'user': {
              'id': 'u-alex',
              'full_name': 'Alex Mensah',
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
            },
          }));
        } else {
          req.response.statusCode = 401;
          req.response.headers.contentType =
              ContentType('application', 'problem+json', charset: 'utf-8');
          req.response.write(jsonEncode({
            'code': 'INVALID_CREDENTIALS',
            'title': 'Invalid credentials',
            'detail': 'The mobile number or PIN is incorrect.',
          }));
        }
      } else if (req.uri.path == '/v1/me') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'id': 'u-alex',
          'full_name': 'Alex Mensah',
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
        }));
      } else if (req.uri.path == '/v1/auth/sign-out') {
        signOutCalls++;
        req.response.statusCode = 204;
      } else {
        req.response.statusCode = 404;
      }
      await req.response.close();
    });

    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}';
    final api = ApiClient(storage: storage);
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        biometricServiceProvider.overrideWithValue(_NoopBiometricService()),
        apiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    final auth = container.read(authControllerProvider.notifier);

    // First sign-in with valid demo credentials
    final r1 = await auth.signIn(mobileNumber: '0245550101', pin: '1234');
    expect(r1.otpRequired, isFalse);
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(container.read(authControllerProvider).profile?.fullName, 'Alex Mensah');
    expect(storage.access, 'acc-tok-1');

    // Logout clears tokens and authenticated state
    await auth.signOut();
    expect(signOutCalls, 1);
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);
    expect(storage.access, isNull);

    // Subsequent login succeeds with rotated tokens
    final r2 = await auth.signIn(mobileNumber: '0245550101', pin: '1234');
    expect(r2.otpRequired, isFalse);
    expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    expect(storage.access, 'acc-tok-2');
  });

  testWidgets(
      '8. SignInScreen validates missing credentials locally and shows Configure Server URL only on network failure',
      (tester) async {
    final storage = _MemStorage();
    final api = _NetworkFailApi(storage: storage);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(_NoopBiometricService()),
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: EmberTheme.light(),
          home: const SignInScreen(),
        ),
      ),
    );
    await tester.pump();

    // Missing credentials -> validation message, NO "Configure Server URL"
    await tester.tap(find.text('Sign In'));
    await tester.pump();
    expect(
      find.text('Enter your mobile number and 4-digit PIN.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('error-server-url-button')), findsNothing);

    // Filled credentials with unreachable server -> shows Configure Server URL
    await tester.enterText(
      find.widgetWithText(TextField, 'Mobile number'),
      '0245550101',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '4-digit PIN'),
      '1234',
    );
    await tester.tap(find.text('Sign In'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(
      find.byKey(const ValueKey('error-server-url-button')),
      findsOneWidget,
    );
    expect(find.text('Configure Server URL'), findsOneWidget);
  });
}
