import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/server_config.dart';

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.featureRequired});
  final String message;
  final int? statusCode;
  final String? featureRequired;

  @override
  String toString() => message;
}

/// Tracks in-flight HTTP requests for SyncBadge indicator.
final activeRequestsProvider = StateProvider<int>((ref) => 0);

/// Holds the current Bearer token in memory (hydrated from secure storage at startup).
final authTokenProvider = StateProvider<String?>((ref) => null);

/// Holds the active branch header (`all` or numeric branch ID as string).
final activeBranchHeaderProvider = StateProvider<String?>((ref) => null);

/// Callback invoked when the server returns 401 Unauthorized on a protected endpoint.
final unauthorizedSignalProvider = StateProvider<int>((ref) => 0);

class PaginatedList {
  const PaginatedList({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  final List<Map<String, dynamic>> items;
  final int currentPage;
  final int lastPage;
  final int total;
}

class ApiClient {
  ApiClient(this._ref) {
    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 18),
      receiveTimeout: const Duration(seconds: 25),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final cfg = _ref.read(serverConfigProvider);
        if (!cfg.isConfigured) {
          return handler.reject(
            DioException(
              requestOptions: options,
              error: const ApiException('يرجى ضبط رابط السيرفر من الإعدادات أولاً.'),
            ),
          );
        }
        options.baseUrl = cfg.apiV1Url;

        final token = _ref.read(authTokenProvider);
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }

        final branchHeader = _ref.read(activeBranchHeaderProvider);
        if (branchHeader != null && branchHeader.isNotEmpty) {
          options.headers['X-Branch-Id'] = branchHeader;
        }

        _incRequests(1);
        handler.next(options);
      },
      onResponse: (response, handler) {
        _incRequests(-1);
        handler.next(response);
      },
      onError: (err, handler) {
        _incRequests(-1);
        final status = err.response?.statusCode;
        final isLoginCall = err.requestOptions.path.contains('/auth/login');
        if (status == 401 && !isLoginCall) {
          _ref.read(unauthorizedSignalProvider.notifier).update((v) => v + 1);
        }
        handler.next(err);
      },
    ));
  }

  final Ref _ref;
  late final Dio _dio;

  void _incRequests(int delta) {
    Future.microtask(() {
      try {
        final cur = _ref.read(activeRequestsProvider);
        final next = (cur + delta) < 0 ? 0 : (cur + delta);
        _ref.read(activeRequestsProvider.notifier).state = next;
      } catch (_) {}
    });
  }

  static ApiException parseError(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      if (error.error is ApiException) return error.error as ApiException;

      final status = error.response?.statusCode;
      final data = error.response?.data;

      if (data is Map) {
        final featureReq = data['feature_required']?.toString();
        // Extract Laravel 422 validation message first if available
        final errors = data['errors'];
        if (errors is Map && errors.isNotEmpty) {
          final firstField = errors.values.first;
          if (firstField is List && firstField.isNotEmpty) {
            return ApiException('${firstField.first}', statusCode: status, featureRequired: featureReq);
          }
          return ApiException('$firstField', statusCode: status, featureRequired: featureReq);
        }
        final msg = data['message']?.toString();
        if (msg != null && msg.trim().isNotEmpty) {
          return ApiException(msg.trim(), statusCode: status, featureRequired: featureReq);
        }
      }

      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return const ApiException('انتهت مهلة الاتصال بالسيرفر. تحقق من الإنترنت.');
      }
      if (error.type == DioExceptionType.connectionError) {
        return const ApiException('تعذر الاتصال بالسيرفر. تأكد من صحة رابط السيرفر في الإعدادات والشبكة.');
      }
      if (status == 401) {
        return const ApiException('انتهت الجلسة أو بيانات الدخول غير صحيحة.', statusCode: 401);
      }
      if (status == 403) {
        return const ApiException('ليست لديك صلاحية لتنفيذ هذا الإجراء.', statusCode: 403);
      }
      if (status == 404) {
        return const ApiException('السجل أو المسار المطلوب غير موجود على السيرفر (404).', statusCode: 404);
      }
      if (status != null && status >= 500) {
        return ApiException('خطأ داخلي في السيرفر ($status). يرجى المحاولة لاحقاً.', statusCode: status);
      }
    }
    return ApiException('$error');
  }

  Future<Map<String, dynamic>> getEnvelope(String path, {Map<String, dynamic>? query}) async {
    try {
      final res = await _dio.get<dynamic>(path, queryParameters: query);
      final body = res.data;
      if (body is Map<String, dynamic>) return body;
      if (body is Map) return Map<String, dynamic>.from(body);
      throw const ApiException('صيغة استجابة غير صالحة من السيرفر.');
    } catch (e) {
      throw parseError(e);
    }
  }

  Future<Map<String, dynamic>> getDataMap(String path, {Map<String, dynamic>? query}) async {
    final env = await getEnvelope(path, query: query);
    final data = env['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getDataList(String path, {Map<String, dynamic>? query}) async {
    final env = await getEnvelope(path, query: query);
    final data = env['data'];
    if (data is List) {
      return data
          .whereType<Map>()
          .map((e) => e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e))
          .toList();
    }
    return const [];
  }

  Future<PaginatedList> getPaginated(String path, {Map<String, dynamic>? query}) async {
    final env = await getEnvelope(path, query: {'per_page': 100, ...?query});
    final rawList = env['data'];
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map((e) => e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];
    final meta = env['meta'] is Map ? Map<String, dynamic>.from(env['meta'] as Map) : const <String, dynamic>{};
    return PaginatedList(
      items: items,
      currentPage: (meta['current_page'] as num?)?.toInt() ?? 1,
      lastPage: (meta['last_page'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? items.length,
    );
  }

  Future<Map<String, dynamic>> post(String path, {Map<String, dynamic>? data}) async {
    try {
      final res = await _dio.post<dynamic>(path, data: data ?? const <String, dynamic>{});
      final body = res.data;
      if (body is Map<String, dynamic>) return body;
      if (body is Map) return Map<String, dynamic>.from(body);
      return const <String, dynamic>{'success': true};
    } catch (e) {
      throw parseError(e);
    }
  }

  Future<Map<String, dynamic>> put(String path, {Map<String, dynamic>? data}) async {
    try {
      final res = await _dio.put<dynamic>(path, data: data ?? const <String, dynamic>{});
      final body = res.data;
      if (body is Map<String, dynamic>) return body;
      if (body is Map) return Map<String, dynamic>.from(body);
      return const <String, dynamic>{'success': true};
    } catch (e) {
      throw parseError(e);
    }
  }

  Future<Map<String, dynamic>> delete(String path) async {
    try {
      final res = await _dio.delete<dynamic>(path);
      final body = res.data;
      if (body is Map<String, dynamic>) return body;
      if (body is Map) return Map<String, dynamic>.from(body);
      return const <String, dynamic>{'success': true};
    } catch (e) {
      throw parseError(e);
    }
  }

  /// Resolves a signed print/preview PDF or Excel URL from `/pdf-url/{type}/{id?}` and opens it in external browser/viewer.
  Future<String> fetchPdfUrl(String type, [int? id, Map<String, dynamic>? query]) async {
    final path = id != null ? '/pdf-url/$type/$id' : '/pdf-url/$type';
    final data = await getDataMap(path, query: query);
    final url = (data['url'] as String?) ?? '';
    if (url.isEmpty) throw const ApiException('لم يُرجع السيرفر رابط الطباعة أو التصدير.');
    return url;
  }

  static Future<void> launchExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) throw const ApiException('الرابط غير صالح.');
    final launched = await launchUrl(
      uri,
      mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
    if (!launched) {
      throw const ApiException('تعذر فتح الرابط على هذا الجهاز.');
    }
  }
}

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(ref));
