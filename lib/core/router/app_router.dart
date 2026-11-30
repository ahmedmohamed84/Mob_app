import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/auth/presentation/splash_page.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/dashboard/presentation/more_page.dart';
import '../../features/finance/finance_pages.dart';
import '../../features/hr/hr_pages.dart';
import '../../features/intelligence/presentation/intelligence_page.dart';
import '../../features/inventory/inventory_pages.dart';
import '../../features/license/subscription_page.dart';
import '../../features/modules/module_pages.dart';
import '../../features/operations/production_page.dart';
import '../../features/reports/finance_report_page.dart';
import '../../features/settings/server_settings_sheet.dart';
import '../config/app_config.dart';
import '../license/license.dart';

class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const dashboard = '/dashboard';
  static const settings = '/settings';
}

const _moduleOf = {
  'execution': 'execution',
  'customers': 'customers',
  'suppliers': 'suppliers',
  'treasury': 'treasury',
  'warehouse': 'warehouse',
  'equipment': 'equipment',
  'employees': 'hr',
  'attendance': 'hr',
  'payroll': 'hr',
  'advances': 'hr',
  'penalties': 'hr',
  'leaves': 'hr',
  'expenses': 'expenses',
  'cheques': 'cheques',
  'quotations': 'quotations',
  'lab': 'lab',
  'mixes': 'mixes',
  'pumps': 'pumps',
  'reports': 'reports',
  'intelligence': 'intelligence',
  'recommendations': 'intelligence',
};

final splashDoneProvider =
    FutureProvider<bool>((ref) => Future.delayed(const Duration(milliseconds: 1400), () => true));

class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(splashDoneProvider, (_, __) => notifyListeners());
    ref.listen(authControllerProvider, (_, __) => notifyListeners());
    ref.listen(licenseProvider, (_, __) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  GoRoute r(String path, Widget Function() b) => GoRoute(path: path, builder: (_, __) => b());
  GoRoute rp(String path, Widget Function(String id) b) =>
      GoRoute(path: path, builder: (_, s) => b(s.pathParameters['id']!));

  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      if (ref.read(splashDoneProvider).isLoading) return Routes.splash;

      final auth = ref.read(authControllerProvider);
      if (auth.isLoading) return Routes.splash;

      final user = auth.valueOrNull;
      if (user == null) {
        return (loc == Routes.login || loc == Routes.settings) ? null : Routes.login;
      }

      if (loc == Routes.splash || loc == Routes.login) {
        return Routes.dashboard;
      }

      final parts = loc.split('/');
      final module = parts.length > 1 ? _moduleOf[parts[1]] : null;
      final lic = ref.read(licenseProvider);
      if (module != null && !user.can(module)) return Routes.dashboard;
      if (module != null && !lic.has(kModuleFeature[module])) return '/subscription';
      return null;
    },
    routes: [
      r(Routes.splash, () => const SplashPage()),
      r(Routes.login, () => const LoginPage()),
      r(Routes.settings, () => const SettingsPage()),
      r(Routes.dashboard, () => const DashboardPage()),
      r('/more', () => const MorePage()),
      r('/subscription', () => const SubscriptionPage()),
      r('/execution', () => const ProductionPage()),
      r('/customers', () => const CustomersPage()),
      rp('/customers/:id', (id) => CustomerDetailPage(id)),
      r('/suppliers', () => const SuppliersPage()),
      rp('/suppliers/:id', (id) => SupplierDetailPage(id)),
      r('/treasury', () => const TreasuryPage()),
      r('/warehouse', () => const WarehousePage()),
      r('/equipment', () => const EquipmentPage()),
      r('/employees', () => const EmployeesPage()),
      r('/attendance', () => const AttendancePage()),
      r('/payroll', () => const PayrollPage()),
      r('/advances', () => const AdvancesPage()),
      r('/penalties', () => const PenaltiesPage()),
      r('/leaves', () => const LeavesPage()),
      r('/expenses', () => const ExpensesPage()),
      r('/cheques', () => const ChequesPage()),
      r('/quotations', () => const QuotationsPage()),
      r('/lab', () => const LabPage()),
      r('/mixes', () => const MixesPage()),
      r('/pumps', () => const PumpsPage()),
      r('/reports', () => const FinanceReportPage()),
      r('/intelligence', () => const IntelligencePage()),
      r('/recommendations', () => const RecommendationsPage()),
    ],
  );
});
