import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:ember_bank/core/config/app_config.dart';
import 'package:ember_bank/core/storage/token_storage.dart';

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.title,
    required this.detail,
  });

  final int statusCode;
  final String code;
  final String title;
  final String detail;

  bool get isNetworkUnreachable =>
      statusCode == 0 && (code == 'NETWORK_ERROR' || code == 'TIMEOUT');

  @override
  String toString() => detail;
}

class ApiClient {
  ApiClient({required this.storage}) {
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );
    _probeDio = Dio(
      BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 2500),
        sendTimeout: const Duration(milliseconds: 2500),
      ),
    );
  }

  final TokenStorage storage;
  late final Dio _dio;
  late final Dio _probeDio;
  bool _refreshing = false;
  String? _resolvedBaseUrl;

  /// Clears any cached discovered URL (call after updating or resetting Server URL).
  void resetBaseUrlCache() {
    _resolvedBaseUrl = null;
  }

  /// Returns ordered, unique candidate server URLs to try.
  Future<List<String>> candidateBaseUrls() async {
    final seen = <String>{};
    final result = <String>[];
    void add(String? raw) {
      if (raw == null) return;
      final normalized = AppConfig.normalizeBaseUrl(raw);
      if (normalized.isNotEmpty && seen.add(normalized)) {
        result.add(normalized);
      }
    }

    add(_resolvedBaseUrl);
    add(await storage.readCustomApiBaseUrl());
    add(AppConfig.apiBaseUrl);
    for (final url in AppConfig.fallbackApiBaseUrls) {
      add(url);
    }
    return result;
  }

  Future<String> getBaseUrl() async {
    final candidates = await candidateBaseUrls();
    if (candidates.isNotEmpty) return candidates.first;
    return AppConfig.normalizeBaseUrl(AppConfig.apiBaseUrl);
  }

  /// Probes `$baseUrl/health` and returns true only when Ember Bank's API replies.
  Future<bool> probeHealth(String baseUrl) async {
    final normalized = AppConfig.normalizeBaseUrl(baseUrl);
    if (normalized.isEmpty) return false;
    try {
      final res = await _probeDio.get<dynamic>('$normalized/health');
      final body = _tryExtractJsonMap(res.data);
      return res.statusCode == 200 &&
          body != null &&
          body['service'] == 'api';
    } on DioException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Probes candidate URLs in parallel and caches the highest-priority reachable one.
  Future<String?> discoverReachableBaseUrl({
    String? excludeUrl,
    List<String>? candidates,
  }) async {
    final list = (candidates ?? await candidateBaseUrls())
        .where((u) => u != excludeUrl)
        .toList();
    if (list.isEmpty) return null;

    final results = await Future.wait(
      list.map((url) async => (url: url, ok: await probeHealth(url))),
    );
    for (final entry in results) {
      if (entry.ok) {
        _resolvedBaseUrl = entry.url;
        return entry.url;
      }
    }
    return null;
  }

  bool _isUnconnectedError(DioException e) {
    return e.response == null &&
        (e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout);
  }

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool auth = true,
  }) =>
      _send(
        method: 'GET',
        path: path,
        queryParameters: queryParameters,
        auth: auth,
      );

  Future<dynamic> post(
    String path, {
    Object? data,
    bool auth = true,
    String? idempotencyKey,
  }) =>
      _send(
        method: 'POST',
        path: path,
        data: data,
        auth: auth,
        idempotencyKey: idempotencyKey,
      );

  Future<dynamic> patch(
    String path, {
    Object? data,
    bool auth = true,
  }) =>
      _send(
        method: 'PATCH',
        path: path,
        data: data,
        auth: auth,
      );

  Future<dynamic> put(
    String path, {
    Object? data,
    bool auth = true,
  }) =>
      _send(
        method: 'PUT',
        path: path,
        data: data,
        auth: auth,
      );

  Future<dynamic> delete(
    String path, {
    bool auth = true,
  }) =>
      _send(
        method: 'DELETE',
        path: path,
        auth: auth,
      );

  Future<Response<dynamic>> postWithStatus(
    String path, {
    Object? data,
    bool auth = false,
    bool allowEndpointFallback = true,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = <String, dynamic>{};
    if (auth) {
      final token = await storage.readAccessToken();
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    try {
      final res = await _dio.post<dynamic>(
        '$baseUrl$path',
        data: data,
        options: Options(headers: headers),
      );
      _resolvedBaseUrl = baseUrl;
      return res;
    } on DioException catch (e) {
      if (allowEndpointFallback && _isUnconnectedError(e)) {
        final fallback = await discoverReachableBaseUrl(excludeUrl: baseUrl);
        if (fallback != null) {
          return postWithStatus(
            path,
            data: data,
            auth: auth,
            allowEndpointFallback: false,
          );
        }
        throw _mapError(e, triedUrls: await candidateBaseUrls());
      }
      throw _mapError(e, triedUrls: [baseUrl]);
    }
  }

  Future<dynamic> _send({
    required String method,
    required String path,
    Object? data,
    Map<String, dynamic>? queryParameters,
    bool auth = true,
    String? idempotencyKey,
    bool allowRetryAfterRefresh = true,
    bool allowEndpointFallback = true,
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = <String, dynamic>{};
    if (auth) {
      final token = await storage.readAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      headers['Idempotency-Key'] = idempotencyKey;
    }

    try {
      final response = await _dio.request<dynamic>(
        '$baseUrl$path',
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method, headers: headers),
      );
      _resolvedBaseUrl = baseUrl;
      return response.data;
    } on DioException catch (e) {
      if (allowEndpointFallback && _isUnconnectedError(e)) {
        final fallback = await discoverReachableBaseUrl(excludeUrl: baseUrl);
        if (fallback != null) {
          return _send(
            method: method,
            path: path,
            data: data,
            queryParameters: queryParameters,
            auth: auth,
            idempotencyKey: idempotencyKey,
            allowRetryAfterRefresh: allowRetryAfterRefresh,
            allowEndpointFallback: false,
          );
        }
        throw _mapError(e, triedUrls: await candidateBaseUrls());
      }
      if (auth &&
          allowRetryAfterRefresh &&
          e.response?.statusCode == 401 &&
          await _tryRefreshTokens()) {
        return _send(
          method: method,
          path: path,
          data: data,
          queryParameters: queryParameters,
          auth: true,
          idempotencyKey: idempotencyKey,
          allowRetryAfterRefresh: false,
          allowEndpointFallback: allowEndpointFallback,
        );
      }
      throw _mapError(e, triedUrls: [baseUrl]);
    }
  }

  Future<bool> _tryRefreshTokens() async {
    if (_refreshing) return false;
    final refreshToken = await storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    _refreshing = true;
    try {
      final baseUrl = await getBaseUrl();
      final res = await _dio.post<dynamic>(
        '$baseUrl/v1/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final body = _tryExtractJsonMap(res.data);
      if (body == null ||
          body['access_token'] is! String ||
          body['refresh_token'] is! String) {
        await storage.clearTokens();
        return false;
      }
      await storage.saveTokens(
        accessToken: body['access_token'] as String,
        refreshToken: body['refresh_token'] as String,
      );
      return true;
    } on DioException {
      await storage.clearTokens();
      return false;
    } finally {
      _refreshing = false;
    }
  }

  static Map<String, dynamic>? _tryExtractJsonMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is Map) {
            return decoded.map((k, v) => MapEntry(k.toString(), v));
          }
        } catch (_) {
          return null;
        }
      }
    }
    return null;
  }

  static ({String code, String title, String detail}) _httpFallbackForStatus(
    int statusCode,
  ) {
    return switch (statusCode) {
      400 => (
          code: 'BAD_REQUEST',
          title: 'Invalid request',
          detail: 'Please check your input and try again.',
        ),
      401 => (
          code: 'UNAUTHORIZED',
          title: 'Authentication failed',
          detail: 'The mobile number, PIN, or session is invalid.',
        ),
      403 => (
          code: 'FORBIDDEN',
          title: 'Access denied',
          detail: 'You do not have permission to perform this action.',
        ),
      404 => (
          code: 'NOT_FOUND',
          title: 'Not found',
          detail: 'The requested resource was not found on the server.',
        ),
      409 => (
          code: 'CONFLICT',
          title: 'Request conflict',
          detail: 'This action conflicts with the current state.',
        ),
      410 => (
          code: 'EXPIRED',
          title: 'Expired',
          detail: 'This code or quote has expired. Please start again.',
        ),
      422 => (
          code: 'VALIDATION_ERROR',
          title: 'Validation error',
          detail: 'Please check your input and try again.',
        ),
      423 => (
          code: 'ACCOUNT_LOCKED',
          title: 'Account temporarily locked',
          detail:
              'Your account is temporarily locked after repeated incorrect PIN attempts.',
        ),
      429 => (
          code: 'RATE_LIMITED',
          title: 'Too many attempts',
          detail: 'Too many attempts. Please wait a moment and try again.',
        ),
      503 => (
          code: 'SERVICE_UNAVAILABLE',
          title: 'Service temporarily unavailable',
          detail:
              'A backend dependency (such as the database) is temporarily unavailable. Please try again shortly.',
        ),
      >= 500 => (
          code: 'SERVER_ERROR',
          title: 'Server error',
          detail:
              'The Ember Bank server encountered an internal error (HTTP $statusCode). Please try again.',
        ),
      _ => (
          code: 'HTTP_$statusCode',
          title: 'Request failed',
          detail: 'Request failed with HTTP $statusCode. Please try again.',
        ),
    };
  }

  ApiException _mapError(DioException e, {List<String> triedUrls = const []}) {
    final res = e.response;
    // If `res != null`, the server WAS reached and returned an HTTP status code.
    // Never misreport an HTTP response as "server unreachable / down".
    if (res != null) {
      final status = res.statusCode ?? 500;
      final fallback = _httpFallbackForStatus(status);
      final body = _tryExtractJsonMap(res.data);
      if (body != null) {
        final rawDetail = body['detail'];
        final detailText = rawDetail is String && rawDetail.trim().isNotEmpty
            ? rawDetail.trim()
            : fallback.detail;
        return ApiException(
          statusCode: status,
          code: (body['code'] ?? fallback.code).toString(),
          title: (body['title'] ?? fallback.title).toString(),
          detail: detailText,
        );
      }
      return ApiException(
        statusCode: status,
        code: fallback.code,
        title: fallback.title,
        detail: fallback.detail,
      );
    }

    if (e.type == DioExceptionType.cancel) {
      return const ApiException(
        statusCode: 0,
        code: 'REQUEST_CANCELLED',
        title: 'Request cancelled',
        detail: 'The request was cancelled before it completed.',
      );
    }
    if (e.type == DioExceptionType.badCertificate) {
      return const ApiException(
        statusCode: 0,
        code: 'TLS_CERTIFICATE_ERROR',
        title: 'Certificate error',
        detail: 'Could not verify the server TLS certificate.',
      );
    }

    final triedSuffix =
        triedUrls.isEmpty ? '' : ' (tried ${triedUrls.join(', ')})';
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        title: 'Connection timed out',
        detail:
            'Could not reach the Ember Bank server in time$triedSuffix. Check that your server is running and tap Server URL if needed.',
      );
    }
    return ApiException(
      statusCode: 0,
      code: 'NETWORK_ERROR',
      title: 'Network error',
      detail:
          'Unable to connect to the Ember Bank server$triedSuffix. Make sure you are on the same Wi-Fi (or connected via USB) and tap Server URL if your IP changed.',
    );
  }
}
