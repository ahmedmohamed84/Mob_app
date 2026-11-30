import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/auth/roles.dart';
import '../../../core/config/app_config.dart';
import '../../../core/config/server_config.dart';
import '../../../core/network/api_client.dart';
import '../domain/app_user.dart';

const _kTokenStorageKey = 'aerqon_api_bearer_token';
const _kCachedUserKey = 'aerqon_cached_user_json';
const _kSelectedBranchKey = 'aerqon_selected_branch_header';

/// Incremented whenever active branch changes or user triggers global refresh,
/// causing all family/data providers watching `dataRefreshTickProvider` to re-fetch.
final dataRefreshTickProvider = StateProvider<int>((ref) => 0);

class LookupsData {
  const LookupsData({
    required this.companyName,
    required this.companyPhone,
    required this.companyAddress,
    required this.defaultVatRate,
    required this.defaultPumpCost,
    required this.defaultFuelPrice,
    required this.currencySymbol,
    required this.defaultCurrencyId,
    required this.currencies,
    required this.units,
    required this.mixDesigns,
    required this.treasuries,
    required this.expenseCategories,
  });

  final String companyName;
  final String companyPhone;
  final String companyAddress;
  final double defaultVatRate;
  final double defaultPumpCost;
  final double defaultFuelPrice;
  final String currencySymbol;
  final int? defaultCurrencyId;
  final List<Map<String, dynamic>> currencies;
  final List<Map<String, dynamic>> units;
  final List<Map<String, dynamic>> mixDesigns;
  final List<Map<String, dynamic>> treasuries;
  final List<Map<String, dynamic>> expenseCategories;

  static const fallback = LookupsData(
    companyName: AppConfig.appName,
    companyPhone: '',
    companyAddress: '',
    defaultVatRate: 0,
    defaultPumpCost: 0,
    defaultFuelPrice: 0,
    currencySymbol: AppConfig.defaultCurrencySymbol,
    defaultCurrencyId: null,
    currencies: [],
    units: [],
    mixDesigns: [],
    treasuries: [],
    expenseCategories: [],
  );

  factory LookupsData.fromApi(Map<String, dynamic> d) {
    final comp = d['company'] is Map ? Map<String, dynamic>.from(d['company'] as Map) : const <String, dynamic>{};
    List<Map<String, dynamic>> listOf(String k) {
      final raw = d[k];
      if (raw is List) {
        return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
      return const [];
    }

    final currencies = listOf('currencies');
    Map<String, dynamic>? defCur;
    for (final c in currencies) {
      if (c['is_default'] == true || c['is_default'] == 1) {
        defCur = c;
        break;
      }
    }
    defCur ??= currencies.isNotEmpty ? currencies.first : null;
    final symbol = (defCur?['symbol'] as String?)?.trim();

    return LookupsData(
      companyName: (comp['name'] as String?)?.trim().isNotEmpty == true
          ? (comp['name'] as String).trim()
          : AppConfig.appName,
      companyPhone: (comp['phone'] as String?) ?? '',
      companyAddress: (comp['address'] as String?) ?? '',
      defaultVatRate: (comp['default_vat_rate'] as num?)?.toDouble() ?? 0,
      defaultPumpCost: (comp['default_pump_cost'] as num?)?.toDouble() ?? 0,
      defaultFuelPrice: (comp['default_fuel_price'] as num?)?.toDouble() ?? 0,
      currencySymbol: (symbol != null && symbol.isNotEmpty) ? symbol : AppConfig.defaultCurrencySymbol,
      defaultCurrencyId: (defCur?['id'] as num?)?.toInt(),
      currencies: currencies,
      units: listOf('units'),
      mixDesigns: listOf('mix_designs'),
      treasuries: listOf('treasuries'),
      expenseCategories: listOf('expense_categories'),
    );
  }
}

class AuthControllerNotifier extends StateNotifier<AsyncValue<AppUser?>> {
  AuthControllerNotifier(this._ref, this._prefs) : super(const AsyncValue.loading()) {
    _ref.listen<int>(unauthorizedSignalProvider, (prev, next) {
      if (next > (prev ?? 0)) {
        clearLocalSession();
      }
    });
    _bootstrap();
  }

  final Ref _ref;
  final SharedPreferences _prefs;
  static const _secure = FlutterSecureStorage();

  Future<String?> _readSavedToken() async {
    try {
      final t = await _secure.read(key: _kTokenStorageKey);
      if (t != null && t.isNotEmpty) return t;
    } catch (_) {}
    return _prefs.getString(_kTokenStorageKey);
  }

  Future<void> _writeToken(String token) async {
    try {
      await _secure.write(key: _kTokenStorageKey, value: token);
    } catch (_) {}
    await _prefs.setString(_kTokenStorageKey, token);
  }

  Future<void> _deleteToken() async {
    try {
      await _secure.delete(key: _kTokenStorageKey);
    } catch (_) {}
    await _prefs.remove(_kTokenStorageKey);
  }

  Future<void> _bootstrap() async {
    final cfg = _ref.read(serverConfigProvider);
    if (!cfg.isConfigured) {
      state = const AsyncValue.data(null);
      return;
    }

    final token = await _readSavedToken();
    if (token == null || token.isEmpty) {
      state = const AsyncValue.data(null);
      return;
    }

    _ref.read(authTokenProvider.notifier).state = token;

    // Hydrate cached user first for instant startup
    final cachedRaw = _prefs.getString(_kCachedUserKey);
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final user = AppUser.fromJson(jsonDecode(cachedRaw) as Map<String, dynamic>);
        _applyInitialBranch(user);
        state = AsyncValue.data(user);
      } catch (_) {}
    }

    // Verify & refresh profile from /api/v1/auth/me
    try {
      final data = await _ref.read(apiClientProvider).getDataMap('/auth/me');
      final userMap = data['user'] is Map ? Map<String, dynamic>.from(data['user'] as Map) : data;
      final freshUser = AppUser.fromJson(userMap);
      await _prefs.setString(_kCachedUserKey, jsonEncode(freshUser.toJson()));
      _applyInitialBranch(freshUser);
      state = AsyncValue.data(freshUser);
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await clearLocalSession();
      } else if (!state.hasValue) {
        state = const AsyncValue.data(null);
      }
    } catch (_) {
      if (!state.hasValue) {
        state = const AsyncValue.data(null);
      }
    }
  }

  void _applyInitialBranch(AppUser user) {
    final saved = _prefs.getString(_kSelectedBranchKey);
    BranchSelection sel;
    if (user.canSwitchBranch && user.branches.length > 1) {
      if (saved == 'all') {
        sel = const BranchSelection(isAll: true);
      } else if (saved != null) {
        final match = user.branches.where((b) => '${b.id}' == saved).firstOrNull;
        sel = match != null ? BranchSelection(branch: match) : const BranchSelection(isAll: true);
      } else {
        sel = const BranchSelection(isAll: true);
      }
    } else if (user.branches.isNotEmpty) {
      final own = user.branches.where((b) => b.id == user.branchId).firstOrNull ?? user.branches.first;
      sel = BranchSelection(branch: own);
    } else if (user.branchId != null) {
      sel = BranchSelection(branch: BranchInfo(id: user.branchId!, name: 'الفرع #${user.branchId}', code: ''));
    } else {
      sel = const BranchSelection(isAll: true);
    }
    _ref.read(selectedBranchProvider.notifier).state = sel;
    _ref.read(activeBranchHeaderProvider.notifier).state = sel.headerValue;
  }

  Future<void> selectBranch(BranchSelection sel) async {
    _ref.read(selectedBranchProvider.notifier).state = sel;
    _ref.read(activeBranchHeaderProvider.notifier).state = sel.headerValue;
    await _prefs.setString(_kSelectedBranchKey, sel.headerValue);
    _ref.read(dataRefreshTickProvider.notifier).update((v) => v + 1);
  }

  Future<void> signIn(String email, String password) async {
    final res = await _ref.read(apiClientProvider).post('/auth/login', data: {
      'email': email.trim(),
      'password': password,
      'device_name': 'AERQON Mobile',
    });
    final data = res['data'] is Map ? Map<String, dynamic>.from(res['data'] as Map) : const <String, dynamic>{};
    final token = (data['token'] as String?) ?? '';
    if (token.isEmpty) {
      throw const ApiException('لم يُرجع السيرفر رمز المصادقة (Token).');
    }
    final userMap = data['user'] is Map ? Map<String, dynamic>.from(data['user'] as Map) : const <String, dynamic>{};
    final user = AppUser.fromJson(userMap);

    await _writeToken(token);
    await _prefs.setString(_kCachedUserKey, jsonEncode(user.toJson()));
    _ref.read(authTokenProvider.notifier).state = token;
    _applyInitialBranch(user);
    state = AsyncValue.data(user);
    _ref.read(dataRefreshTickProvider.notifier).update((v) => v + 1);
  }

  Future<void> refreshProfile() async {
    final data = await _ref.read(apiClientProvider).getDataMap('/auth/me');
    final userMap = data['user'] is Map ? Map<String, dynamic>.from(data['user'] as Map) : data;
    final freshUser = AppUser.fromJson(userMap);
    await _prefs.setString(_kCachedUserKey, jsonEncode(freshUser.toJson()));
    state = AsyncValue.data(freshUser);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _ref.read(apiClientProvider).post('/auth/change-password', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
      'new_password_confirmation': confirmPassword,
    });
  }

  Future<void> signOut({bool allDevices = false}) async {
    try {
      await _ref.read(apiClientProvider).post(allDevices ? '/auth/logout-all' : '/auth/logout');
    } catch (_) {}
    await clearLocalSession();
  }

  Future<void> clearLocalSession() async {
    await _deleteToken();
    await _prefs.remove(_kCachedUserKey);
    _ref.read(authTokenProvider.notifier).state = null;
    _ref.read(activeBranchHeaderProvider.notifier).state = null;
    _ref.read(selectedBranchProvider.notifier).state = null;
    state = const AsyncValue.data(null);
  }

  static String messageFor(Object e) => ApiClient.parseError(e).message;
}

final authControllerProvider = StateNotifierProvider<AuthControllerNotifier, AsyncValue<AppUser?>>((ref) {
  return AuthControllerNotifier(ref, ref.watch(sharedPrefsProvider));
});

final currentUserProvider = Provider<AppUser?>((ref) {
  return ref.watch(authControllerProvider).valueOrNull;
});

final selectedBranchProvider = StateProvider<BranchSelection?>((ref) => null);

final activeRoleProvider = Provider<StationRole?>((ref) {
  return ref.watch(currentUserProvider)?.primaryRole;
});

/// Fetches `/api/v1/lookups` whenever logged in or active branch changes.
final lookupsProvider = FutureProvider<LookupsData>((ref) async {
  final user = ref.watch(currentUserProvider);
  ref.watch(dataRefreshTickProvider);
  if (user == null) return LookupsData.fallback;
  try {
    final map = await ref.watch(apiClientProvider).getDataMap('/lookups');
    return LookupsData.fromApi(map);
  } catch (_) {
    return LookupsData.fallback;
  }
});

/// Dynamic currency symbol from ERP settings (e.g. `د.ل.` or `ج.م`).
final currencySymbolProvider = Provider<String>((ref) {
  return ref.watch(lookupsProvider).valueOrNull?.currencySymbol ?? AppConfig.defaultCurrencySymbol;
});

/// Dynamic company / plant name from ERP settings.
final plantNameProvider = Provider<String>((ref) {
  return ref.watch(lookupsProvider).valueOrNull?.companyName ?? AppConfig.appName;
});
