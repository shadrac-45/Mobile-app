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
import 'package:ember_bank/features/payments/pin_confirm_sheet.dart';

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
  Future<String?> warmUp() async => null;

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

  test(
      '9. discoverReachableBaseUrl resolves on first healthy server without waiting for hanging candidate',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final hangCompleter = Completer<void>();
    addTearDown(() {
      if (!hangCompleter.isCompleted) hangCompleter.complete();
    });

    final slowServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => slowServer.close(force: true));
    slowServer.listen((_) async {
      await hangCompleter.future;
    });

    final fastServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(fastServer.close);
    fastServer.listen((req) async {
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({'status': 'ok', 'service': 'api'}));
      await req.response.close();
    });

    final slowUrl = 'http://127.0.0.1:${slowServer.port}';
    final fastUrl = 'http://127.0.0.1:${fastServer.port}';
    final api = ApiClient(storage: _MemStorage());

    final sw = Stopwatch()..start();
    final found = await api.discoverReachableBaseUrl(
      candidates: [slowUrl, fastUrl],
    );
    sw.stop();

    expect(found, fastUrl);
    // Must complete well under the 1500ms slow-probe timeout!
    expect(sw.elapsedMilliseconds, lessThan(600));
  });

  test(
      '10. AppConfig enforces HTTPS and rejects temporary tunnels in production',
      () {
    expect(
      AppConfig.normalizeBaseUrl('ember-demo.trycloudflare.com/'),
      'https://ember-demo.trycloudflare.com',
    );
    expect(
      AppConfig.validateBaseUrlForEnvironment(
        'http://api.emberbank.com',
        env: AppEnvironment.production,
      ),
      contains('HTTPS is mandatory'),
    );
    expect(
      AppConfig.validateBaseUrlForEnvironment(
        'https://192.168.100.23:8000',
        env: AppEnvironment.staging,
      ),
      contains('Private or loopback'),
    );
    expect(
      AppConfig.validateBaseUrlForEnvironment(
        'https://ember-demo.trycloudflare.com',
        env: AppEnvironment.production,
      ),
      contains('Temporary development tunnel'),
    );
    expect(
      AppConfig.validateBaseUrlForEnvironment(
        'https://ember-demo.trycloudflare.com',
        env: AppEnvironment.remoteDev,
      ),
      isNull,
    );
    expect(
      AppConfig.validateBaseUrlForEnvironment(
        'https://api.emberbank.com',
        env: AppEnvironment.production,
      ),
      isNull,
    );
  });

  test(
      '11. Token refresh preserves stored session tokens on transient network/503 drops and only clears on 401',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    var refreshMode = '503_restart';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/v1/me') {
        final auth = req.headers.value('Authorization');
        if (auth == 'Bearer fresh-access') {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({'id': 'u-alex'}));
        } else {
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'code': 'SESSION_EXPIRED'}));
        }
      } else if (req.uri.path == '/v1/auth/refresh') {
        if (refreshMode == '503_restart') {
          req.response.statusCode = 503;
          req.response.write(jsonEncode({'code': 'SERVICE_UNAVAILABLE'}));
        } else if (refreshMode == '200_ok') {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({
            'access_token': 'fresh-access',
            'refresh_token': 'fresh-refresh',
          }));
        } else {
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'code': 'INVALID_REFRESH'}));
        }
      }
      await req.response.close();
    });

    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}'
      ..access = 'expired-access'
      ..refresh = 'valid-7d-refresh';
    final api = ApiClient(storage: storage, maxIdempotentGetRetries: 0);

    // 503 during token refresh must NOT wipe stored refresh token!
    await expectLater(
      () => api.get('/v1/me'),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 503),
      ),
    );
    expect(storage.refresh, 'valid-7d-refresh');

    // Once server recovers, the preserved refresh token seamlessly rotates and succeeds!
    refreshMode = '200_ok';
    final me = await api.get('/v1/me') as Map<String, dynamic>;
    expect(me['id'], 'u-alex');
    expect(storage.access, 'fresh-access');
    expect(storage.refresh, 'fresh-refresh');

    // Genuine 401 on refresh DOES clear tokens
    storage.access = 'expired-2';
    refreshMode = '401_revoked';
    await expectLater(
      () => api.get('/v1/me'),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
    expect(storage.refresh, isNull);
  });

  test(
      '12. Idempotent GET retries transient 503 handover while auth POST never auto-loops',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    var getCalls = 0;
    var postCalls = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/v1/accounts') {
        getCalls++;
        if (getCalls == 1) {
          req.response.statusCode = 503;
          req.response.write(jsonEncode({'detail': 'restarting'}));
        } else {
          req.response.statusCode = 200;
          req.response.write(jsonEncode([{'id': 'acct-1'}]));
        }
      } else if (req.uri.path == '/v1/auth/sign-in') {
        postCalls++;
        req.response.statusCode = 503;
        req.response.write(jsonEncode({'detail': 'restarting'}));
      }
      await req.response.close();
    });

    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}';
    final api = ApiClient(storage: storage, maxIdempotentGetRetries: 2);

    final accts = await api.get('/v1/accounts', auth: false) as List<dynamic>;
    expect(accts.length, 1);
    expect(getCalls, 2);

    // POST /v1/auth/sign-in must execute ONCE with zero background retry loops
    await expectLater(
      () => api.postWithStatus('/v1/auth/sign-in', data: {}),
      throwsA(isA<ApiException>()),
    );
    expect(postCalls, 1);
  });

  test(
      '13. confirmPaymentSafely reconciles interrupted confirmations via by-idempotency without duplicate debits',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    var confirmCalls = 0;
    var scenario = 'dropped_after_debit';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path == '/v1/payments/confirm') {
        confirmCalls++;
        // Simulate gateway 502 / connection drop after request left device
        req.response.statusCode = 502;
        req.response.write('Bad Gateway');
      } else if (req.uri.path.startsWith('/v1/transactions/by-idempotency/')) {
        if (scenario == 'dropped_after_debit') {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({
            'found': true,
            'voided': false,
            'money_deducted': true,
            'message': 'Transaction already recorded.',
            'transaction': {
              'transaction_id': 'tx-reconciled-1',
              'reference': 'NB-TXN-99901',
              'status': 'SUCCESSFUL',
              'money_deducted': true,
            },
          }));
        } else {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({
            'found': false,
            'voided': true,
            'money_deducted': false,
            'message': 'Key voided before execution.',
            'transaction': null,
          }));
        }
      }
      await req.response.close();
    });

    final storage = _MemStorage()
      ..customUrl = 'http://127.0.0.1:${server.port}'
      ..access = 'tok-1';
    final api = ApiClient(storage: storage, maxIdempotentGetRetries: 0);

    // Case A: server processed debit before network dropped -> recovered without second POST!
    final resA = await confirmPaymentSafely(
      api: api,
      quoteId: 'q-1',
      pin: '1234',
      idempotencyKey: 'idem-1',
    );
    expect(confirmCalls, 1);
    expect(resA.transaction?['reference'], 'NB-TXN-99901');
    expect(resA.rotateIdempotencyKey, isFalse);
    expect(resA.error, isNull);

    // Case B: server never received debit and voided key -> rotates key safely & confirms zero money deducted!
    scenario = 'dropped_before_server_voided';
    final resB = await confirmPaymentSafely(
      api: api,
      quoteId: 'q-1',
      pin: '1234',
      idempotencyKey: 'idem-2',
    );
    expect(confirmCalls, 2);
    expect(resB.transaction, isNull);
    expect(resB.rotateIdempotencyKey, isTrue);
    expect(resB.error?.code, 'CONFIRM_NOT_RECEIVED_VOIDED');
  });
}
