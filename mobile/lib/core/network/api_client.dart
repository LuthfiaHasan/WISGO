import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../security/safe_logger.dart';
import 'api_config.dart';

/// Model standar pembungkus respon API WISGO
class ApiResponse<T> {
  final bool isSuccess;
  final String status;
  final String message;
  final T? data;
  final int statusCode;

  ApiResponse({
    required this.isSuccess,
    required this.status,
    required this.message,
    this.data,
    required this.statusCode,
  });

  factory ApiResponse.success({
    required String message,
    T? data,
    int statusCode = 200,
  }) {
    return ApiResponse(
      isSuccess: true,
      status: 'success',
      message: message,
      data: data,
      statusCode: statusCode,
    );
  }

  factory ApiResponse.error({
    required String message,
    int statusCode = 400,
    T? data,
  }) {
    return ApiResponse(
      isSuccess: false,
      status: 'error',
      message: message,
      data: data,
      statusCode: statusCode,
    );
  }

  @override
  String toString() => 'ApiResponse(status: $status, statusCode: $statusCode, message: $message)';
}

/// Client HTTP Terpadu untuk menangani request, header JWT, timeout, dan decoding JSON
class ApiClient {
  /// Opsional client mock khusus unit/widget test (biarkan null pada runtime aplikasi)
  static http.Client? testHttpClient;

  static Future<http.Response> _withClient(
    Future<http.Response> Function(http.Client client) fn,
  ) async {
    final client = testHttpClient ?? http.Client();
    try {
      return await fn(client).timeout(ApiConfig.timeout);
    } finally {
      if (testHttpClient == null) {
        client.close();
      }
    }
  }

  /// Header HTTP standar aplikasi
  static Map<String, String> _buildHeaders(Map<String, String>? customHeaders) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (ApiConfig.authToken != null && ApiConfig.authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer ${ApiConfig.authToken}';
    }

    if (customHeaders != null) {
      headers.addAll(customHeaders);
    }
    return headers;
  }

  /// Membentuk URI lengkap beserta query parameters jika ada
  static Uri _buildUri(String path, [Map<String, String>? queryParams]) {
    final cleanPath = path.startsWith('/') ? path : '/$path';
    var fullUrl = '${ApiConfig.baseUrl}$cleanPath';

    if (queryParams != null && queryParams.isNotEmpty) {
      final queryString = Uri(queryParameters: queryParams).query;
      fullUrl = '$fullUrl?$queryString';
    }
    return Uri.parse(fullUrl);
  }

  /// Request HTTP GET ke endpoint root server (di luar prefix `/api/v1`, mis. `/health`).
  /// Tidak mengirim header `Authorization` agar cocok untuk endpoint diagnostik publik.
  static Future<ApiResponse<dynamic>> getRoot(
    String path, {
    Map<String, String>? headers,
  }) async {
    try {
      final cleanPath = path.startsWith('/') ? path : '/$path';
      final rootBase = ApiConfig.baseUrl
          .trim()
          .replaceFirst(RegExp(r'/api/v\d+/?$'), '')
          .replaceFirst(RegExp(r'/+$'), '');
      final uri = Uri.parse('$rootBase$cleanPath');
      final reqHeaders = <String, String>{
        'Accept': 'application/json',
        if (headers != null) ...headers,
      };
      final response = await _withClient(
        (client) => client.get(uri, headers: reqHeaders),
      );

      return _handleResponse(response, path: cleanPath);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// Request HTTP GET
  static Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, String>? queryParams,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(path, queryParams);
      final response = await _withClient(
        (client) => client.get(uri, headers: _buildHeaders(headers)),
      );

      return _handleResponse(response, path: path);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// Request HTTP POST
  static Future<ApiResponse<dynamic>> post(
    String path, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(path);
      final encodedBody = body != null ? jsonEncode(body) : null;
      final response = await _withClient(
        (client) => client.post(uri, headers: _buildHeaders(headers), body: encodedBody),
      );

      return _handleResponse(response, path: path);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// Request HTTP PUT
  static Future<ApiResponse<dynamic>> put(
    String path, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(path);
      final encodedBody = body != null ? jsonEncode(body) : null;
      final response = await _withClient(
        (client) => client.put(uri, headers: _buildHeaders(headers), body: encodedBody),
      );

      return _handleResponse(response, path: path);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// Request HTTP DELETE
  static Future<ApiResponse<dynamic>> delete(
    String path, {
    Map<String, String>? queryParams,
    dynamic body,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(path, queryParams);
      final encodedBody = body != null ? jsonEncode(body) : null;
      final response = await _withClient(
        (client) => client.delete(uri, headers: _buildHeaders(headers), body: encodedBody),
      );

      return _handleResponse(response, path: path);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// Request HTTP POST Multipart (upload file biner seperti foto KTP/Lisensi KYC)
  static Future<ApiResponse<dynamic>> postMultipart(
    String path, {
    required String fileField,
    required List<int> fileBytes,
    required String fileName,
    Map<String, String>? fields,
    Map<String, String>? headers,
  }) async {
    final client = testHttpClient ?? http.Client();
    try {
      final uri = _buildUri(path);
      final request = http.MultipartRequest('POST', uri);
      request.headers['Accept'] = 'application/json';
      if (ApiConfig.authToken != null && ApiConfig.authToken!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer ${ApiConfig.authToken}';
      }
      if (headers != null) {
        request.headers.addAll(headers);
      }
      if (fields != null && fields.isNotEmpty) {
        request.fields.addAll(fields);
      }
      request.files.add(
        http.MultipartFile.fromBytes(fileField, fileBytes, filename: fileName),
      );

      final streamed = await client.send(request).timeout(ApiConfig.timeout);
      final response = await http.Response.fromStream(streamed);
      return _handleResponse(response, path: path);
    } catch (e) {
      return _handleError(e);
    } finally {
      if (testHttpClient == null) {
        client.close();
      }
    }
  }

  static bool _shouldSkipAutoSessionExpiry(String path) {
    final normalized = path.trim().toLowerCase();
    return normalized.contains('/auth/logout') ||
        normalized.contains('/auth/verify-otp') ||
        normalized.contains('/auth/request-otp');
  }

  /// Mengurai respon JSON seragam dari backend WISGO
  static ApiResponse<dynamic> _handleResponse(
    http.Response response, {
    String path = '',
  }) {
    if (response.statusCode == 401 &&
        ApiConfig.isAuthenticated &&
        !_shouldSkipAutoSessionExpiry(path)) {
      ApiConfig.notifySessionExpired();
    }
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;

      if (decoded is Map<String, dynamic>) {
        final status = decoded['status']?.toString() ?? (isSuccess ? 'success' : 'error');
        final message = decoded['message']?.toString() ?? 'Permintaan berhasil diproses';
        final data = decoded.containsKey('data')
            ? decoded['data']
            : (isSuccess ? decoded : null);

        return ApiResponse(
          isSuccess: isSuccess,
          status: status,
          message: message,
          data: data,
          statusCode: response.statusCode,
        );
      }

      return ApiResponse(
        isSuccess: isSuccess,
        status: isSuccess ? 'success' : 'error',
        message: isSuccess ? 'Sukses' : 'Gagal',
        data: decoded,
        statusCode: response.statusCode,
      );
    } catch (_) {
      // Jika respon bukan JSON murni (misal HTML error)
      return ApiResponse.error(
        message: 'Respon server tidak valid (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
  }

  /// Penanganan error jaringan, offline, timeout, & soket tanpa membocorkan detail internal
  static ApiResponse<dynamic> _handleError(dynamic error) {
    if (error is TimeoutException) {
      SafeLogger.recordError('ApiClient', error, contextNote: 'timeout');
      return ApiResponse.error(
        message: 'Waktu permintaan habis (Request Timeout). Silakan periksa koneksi internet Anda.',
        statusCode: 408,
      );
    }
    if (error is SocketException) {
      SafeLogger.recordError('ApiClient', error, contextNote: 'offline');
      return ApiResponse.error(
        message: 'Tidak dapat terhubung ke server backend WISGO. Pastikan server aktif atau periksa koneksi Anda.',
        statusCode: 503,
      );
    }
    SafeLogger.recordError('ApiClient', error, contextNote: 'network');
    return ApiResponse.error(
      message: 'Terjadi gangguan koneksi sementara. Silakan periksa internet Anda dan coba lagi.',
      statusCode: 500,
    );
  }
}
