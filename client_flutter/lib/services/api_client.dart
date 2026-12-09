import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'platform_file.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, dynamic>? data;

  ApiException(this.message, {this.statusCode, this.code, this.data});

  @override
  String toString() => message;
}

/// Centralized REST client handling JWT headers, multipart uploads, and document downloads.
class ApiClient {
  late Dio _dio;
  String? _token;
  String _baseUrl;

  ApiClient({String? initialBaseUrl})
    : _baseUrl = initialBaseUrl ?? defaultBaseUrl() {
    _initDio();
  }

  static String defaultBaseUrl() {
    const defined = String.fromEnvironment('API_URL', defaultValue: '');
    if (defined.isNotEmpty) return defined;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:4000';
    }
    return 'http://127.0.0.1:4000';
  }

  String get baseUrl => _baseUrl;
  String? get token => _token;

  void setBaseUrl(String url) {
    _baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    _dio.options.baseUrl = _baseUrl;
  }

  void setToken(String? token) {
    _token = token;
  }

  void _initDio() {
    _dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {'Accept': 'application/json'},
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
          }
          handler.next(options);
        },
      ),
    );
  }

  ApiException _parseError(DioException err) {
    final resp = err.response;
    if (resp?.data is Map<String, dynamic>) {
      final map = resp!.data as Map<String, dynamic>;
      return ApiException(
        map['error']?.toString() ?? 'Request failed (${resp.statusCode}).',
        statusCode: resp.statusCode,
        code: map['code']?.toString(),
        data: map,
      );
    }
    if (err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout) {
      return ApiException(
        'Cannot connect to Vinay Enterprises server at $_baseUrl. Verify backend is running.',
      );
    }
    return ApiException(err.message ?? 'Network error.');
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(path, queryParameters: query);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Object? data,
  }) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: data);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<Map<String, dynamic>> patchJson(
    String path, {
    Object? data,
  }) async {
    try {
      final res = await _dio.patch<Map<String, dynamic>>(path, data: data);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<Map<String, dynamic>> deleteJson(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await _dio.delete<Map<String, dynamic>>(path, queryParameters: query);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<Map<String, dynamic>> postMultipart(String path, FormData formData) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>(path, data: formData);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<Map<String, dynamic>> patchMultipart(String path, FormData formData) async {
    try {
      final res = await _dio.patch<Map<String, dynamic>>(path, data: formData);
      return res.data ?? {};
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<String> getText(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get<String>(
        path,
        queryParameters: query,
        options: Options(responseType: ResponseType.plain),
      );
      return res.data ?? '';
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }

  Future<String> downloadAttachment(int taskId, int attachmentId, String originalName) async {
    try {
      final res = await _dio.get<List<int>>(
        '/api/tasks/$taskId/attachments/$attachmentId/download',
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = res.data ?? const <int>[];
      return await saveAndOpenBytes('tve_${taskId}_${attachmentId}_$originalName', bytes);
    } on DioException catch (e) {
      throw _parseError(e);
    }
  }
}
