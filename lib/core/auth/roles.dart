/// Station / ERP roles mapped to both Arabic UI personas and Laravel Spatie / Filament Shield permissions.
enum StationRole {
  generalManager('مدير عام'),
  manager('مدير النظام'),
  accountant('محاسب مالي'),
  execution('مسؤول التنفيذ والإنتاج'),
  operations('تشغيل وصيانة'),
  storekeeper('أمين مخزن'),
  lab('مهندس المعمل والجودة'),
  fleet('مسؤول الحركة والأسطول'),
  reports('تقارير وتحليل'),
  viewer('مشاهدة فقط');

  const StationRole(this.labelAr);
  final String labelAr;

  static StationRole fromBackendRoles(Iterable<String> backendRoles) {
    final lower = backendRoles.map((e) => e.trim().toLowerCase()).toSet();
    if (lower.any((r) => r.contains('super_admin') || r == 'owner' || r.contains('مدير عام'))) {
      return StationRole.generalManager;
    }
    if (lower.any((r) => r == 'admin' || r.contains('manager') || r.contains('مدير'))) {
      return StationRole.manager;
    }
    if (lower.any((r) => r.contains('account') || r.contains('finance') || r.contains('محاسب') || r.contains('مالي'))) {
      return StationRole.accountant;
    }
    if (lower.any((r) => r.contains('store') || r.contains('warehouse') || r.contains('inventory') || r.contains('مخزن'))) {
      return StationRole.storekeeper;
    }
    if (lower.any((r) => r.contains('lab') || r.contains('qc') || r.contains('quality') || r.contains('معمل') || r.contains('جودة'))) {
      return StationRole.lab;
    }
    if (lower.any((r) => r.contains('fleet') || r.contains('truck') || r.contains('حركة') || r.contains('سائق') || r.contains('مركبات'))) {
      return StationRole.fleet;
    }
    if (lower.any((r) => r.contains('prod') || r.contains('exec') || r.contains('dispatch') || r.contains('تنفيذ') || r.contains('إنتاج'))) {
      return StationRole.execution;
    }
    if (lower.any((r) => r.contains('oper') || r.contains('maint') || r.contains('تشغيل') || r.contains('صيانة'))) {
      return StationRole.operations;
    }
    if (backendRoles.isEmpty) {
      return StationRole.generalManager;
    }
    return StationRole.operations;
  }

  bool get isOwnerLevel => this == generalManager || this == manager;

  bool get canWriteProduction => isOwnerLevel || this == execution || this == operations || this == accountant;

  bool can(String module, {Set<String> permissions = const {}, Set<String> rawRoles = const {}}) {
    if (isOwnerLevel) return true;
    if (rawRoles.any((r) => r.toLowerCase().contains('super_admin'))) return true;

    // If Filament Shield permissions exist, check granular view permissions first
    if (permissions.isNotEmpty) {
      final permPrefixes = _modulePermissions[module];
      if (permPrefixes != null && permPrefixes.isNotEmpty) {
        final hasPerm = permissions.any((p) => permPrefixes.any((prefix) => p.contains(prefix)));
        if (hasPerm) return true;
      }
    }

    return _access[module]?.contains(this) ?? false;
  }

  bool canCreate(String module, {Set<String> permissions = const {}, Set<String> rawRoles = const {}}) {
    if (isOwnerLevel) return true;
    if (rawRoles.any((r) => r.toLowerCase().contains('super_admin'))) return true;
    if (this == viewer) return false;

    if (permissions.isNotEmpty) {
      final permPrefixes = _modulePermissions[module];
      if (permPrefixes != null && permPrefixes.isNotEmpty) {
        return permissions.any(
          (p) => (p.startsWith('create_') || p.startsWith('update_')) && permPrefixes.any((s) => p.contains(s)),
        );
      }
    }
    return can(module, permissions: permissions, rawRoles: rawRoles);
  }
}

const _modulePermissions = <String, List<String>>{
  'execution': ['production_ticket', 'sales_invoice'],
  'customers': ['customer', 'sales_invoice', 'customer_payment'],
  'sales': ['sales_invoice', 'customer_payment', 'quotation'],
  'suppliers': ['supplier', 'purchase_invoice', 'supplier_payment'],
  'treasury': ['treasury', 'treasury_transaction', 'treasury_transfer'],
  'warehouse': ['material', 'material_issue', 'stock_adjustment'],
  'equipment': ['truck', 'driver', 'equipment', 'concrete_pump', 'fuel_consumption', 'maintenance_record'],
  'hr': ['employee', 'attendance', 'leave_request', 'employee_advance', 'salary_payment'],
  'expenses': ['expense'],
  'cheques': ['cheque'],
  'quotations': ['quotation'],
  'lab': ['concrete_test', 'mix_design'],
  'mixes': ['mix_design'],
  'pumps': ['pump_booking', 'concrete_pump'],
  'reports': ['sales_invoice', 'expense', 'treasury'],
  'intelligence': ['sales_invoice', 'purchase_invoice', 'mix_design'],
};

const _access = <String, Set<StationRole>>{
  'execution': {StationRole.execution, StationRole.operations, StationRole.fleet, StationRole.reports, StationRole.accountant},
  'customers': {StationRole.accountant, StationRole.execution},
  'sales': {StationRole.accountant, StationRole.execution},
  'suppliers': {StationRole.accountant, StationRole.storekeeper},
  'treasury': {StationRole.accountant},
  'warehouse': {StationRole.storekeeper, StationRole.accountant, StationRole.operations},
  'equipment': {StationRole.operations, StationRole.fleet, StationRole.accountant},
  'hr': {StationRole.accountant},
  'expenses': {StationRole.accountant},
  'cheques': {StationRole.accountant},
  'quotations': {StationRole.accountant, StationRole.execution},
  'lab': {StationRole.lab, StationRole.operations},
  'mixes': {StationRole.lab, StationRole.operations, StationRole.execution},
  'pumps': {StationRole.execution, StationRole.operations, StationRole.fleet},
  'reports': {StationRole.accountant, StationRole.reports},
  'intelligence': {StationRole.accountant, StationRole.reports},
};
