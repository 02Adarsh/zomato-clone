import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config.dart';
import 'api_exception.dart';
import 'token_storage.dart';

/// Thin, typed wrapper over Dio: attaches the JWT, refreshes it once on 401 and
/// converts every failure into [ApiException] so screens never see raw Dio errors.
class ApiClient {
  ApiClient._() {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.connectTimeout,
        contentType: 'application/json',
        headers: {'Accept': 'application/json'},
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = TokenStorage.instance.accessToken;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final isAuthCall = error.requestOptions.path.contains('/auth/');
          if (status == 401 && !isAuthCall && !_isRetry(error.requestOptions)) {
            final refreshed = await _tryRefresh();
            if (refreshed) {
              final retry = await _retry(error.requestOptions);
              return handler.resolve(retry);
            }
          }
          handler.next(error);
        },
      ),
    );
    if (kDebugMode) {
      _dio.interceptors.add(LogInterceptor(
        requestBody: true,
        responseBody: false,
        logPrint: (o) => debugPrint('[API] $o'),
      ));
    }
  }

  static final ApiClient instance = ApiClient._();
  late final Dio _dio;

  Dio get dio => _dio;

  /// Repoint every request at a different backend. Used by the in-app server
  /// switcher so the same APK works on an emulator, over USB or over Wi-Fi.
  void updateBaseUrl(String url) {
    if (url.isEmpty || _dio.options.baseUrl == url) return;
    _dio.options.baseUrl = url;
  }

  bool _isRetry(RequestOptions options) => options.extra['retried'] == true;

  Future<bool> _tryRefresh() async {
    final refresh = TokenStorage.instance.refreshToken;
    if (refresh == null || refresh.isEmpty) return false;
    try {
      final plain = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl));
      final response = await plain.post('/auth/token/refresh/', data: {'refresh': refresh});
      final access = response.data['access'] as String?;
      final newRefresh = response.data['refresh'] as String?;
      if (access == null) return false;
      await TokenStorage.instance.saveTokens(access: access, refresh: newRefresh);
      return true;
    } catch (_) {
      await TokenStorage.instance.clear();
      return false;
    }
  }

  Future<Response<dynamic>> _retry(RequestOptions options) {
    final headers = Map<String, dynamic>.from(options.headers);
    headers['Authorization'] = 'Bearer ${TokenStorage.instance.accessToken}';
    return _dio.request(
      options.path,
      data: options.data,
      queryParameters: options.queryParameters,
      cancelToken: options.cancelToken,
      options: Options(
        method: options.method,
        headers: headers,
        contentType: options.contentType,
        responseType: options.responseType,
        extra: {...options.extra, 'retried': true},
      ),
    );
  }

  // ------------------------------------------------------------------ verbs
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _request(() => _dio.get(path, queryParameters: query));

  Future<dynamic> post(String path, {Object? data, Map<String, dynamic>? query}) =>
      _request(() => _dio.post(path, data: data, queryParameters: query));

  Future<dynamic> patch(String path, {Object? data}) =>
      _request(() => _dio.patch(path, data: data));

  Future<dynamic> put(String path, {Object? data}) =>
      _request(() => _dio.put(path, data: data));

  Future<dynamic> delete(String path, {Object? data}) =>
      _request(() => _dio.delete(path, data: data));

  Future<dynamic> postForm(String path, Map<String, dynamic> fields,
      {String? filePath, String fileField = 'image'}) async {
    final form = FormData.fromMap({
      ...fields,
      if (filePath != null) fileField: await MultipartFile.fromFile(filePath),
    });
    return _request(() => _dio.post(path, data: form));
  }

  Future<dynamic> _request(Future<Response<dynamic>> Function() send) async {
    try {
      final response = await send();
      return response.data;
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  ApiException _mapError(DioException e) {
    final data = e.response?.data;
    String message = 'Something went wrong. Please try again.';
    Map<String, dynamic>? errors;
    String? code;

    if (data is Map) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) message = detail;
      if (data['errors'] is Map) {
        errors = Map<String, dynamic>.from(data['errors'] as Map);
        message = _firstError(errors) ?? message;
      }
      if (data['code'] is String) code = data['code'];
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        message = 'Connection timed out. Check your internet and try again.';
        break;
      case DioExceptionType.connectionError:
        message = 'Cannot reach the server. Is the Django backend running?';
        break;
      case DioExceptionType.badCertificate:
        message = 'Secure connection failed.';
        break;
      case DioExceptionType.cancel:
        message = 'Request cancelled.';
        break;
      case DioExceptionType.badResponse:
        if (e.response?.statusCode == 401) message = 'Your session expired. Please log in again.';
        if (e.response?.statusCode == 404 && (data is Map) && data['detail'] == null) {
          message = 'Requested resource was not found.';
        }
        if (e.response?.statusCode == 500) message = 'Server error. Please try again shortly.';
        break;
      case DioExceptionType.unknown:
      case DioExceptionType.transformTimeout:
        break;
    }

    return ApiException(
      message,
      statusCode: e.response?.statusCode,
      code: code,
      errors: errors,
    );
  }

  String? _firstError(Map<String, dynamic> errors) {
    for (final value in errors.values) {
      if (value is List && value.isNotEmpty) return value.first.toString();
      if (value is String) return value;
      if (value is Map && value['detail'] != null) return value['detail'].toString();
    }
    return null;
  }
}
