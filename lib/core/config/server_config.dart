import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _kServerUrlKey = 'aerqon_server_base_url';
const kDefaultServerUrl = 'https://egypt.elekhtiar-alafdal.ly';

class ServerTestResult {
  const ServerTestResult({required this.ok, required this.message, this.normalizedUrl});
  final bool ok;
  final String message;
  final String? normalizedUrl;
}

class ServerConfigState {
  const ServerConfigState({required this.baseUrl, required this.initialized});

  /// Root domain/host without trailing slash (e.g. `https://erp.example.com` or `http://192.168.1.50/bestchoice/public`)
  final String baseUrl;
  final bool initialized;

  bool get isConfigured => baseUrl.trim().isNotEmpty;

  /// Full REST API v1 base URL (e.g. `https://erp.example.com/api/v1`)
  String get apiV1Url => isConfigured ? '$baseUrl/api/v1' : '';

  String get displayHost {
    if (!isConfigured) return 'غير محدد (اضغط للإعداد)';
    return baseUrl.replaceFirst(RegExp(r'^https?://'), '');
  }
}

/// SharedPreferences instance injected at startup in main.dart
final sharedPrefsProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPrefsProvider must be overridden in ProviderScope');
});

class ServerConfigNotifier extends StateNotifier<ServerConfigState> {
  ServerConfigNotifier(this._prefs)
      : super(ServerConfigState(
          baseUrl: normalizeUrl(_prefs.getString(_kServerUrlKey) ?? kDefaultServerUrl),
          initialized: true,
        ));

  final SharedPreferences _prefs;

  /// Normalizes any URL pasted by a user:
  /// - Trims whitespace & trailing slashes
  /// - Adds `http://` for local IPs / localhost, or `https://` for domains when scheme is omitted
  /// - Strips `/admin/...`, `/login`, `/api/v1`, or `/api` suffixes so the user can paste any page URL from their browser!
  static String normalizeUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';

    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      final isLocal = s.startsWith('localhost') ||
          s.startsWith('127.') ||
          s.startsWith('10.') ||
          s.startsWith('192.168.') ||
          RegExp(r'^172\.(1[6-9]|2[0-9]|3[0-1])\.').hasMatch(s);
      s = '${isLocal ? 'http' : 'https'}://$s';
    }

    // Remove query string or fragment
    final qIdx = s.indexOf('?');
    if (qIdx != -1) s = s.substring(0, qIdx);
    final hIdx = s.indexOf('#');
    if (hIdx != -1) s = s.substring(0, hIdx);

    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }

    // Strip common suffixes if user copied URL from browser address bar
    final suffixes = [
      '/api/v1/auth/login',
      '/api/v1',
      '/api/docs',
      '/api',
      '/admin/login',
      '/admin',
    ];
    for (final suffix in suffixes) {
      if (s.toLowerCase().endsWith(suffix)) {
        s = s.substring(0, s.length - suffix.length);
        break;
      }
    }

    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }

    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return '';
    return s;
  }

  Future<bool> saveUrl(String raw) async {
    final normalized = normalizeUrl(raw);
    if (normalized.isEmpty) return false;
    await _prefs.setString(_kServerUrlKey, normalized);
    state = ServerConfigState(baseUrl: normalized, initialized: true);
    return true;
  }

  Future<void> clearUrl() async {
    await _prefs.remove(_kServerUrlKey);
    state = const ServerConfigState(baseUrl: '', initialized: true);
  }

  /// Probes `<normalized>/api/v1/auth/login` with an empty POST expecting either 422 (validation) or 401,
  /// which confirms Laravel API v1 is reachable AND `mobile_api` license feature is active.
  Future<ServerTestResult> testConnection(String raw) async {
    final normalized = normalizeUrl(raw);
    if (normalized.isEmpty) {
      return const ServerTestResult(ok: false, message: 'الرجاء إدخال رابط سيرفر صحيح (مثال: https://erp.company.com)');
    }

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: const {'Accept': 'application/json'},
      validateStatus: (status) => status != null && status < 500,
    ));

    try {
      final res = await dio.post<dynamic>('$normalized/api/v1/auth/login', data: const <String, dynamic>{});
      final code = res.statusCode ?? 0;
      final body = res.data;

      if (code == 422 || code == 401 || code == 200) {
        return ServerTestResult(
          ok: true,
          normalizedUrl: normalized,
          message: 'تم الاتصال بالسيرفر بنجاح وتأكيد تفعيل بوابة الموبايل (API v1).',
        );
      }

      if (code == 403 && body is Map && body['feature_required'] == 'mobile_api') {
        return ServerTestResult(
          ok: false,
          normalizedUrl: normalized,
          message: (body['message'] as String?) ??
              'السيرفر متصل، ولكن ميزة تطبيق الموبايل (mobile_api) غير مفعلة في ترخيص هذه النسخة.',
        );
      }

      if (code == 404) {
        return ServerTestResult(
          ok: false,
          normalizedUrl: normalized,
          message: 'لم يتم العثور على مسار /api/v1 في هذا الرابط (404). تأكد من مسار الموقع (مثلاً أضف /public إذا كان محلياً).',
        );
      }

      return ServerTestResult(
        ok: false,
        normalizedUrl: normalized,
        message: 'استجابة غير متوقعة من السيرفر (كود $code). تأكد من صحة الرابط.',
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout) {
        return const ServerTestResult(ok: false, message: 'انتهت مهلة الاتصال بالسيرفر. تأكد من الشبكة أو صحة العنوان.');
      }
      return ServerTestResult(
        ok: false,
        message: 'تعذر الوصول إلى السيرفر (${e.message ?? 'خطأ اتصال'}). تأكد من الرابط واتصال الإنترنت.',
      );
    } catch (e) {
      return ServerTestResult(ok: false, message: 'حدث خطأ أثناء فحص الرابط: $e');
    }
  }
}

final serverConfigProvider = StateNotifierProvider<ServerConfigNotifier, ServerConfigState>((ref) {
  return ServerConfigNotifier(ref.watch(sharedPrefsProvider));
});
