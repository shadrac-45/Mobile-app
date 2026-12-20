import 'package:dio/dio.dart';
import 'package:nova_bank/core/config/app_config.dart';
import 'package:nova_bank/core/storage/token_storage.dart';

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

  @override
  String toString() => detail;
}

class ApiClient {
  ApiClient({required this.storage}) {
    _dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 10),
        headers: {'Content-Type': 'application/json'},
      ),
    );
  }

  final TokenStorage storage;
  late final Dio _dio;
  bool _refreshing = false;

  Future<String> getBaseUrl() async {
    final custom = await storage.readCustomApiBaseUrl();
    if (custom != null && custom.isNotEmpty) return custom;
    return AppConfig.apiBaseUrl;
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
  }) async {
    final baseUrl = await getBaseUrl();
    final headers = <String, dynamic>{};
    if (auth) {
      final token = await storage.readAccessToken();
      if (token != null) headers['Authorization'] = 'Bearer $token';
    }
    try {
      return await _dio.post<dynamic>(
        '$baseUrl$path',
        data: data,
        options: Options(headers: headers),
      );
    } on DioException catch (e) {
      throw _mapError(e);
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
      return response.data;
    } on DioException catch (e) {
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
        );
      }
      throw _mapError(e);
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
      final body = res.data as Map<String, dynamic>;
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

  ApiException _mapError(DioException e) {
    final res = e.response;
    if (res != null && res.data is Map<String, dynamic>) {
      final body = res.data as Map<String, dynamic>;
      return ApiException(
        statusCode: res.statusCode ?? 500,
        code: (body['code'] ?? 'HTTP_${res.statusCode ?? 500}').toString(),
        title: (body['title'] ?? 'Request failed').toString(),
        detail: (body['detail'] ?? 'Something went wrong. Please try again.')
            .toString(),
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return const ApiException(
        statusCode: 0,
        code: 'TIMEOUT',
        title: 'Connection timed out',
        detail: 'Could not reach the Ember Bank server in time. Check your server URL and connection.',
      );
    }
    return const ApiException(
      statusCode: 0,
      code: 'NETWORK_ERROR',
      title: 'Network error',
      detail: 'Unable to connect to the Ember Bank server. Check your server URL in settings.',
    );
  }
}
