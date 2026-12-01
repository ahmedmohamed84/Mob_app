import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/auth_repository.dart';
import '../config/server_config.dart';
import '../network/api_client.dart';
import '../util/fmt.dart';

class Doc {
  Doc(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;

  int get intId => intOf(id);

  String s(String k) {
    final v = data[k];
    if (v == null) return '';
    return '$v';
  }

  double n(String k) => numOf(data[k]);
  DateTime? d(String k) => dateOf(data[k]);

  Map<String, dynamic>? mapOf(String k) {
    final v = data[k];
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  List<Map<String, dynamic>> listOf(String k) {
    final v = data[k];
    if (v is List) {
      return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return const [];
  }
}

const _kLocalRecsKey = 'aerqon_local_recommendations_json';

class EntityRepo {
  EntityRepo(this._ref, this._api, this._prefs);

  final Ref _ref;
  final ApiClient _api;
  final SharedPreferences _prefs;

  void refreshAll() {
    _ref.read(dataRefreshTickProvider.notifier).update((v) => v + 1);
  }

  static const Map<String, String> _endpointOf = {
    'customers': '/customers',
    'salesInvoices': '/sales-invoices',
    'customerPayments': '/customer-payments',
    'quotations': '/quotations',
    'creditNotes': '/customer-credit-notes',
    'customerMaterialMovements': '/customer-materials/movements',
    'mixDesigns': '/mix-designs',
    'tickets': '/production-tickets',
    'concreteTests': '/concrete-tests',
    'pumpBookings': '/pump-bookings',
    'suppliers': '/suppliers',
    'purchaseInvoices': '/purchase-invoices',
    'purchaseReturns': '/purchase-returns',
    'supplierPayments': '/supplier-payments',
    'materials': '/materials',
    'materialIssues': '/material-issues',
    'stockAdjustments': '/stock-adjustments',
    'stockMovements': '/stock-movements',
    'treasuries': '/treasuries',
    'expenseCategories': '/expense-categories',
    'expenses': '/expenses',
    'cheques': '/cheques',
    'trucks': '/trucks',
    'drivers': '/drivers',
    'equipment': '/equipment',
    'pumps': '/pumps',
    'fuel': '/fuel-consumptions',
    'maintenance': '/maintenance-records',
    'truckPayments': '/truck-payments',
    'employees': '/employees',
    'attendances': '/attendances',
    'leaves': '/leave-requests',
    'advances': '/employee-advances',
    'penalties': '/employee-penalties',
    'salaryPayments': '/salary-payments',
  };

  static const Set<String> _nonPaginatedCollections = {
    'treasuries',
    'expenseCategories',
  };

  static Doc normalizeDoc(String collection, Map<String, dynamic> raw) {
    final m = Map<String, dynamic>.from(raw);
    final id = '${m['id'] ?? ''}';

    String nestedStr(String rel, String key) {
      final r = m[rel];
      if (r is Map && r[key] != null) return '${r[key]}';
      return '';
    }

    double nestedNum(String rel, String key) {
      final r = m[rel];
      if (r is Map) return numOf(r[key]);
      return 0;
    }

    switch (collection) {
      case 'customers':
        m['balance'] = m['sub_account'] is Map
            ? nestedNum('sub_account', 'balance')
            : numOf(m['balance'] ?? m['opening_balance']);
        m['project'] = m['project_name'] ?? '';
      case 'suppliers':
        m['balance'] = m['account'] is Map
            ? nestedNum('account', 'balance')
            : numOf(m['balance'] ?? m['opening_balance']);
      case 'materials':
        m['unitName'] = nestedStr('unit', 'name').isNotEmpty
            ? nestedStr('unit', 'name')
            : nestedStr('unit', 'symbol');
        m['categoryName'] = nestedStr('material_category', 'name');
        m['stockQty'] = m['stock'] is Map
            ? nestedNum('stock', 'quantity')
            : numOf(m['current_stock'] ?? m['opening_stock']);
        m['minQty'] = numOf(m['min_stock_alert'] ?? m['min_stock']);
      case 'tickets':
        m['customerName'] = nestedStr('customer', 'name');
        m['mixName'] = nestedStr('mix_design', 'name');
        m['truckNo'] = '${m['truck_number'] ?? nestedStr('truck', 'truck_number')}'.trim();
        m['driverName'] = '${m['driver_name'] ?? nestedStr('driver', 'name')}'.trim();
        m['siteLocation'] = '${m['delivery_address'] ?? m['site_location'] ?? ''}'.trim();
        m['ticketLabel'] = '${m['ticket_number'] ?? '#$id'} - ${nestedStr('customer', 'name')}';
      case 'salesInvoices':
        m['customerName'] = nestedStr('customer', 'name');
        m['currencySymbol'] = nestedStr('currency', 'symbol');
      case 'customerPayments':
        m['customerName'] = nestedStr('customer', 'name');
        m['treasuryName'] = nestedStr('treasury', 'name');
      case 'purchaseInvoices':
        m['supplierName'] = nestedStr('supplier', 'name');
      case 'supplierPayments':
        m['supplierName'] = nestedStr('supplier', 'name');
        m['treasuryName'] = nestedStr('treasury', 'name');
      case 'expenseCategories':
        final code = '${m['code'] ?? ''}'.trim();
        final name = '${m['name'] ?? ''}'.trim();
        m['displayLabel'] = (code.isNotEmpty && !name.startsWith(code)) ? '$code - $name' : name;
      case 'expenses':
        m['treasuryName'] = nestedStr('treasury', 'name');
        final accCode = nestedStr('account', 'code');
        final accName = nestedStr('account', 'name');
        m['accountName'] = accName.isNotEmpty
            ? (accCode.isNotEmpty ? '$accCode - $accName' : accName)
            : nestedStr('category', 'name');
        m['displayTitle'] = '${m['description'] ?? m['title'] ?? ''}'.trim();
      case 'cheques':
        m['customerName'] = nestedStr('customer', 'name');
        m['supplierName'] = nestedStr('supplier', 'name');
        final explicitParty = '${m['party_name'] ?? ''}'.trim();
        m['partyName'] = explicitParty.isNotEmpty
            ? explicitParty
            : (nestedStr('customer', 'name').isNotEmpty ? nestedStr('customer', 'name') : nestedStr('supplier', 'name'));
      case 'concreteTests':
        final pt = m['production_ticket'];
        if (pt is Map) {
          m['ticketNo'] = '${pt['ticket_number'] ?? '#${pt['id']}'}';
          if (pt['customer'] is Map) m['customerName'] = '${(pt['customer'] as Map)['name'] ?? ''}';
          if (pt['mix_design'] is Map) m['mixName'] = '${(pt['mix_design'] as Map)['name'] ?? ''}';
        } else {
          m['ticketNo'] = '${m['sample_number'] ?? '#$id'}';
          m['customerName'] = nestedStr('customer', 'name');
          m['mixName'] = nestedStr('mix_design', 'name');
        }
        m['slumpVal'] = numOf(m['slump_value'] ?? m['slump_cm']);
        m['s7'] = numOf(m['strength_7d'] ?? m['strength_7_days']);
        m['s28'] = numOf(m['strength_28d'] ?? m['strength_28_days']);
      case 'pumpBookings':
        m['customerName'] = nestedStr('customer', 'name');
        final cp = m['concrete_pump'] ?? m['pump'];
        if (cp is Map) {
          final pName = '${cp['name'] ?? ''}'.trim();
          final pNo = '${cp['pump_number'] ?? cp['plate_number'] ?? ''}'.trim();
          m['pumpName'] = [pName, pNo].where((s) => s.isNotEmpty).join(' - ');
        }
        m['siteLocation'] = '${m['site_location'] ?? m['location'] ?? ''}'.trim();
        m['bookingDate'] = m['scheduled_at'] ?? m['booking_date'];
      case 'trucks':
        final tName = '${m['name'] ?? ''}'.trim();
        final tNo = '${m['truck_number'] ?? m['plate_number'] ?? ''}'.trim();
        m['displayPlate'] = [tName, tNo].where((s) => s.isNotEmpty).join(' - ');
      case 'pumps':
        final pName = '${m['name'] ?? ''}'.trim();
        final pNo = '${m['pump_number'] ?? m['plate_number'] ?? ''}'.trim();
        m['displayPump'] = [pName, pNo].where((s) => s.isNotEmpty).join(' - ');
      case 'equipment':
        final eName = '${m['name'] ?? ''}'.trim();
        final ePlate = '${m['plate_number'] ?? m['code'] ?? ''}'.trim();
        m['displayEquip'] = [eName, ePlate].where((s) => s.isNotEmpty).join(' - ');
      case 'materialIssues':
      case 'stockAdjustments':
      case 'stockMovements':
        m['materialName'] = nestedStr('material', 'name');
      case 'fuel':
        m['driverName'] = nestedStr('driver', 'name');
        final cons = m['consumable'];
        if (cons is Map) {
          m['assetName'] = '${cons['truck_number'] ?? cons['name'] ?? cons['plate_number'] ?? ''}'.trim();
        }
        m['dateVal'] = m['date'] ?? m['consumption_date'];
      case 'maintenance':
        final maint = m['maintainable'];
        if (maint is Map) {
          m['assetName'] = '${maint['truck_number'] ?? maint['name'] ?? maint['plate_number'] ?? ''}'.trim();
        } else {
          m['assetName'] = nestedStr('truck', 'truck_number').isNotEmpty
              ? nestedStr('truck', 'truck_number')
              : nestedStr('equipment', 'name');
        }
        m['costVal'] = numOf(m['cost'] ?? m['total_cost']);
      case 'employees':
        m['codeVal'] = '${m['emp_code'] ?? m['code'] ?? ''}'.trim();
        m['jobTitle'] = '${m['position'] ?? m['job_title'] ?? ''}'.trim();
        m['salaryVal'] = numOf(m['salary'] ?? m['basic_salary']);
      case 'attendances':
        m['employeeName'] = nestedStr('employee', 'name');
        m['otVal'] = numOf(m['ot_hours'] ?? m['overtime_hours']);
      case 'leaves':
      case 'advances':
      case 'penalties':
        m['employeeName'] = nestedStr('employee', 'name');
        m['treasuryName'] = nestedStr('treasury', 'name');
      case 'salaryPayments':
        m['employeeName'] = nestedStr('employee', 'name');
        m['treasuryName'] = nestedStr('treasury', 'name').isNotEmpty
            ? nestedStr('treasury', 'name')
            : (nestedStr('overtime_treasury', 'name').isNotEmpty
                ? nestedStr('overtime_treasury', 'name')
                : nestedStr('base_treasury', 'name'));
        m['accountName'] = nestedStr('account', 'name');
    }

    return Doc(id, m);
  }

  Future<List<Doc>> fetchCollection(String collection, {Map<String, dynamic>? query}) async {
    final res = await fetchCollectionPage(collection, page: 1, query: query);
    return res.items;
  }

  Future<PaginatedDocs> fetchCollectionPage(
    String collection, {
    int page = 1,
    String? search,
    Map<String, dynamic>? query,
  }) async {
    if (collection == 'recommendations') {
      final list = _readLocalRecommendations();
      return PaginatedDocs(items: list, currentPage: 1, lastPage: 1, total: list.length);
    }

    final path = _endpointOf[collection];
    if (path == null) {
      return const PaginatedDocs(items: [], currentPage: 1, lastPage: 1, total: 0);
    }

    final q = <String, dynamic>{
      ...?query,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
    };

    if (_nonPaginatedCollections.contains(collection)) {
      final list = await _api.getDataList(path, query: q.isEmpty ? null : q);
      if (collection == 'expenseCategories' && list.isEmpty) {
        final lookups = _ref.read(lookupsProvider).valueOrNull;
        if (lookups != null && lookups.expenseCategories.isNotEmpty) {
          final docs = [for (final item in lookups.expenseCategories) normalizeDoc(collection, item)];
          return PaginatedDocs(items: docs, currentPage: 1, lastPage: 1, total: docs.length);
        }
      }
      final docs = [for (final item in list) normalizeDoc(collection, item)];
      return PaginatedDocs(items: docs, currentPage: 1, lastPage: 1, total: docs.length);
    }

    final res = await _api.getPaginated(path, query: {'page': page, ...q});
    final docs = [for (final item in res.items) normalizeDoc(collection, item)];
    return PaginatedDocs(
      items: docs,
      currentPage: res.currentPage,
      lastPage: res.lastPage,
      total: res.total,
    );
  }

  Future<void> add(String collection, Map<String, dynamic> formValues) async {
    if (collection == 'recommendations') {
      await _addLocalRecommendation(formValues);
      refreshAll();
      return;
    }

    final payload = _buildCreatePayload(collection, formValues);
    final path = _endpointOf[collection];
    if (path == null) throw ApiException('المسار البرمجي غير معرّف للوحدة: $collection');
    await _api.post(path, data: payload);
    refreshAll();
  }

  Map<String, dynamic> _buildCreatePayload(String c, Map<String, dynamic> v) {
    String? optStr(String k) {
      final s = '${v[k] ?? ''}'.trim();
      return s.isEmpty ? null : s;
    }

    int? optInt(String k) {
      final n = intOf(v[k]);
      return n > 0 ? n : null;
    }

    switch (c) {
      case 'customers':
        return {
          'name': optStr('name'),
          if (optStr('code') != null) 'code': optStr('code'),
          if (optStr('phone') != null) 'phone': optStr('phone'),
          if (optStr('project_name') != null) 'project_name': optStr('project_name'),
          if (optStr('address') != null) 'address': optStr('address'),
          'opening_balance': numOf(v['opening_balance']),
          'activity_type': optStr('activity_type') ?? 'concrete',
        };
      case 'suppliers':
        return {
          'name': optStr('name'),
          if (optStr('code') != null) 'code': optStr('code'),
          if (optStr('phone') != null) 'phone': optStr('phone'),
          if (optStr('address') != null) 'address': optStr('address'),
          'opening_balance': numOf(v['opening_balance']),
        };
      case 'materials':
        return {
          'name': optStr('name'),
          if (optStr('code') != null) 'code': optStr('code'),
          'min_stock_alert': numOf(v['min_stock']),
          'last_purchase_price': numOf(v['purchase_price']),
        };
      case 'expenses':
        return {
          'account_id': intOf(v['categoryId']),
          'expense_category_id': intOf(v['categoryId']),
          'treasury_id': intOf(v['treasuryId']),
          'amount': numOf(v['amount']),
          'expense_date': optStr('expense_date') ?? dayKey(DateTime.now()),
          'description': optStr('description') ?? 'مصروف تشغيلي',
          'payment_method': optStr('payment_method') ?? 'cash',
          if (optStr('notes') != null) 'notes': optStr('notes'),
        };
      case 'cheques':
        final type = optStr('type') ?? 'incoming';
        return {
          'cheque_number': optStr('cheque_number'),
          'type': type,
          if (optStr('party_name') != null) 'party_name': optStr('party_name'),
          if (type == 'incoming' && optInt('customerId') != null) 'customer_id': optInt('customerId'),
          if (type == 'outgoing' && optInt('supplierId') != null) 'supplier_id': optInt('supplierId'),
          'amount': numOf(v['amount']),
          'due_date': optStr('due_date') ?? dayKey(DateTime.now()),
          if (optStr('bank_name') != null) 'bank_name': optStr('bank_name'),
          if (optStr('notes') != null) 'notes': optStr('notes'),
        };
      case 'quotations':
        final qty = numOf(v['quantity']);
        final price = numOf(v['unit_price']);
        return {
          if (optInt('customerId') != null) 'customer_id': optInt('customerId'),
          'customer_name': optStr('customer_name') ?? optStr('customerName') ?? 'عميل نقدي',
          'date': optStr('date') ?? dayKey(DateTime.now()),
          'expiry_date': optStr('valid_until') ?? dayKey(DateTime.now().add(const Duration(days: 15))),
          'status': 'sent',
          if (optStr('notes') != null) 'notes': optStr('notes'),
          'items': [
            {
              'description': optStr('description') ?? 'توريد خرسانة جاهزة',
              'quantity': qty > 0 ? qty : 1,
              'unit_price': price,
            },
          ],
        };
      case 'concreteTests':
        return {
          'production_ticket_id': intOf(v['ticketId']),
          'test_date': optStr('test_date') ?? dayKey(DateTime.now()),
          if (numOf(v['slump_value']) > 0) 'slump_value': numOf(v['slump_value']),
          if (numOf(v['strength_7d']) > 0) 'strength_7d': numOf(v['strength_7d']),
          if (numOf(v['strength_28d']) > 0) 'strength_28d': numOf(v['strength_28d']),
          'status': optStr('status') ?? 'pending',
          if (optStr('remarks') != null) 'remarks': optStr('remarks'),
        };
      case 'pumpBookings':
        return {
          'customer_id': intOf(v['customerId']),
          'concrete_pump_id': intOf(v['pumpId']),
          'scheduled_at': optStr('scheduled_at') ?? dayKey(DateTime.now()),
          if (optStr('site_location') != null) 'site_location': optStr('site_location'),
          if (optStr('remarks') != null) 'remarks': optStr('remarks'),
        };
      case 'fuel':
        return {
          if (optInt('truckId') != null) 'truck_id': optInt('truckId'),
          if (optInt('equipmentId') != null) 'equipment_id': optInt('equipmentId'),
          if (optInt('driverId') != null) 'driver_id': optInt('driverId'),
          'date': optStr('date') ?? dayKey(DateTime.now()),
          'liters': numOf(v['liters']),
          if (numOf(v['price_per_liter']) > 0) 'price_per_liter': numOf(v['price_per_liter']),
          if (numOf(v['odometer_reading']) > 0) 'odometer_reading': numOf(v['odometer_reading']),
          if (optStr('notes') != null) 'notes': optStr('notes'),
        };
      case 'maintenance':
        return {
          if (optInt('truckId') != null) 'truck_id': optInt('truckId'),
          if (optInt('equipmentId') != null) 'equipment_id': optInt('equipmentId'),
          'maintenance_date': optStr('maintenance_date') ?? dayKey(DateTime.now()),
          'maintenance_type': optStr('type') ?? 'دورية',
          'description': optStr('description') ?? 'صيانة دورية',
          'cost': numOf(v['cost']),
        };
      case 'advances':
        return {
          'employee_id': intOf(v['employeeId']),
          'amount': numOf(v['amount']),
          'advance_date': optStr('advance_date') ?? dayKey(DateTime.now()),
          if (optInt('treasuryId') != null) 'treasury_id': optInt('treasuryId'),
          if (optStr('notes') != null) 'notes': optStr('notes'),
        };
      case 'leaves':
        return {
          'employee_id': intOf(v['employeeId']),
          'leave_type': optStr('type') ?? 'annual',
          'start_date': optStr('start_date') ?? dayKey(DateTime.now()),
          'end_date': optStr('end_date') ?? dayKey(DateTime.now()),
          if (optStr('reason') != null) 'reason': optStr('reason'),
        };
      default:
        return v;
    }
  }

  Future<void> deleteDoc(String collection, String id) async {
    final path = _endpointOf[collection];
    if (path == null) throw const ApiException('الحذف غير متاح لهذه الوحدة.');
    await _api.delete('$path/$id');
    refreshAll();
  }

  // -------------------- Specialized ERP Domain Actions --------------------

  Future<void> createCustomerPayment({
    required int customerId,
    required double amount,
    required DateTime date,
    required String method,
    required int treasuryId,
    String notes = '',
  }) async {
    await _api.post('/customer-payments', data: {
      'customer_id': customerId,
      'amount': amount,
      'payment_date': dayKey(date),
      'payment_method': method,
      'treasury_id': treasuryId,
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> createSupplierPayment({
    required int supplierId,
    required double amount,
    required DateTime date,
    required String method,
    required int treasuryId,
    String notes = '',
  }) async {
    await _api.post('/supplier-payments', data: {
      'supplier_id': supplierId,
      'amount': amount,
      'payment_date': dayKey(date),
      'payment_method': method,
      'treasury_id': treasuryId,
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> createSalesInvoice({
    required int customerId,
    required DateTime date,
    required String castingMethod,
    double pumpCostPerM3 = 0,
    bool hasAdditive = false,
    double additivePricePerM3 = 0,
    bool isTaxable = false,
    double taxRate = 0,
    double discountAmount = 0,
    bool useCustomerCement = false,
    String notes = '',
    required List<Map<String, dynamic>> items,
  }) async {
    await _api.post('/sales-invoices', data: {
      'customer_id': customerId,
      'invoice_date': dayKey(date),
      'casting_method': castingMethod,
      'pump_cost_per_m3': pumpCostPerM3,
      'has_additive': hasAdditive,
      'additive_price_per_m3': additivePricePerM3,
      'is_taxable': isTaxable,
      'tax_rate': taxRate,
      'discount_amount': discountAmount,
      'use_customer_cement': useCustomerCement,
      if (notes.isNotEmpty) 'notes': notes,
      'items': items,
    });
    refreshAll();
  }

  Future<void> createProductionTicket({
    required int customerId,
    required int mixDesignId,
    required DateTime date,
    required double quantityM3,
    double? pricePerM3,
    int? truckId,
    int? driverId,
    String siteLocation = '',
    String castingMethod = 'pump',
    String notes = '',
  }) async {
    await _api.post('/production-tickets', data: {
      'customer_id': customerId,
      'mix_design_id': mixDesignId,
      'ticket_date': dayKey(date),
      'quantity_m3': quantityM3,
      if (pricePerM3 != null && pricePerM3 > 0) 'price_per_m3': pricePerM3,
      if (truckId != null && truckId > 0) 'truck_id': truckId,
      if (driverId != null && driverId > 0) 'driver_id': driverId,
      if (siteLocation.isNotEmpty) 'delivery_address': siteLocation,
      'casting_method': castingMethod,
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> createCreditNote({
    required int customerId,
    required String type,
    required double amount,
    required DateTime date,
    String reason = '',
  }) async {
    await _api.post('/customer-credit-notes', data: {
      'customer_id': customerId,
      'type': type,
      'amount': amount,
      'note_date': dayKey(date),
      'date': dayKey(date),
      if (reason.isNotEmpty) 'reason': reason,
    });
    refreshAll();
  }

  Future<void> createCementDeposit({
    required int customerId,
    required int materialId,
    required double quantity,
    required DateTime date,
    String notes = '',
  }) async {
    await _api.post('/customer-materials/deposits', data: {
      'customer_id': customerId,
      'material_id': materialId,
      'quantity': quantity,
      'deposit_date': dayKey(date),
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> createCementAdjustment({
    required int customerId,
    required int materialId,
    required String type, // 'in' | 'out'
    required double quantity,
    required DateTime date,
    String reason = '',
  }) async {
    await _api.post('/customer-materials/adjustments', data: {
      'customer_id': customerId,
      'material_id': materialId,
      'type': type,
      'quantity': quantity,
      'adjustment_date': dayKey(date),
      if (reason.isNotEmpty) 'reason': reason,
    });
    refreshAll();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _api.post('/auth/change-password', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
      'new_password_confirmation': newPassword,
    });
  }

  Future<void> logoutAllDevices() async {
    await _api.post('/auth/logout-all');
  }

  Future<void> createPurchaseInvoice({
    required int supplierId,
    required DateTime date,
    String invoiceNumber = '',
    String notes = '',
    required List<Map<String, dynamic>> items,
  }) async {
    await _api.post('/purchase-invoices', data: {
      'supplier_id': supplierId,
      'invoice_date': dayKey(date),
      if (invoiceNumber.isNotEmpty) 'supplier_invoice_number': invoiceNumber,
      if (notes.isNotEmpty) 'notes': notes,
      'items': items,
    });
    refreshAll();
  }

  Future<void> createMaterialIssue({
    required int materialId,
    required double quantity,
    required DateTime date,
    String recipientName = '',
    String purpose = '',
  }) async {
    await _api.post('/material-issues', data: {
      'material_id': materialId,
      'quantity': quantity,
      'issue_date': dayKey(date),
      if (recipientName.isNotEmpty) 'recipient_name': recipientName,
      if (purpose.isNotEmpty) 'purpose': purpose,
    });
    refreshAll();
  }

  Future<void> createStockAdjustment({
    required int materialId,
    required String type, // addition | deduction
    required double quantity,
    required DateTime date,
    String notes = '',
  }) async {
    await _api.post('/stock-adjustments', data: {
      'material_id': materialId,
      'type': type,
      'quantity': quantity,
      'adjustment_date': dayKey(date),
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> createTreasuryTransfer({
    required int fromTreasuryId,
    required int toTreasuryId,
    required double amount,
    required DateTime date,
    String notes = '',
  }) async {
    await _api.post('/treasury-transfers', data: {
      'from_treasury_id': fromTreasuryId,
      'to_treasury_id': toTreasuryId,
      'amount': amount,
      'transfer_date': dayKey(date),
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> updateChequeStatus({
    required int chequeId,
    required String status,
    String notes = '',
  }) async {
    await _api.put('/cheques/$chequeId', data: {
      'status': status,
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> recordAttendance({
    required int employeeId,
    required String date,
    required String status,
    String? checkIn,
    String? checkOut,
    double? overtimeHours,
    String notes = '',
  }) async {
    await _api.post('/attendances', data: {
      'employee_id': employeeId,
      'date': date,
      'status': status,
      if (checkIn != null) 'check_in': checkIn,
      if (checkOut != null) 'check_out': checkOut,
      if (overtimeHours != null) 'ot_hours': overtimeHours,
      if (notes.isNotEmpty) 'notes': notes,
    });
    refreshAll();
  }

  Future<void> updateLeaveStatus(int leaveId, String status) async {
    await _api.put('/leave-requests/$leaveId', data: {'status': status});
    refreshAll();
  }

  Future<void> openPdf(String type, [int? id, Map<String, dynamic>? query]) async {
    final url = await _api.fetchPdfUrl(type, id, query);
    await ApiClient.launchExternalUrl(url);
  }

  Future<void> openExcel(String type, [int? id, Map<String, dynamic>? query]) async {
    final url = await _api.fetchPdfUrl(type, id, {'format': 'excel', ...?query});
    await ApiClient.launchExternalUrl(url);
  }

  // -------------------- Local Mixora Intelligence Recommendations --------------------

  List<Doc> _readLocalRecommendations() {
    final raw = _prefs.getString(_kLocalRecsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .map((m) => Doc('${m['id']}', m))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _addLocalRecommendation(Map<String, dynamic> data) async {
    final cur = _readLocalRecommendations().map((d) => d.data).toList();
    final id = '${DateTime.now().millisecondsSinceEpoch}';
    cur.insert(0, {
      'id': id,
      'createdAt': DateTime.now().toIso8601String(),
      'status': 'pending',
      ...data,
    });
    await _prefs.setString(_kLocalRecsKey, jsonEncode(cur));
  }

  Future<void> updateRecommendationStatus(String id, String status) async {
    final cur = _readLocalRecommendations().map((d) => d.data).toList();
    for (final item in cur) {
      if ('${item['id']}' == id) {
        item['status'] = status;
        item['reviewedAt'] = DateTime.now().toIso8601String();
      }
    }
    await _prefs.setString(_kLocalRecsKey, jsonEncode(cur));
    refreshAll();
  }
}

final entityRepoProvider = Provider<EntityRepo>((ref) {
  return EntityRepo(ref, ref.watch(apiClientProvider), ref.watch(sharedPrefsProvider));
});

final docsProvider = FutureProvider.family<List<Doc>, String>((ref, collection) async {
  final user = ref.watch(currentUserProvider);
  ref.watch(dataRefreshTickProvider);
  if (user == null) return const [];
  return ref.watch(entityRepoProvider).fetchCollection(collection);
});

final dashboardDataProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final user = ref.watch(currentUserProvider);
  ref.watch(dataRefreshTickProvider);
  if (user == null) return const {};
  return ref.watch(apiClientProvider).getDataMap('/dashboard');
});

final customerStatementProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, customerId) async {
  ref.watch(dataRefreshTickProvider);
  return ref.watch(apiClientProvider).getDataMap('/customers/$customerId/statement');
});

final supplierStatementProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, supplierId) async {
  ref.watch(dataRefreshTickProvider);
  return ref.watch(apiClientProvider).getDataMap('/suppliers/$supplierId/statement');
});

final treasuryTransactionsProvider = FutureProvider.family<List<Map<String, dynamic>>, int>((ref, treasuryId) async {
  ref.watch(dataRefreshTickProvider);
  final page = await ref.watch(apiClientProvider).getPaginated('/treasuries/$treasuryId/transactions');
  return page.items;
});

final financialSummaryProvider = FutureProvider.family<Map<String, dynamic>, (String, String)>((ref, range) async {
  ref.watch(dataRefreshTickProvider);
  return ref.watch(apiClientProvider).getDataMap(
    '/reports/financial-summary',
    query: {'from': range.$1, 'to': range.$2},
  );
});

class PaginatedDocs {
  const PaginatedDocs({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.total,
  });

  final List<Doc> items;
  final int currentPage;
  final int lastPage;
  final int total;
}

class PaginatedDocsState {
  const PaginatedDocsState({
    this.items = const [],
    this.currentPage = 0,
    this.lastPage = 1,
    this.total = 0,
    this.search = '',
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.errorMore,
  });

  final List<Doc> items;
  final int currentPage;
  final int lastPage;
  final int total;
  final String search;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;
  final String? errorMore;

  bool get hasMore => currentPage < lastPage;

  PaginatedDocsState copyWith({
    List<Doc>? items,
    int? currentPage,
    int? lastPage,
    int? total,
    String? search,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    String? errorMore,
    bool clearError = false,
    bool clearErrorMore = false,
  }) =>
      PaginatedDocsState(
        items: items ?? this.items,
        currentPage: currentPage ?? this.currentPage,
        lastPage: lastPage ?? this.lastPage,
        total: total ?? this.total,
        search: search ?? this.search,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        error: clearError ? null : (error ?? this.error),
        errorMore: clearErrorMore ? null : (errorMore ?? this.errorMore),
      );
}

class PaginatedDocsNotifier extends StateNotifier<PaginatedDocsState> {
  PaginatedDocsNotifier(this._repo, this.collection, {required bool isLoggedIn})
      : super(PaginatedDocsState(isLoading: isLoggedIn)) {
    if (isLoggedIn) {
      loadFirstPage();
    } else {
      state = const PaginatedDocsState(isLoading: false);
    }
  }

  final EntityRepo _repo;
  final String collection;
  int _reqSeq = 0;

  Future<void> loadFirstPage({String? search}) async {
    final nextSearch = search ?? state.search;
    final seq = ++_reqSeq;
    state = state.copyWith(
      search: nextSearch,
      isLoading: true,
      isLoadingMore: false,
      clearError: true,
      clearErrorMore: true,
    );
    try {
      final res = await _repo.fetchCollectionPage(collection, page: 1, search: nextSearch);
      if (!mounted || seq != _reqSeq) return;
      state = PaginatedDocsState(
        items: res.items,
        currentPage: res.currentPage,
        lastPage: res.lastPage,
        total: res.total,
        search: nextSearch,
        isLoading: false,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      state = state.copyWith(isLoading: false, error: '$e');
    }
  }

  Future<void> setSearch(String q) async {
    final trimmed = q.trim();
    if (trimmed == state.search && !state.isLoading && state.error == null) return;
    await loadFirstPage(search: trimmed);
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    final seq = _reqSeq;
    final nextPage = state.currentPage + 1;
    state = state.copyWith(isLoadingMore: true, clearErrorMore: true);
    try {
      final res = await _repo.fetchCollectionPage(collection, page: nextPage, search: state.search);
      if (!mounted || seq != _reqSeq) return;
      final existingIds = {for (final d in state.items) d.id};
      final merged = <Doc>[
        ...state.items,
        for (final d in res.items)
          if (d.id.isEmpty || !existingIds.contains(d.id)) d,
      ];
      state = state.copyWith(
        items: merged,
        currentPage: res.currentPage,
        lastPage: res.lastPage,
        total: res.total,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted || seq != _reqSeq) return;
      state = state.copyWith(isLoadingMore: false, errorMore: '$e');
    }
  }
}

final paginatedDocsProvider =
    StateNotifierProvider.family.autoDispose<PaginatedDocsNotifier, PaginatedDocsState, String>((ref, collection) {
  final user = ref.watch(currentUserProvider);
  ref.watch(dataRefreshTickProvider);
  final repo = ref.watch(entityRepoProvider);
  return PaginatedDocsNotifier(repo, collection, isLoggedIn: user != null);
});

class PaginatedTreasuryTxState {
  const PaginatedTreasuryTxState({
    this.items = const [],
    this.currentPage = 0,
    this.lastPage = 1,
    this.total = 0,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.error,
    this.errorMore,
  });

  final List<Map<String, dynamic>> items;
  final int currentPage;
  final int lastPage;
  final int total;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;
  final String? errorMore;

  bool get hasMore => currentPage < lastPage;
}

class PaginatedTreasuryTxNotifier extends StateNotifier<PaginatedTreasuryTxState> {
  PaginatedTreasuryTxNotifier(this._api, this.treasuryId) : super(const PaginatedTreasuryTxState()) {
    loadFirstPage();
  }

  final ApiClient _api;
  final int treasuryId;

  Future<void> loadFirstPage() async {
    state = const PaginatedTreasuryTxState(isLoading: true);
    try {
      final res = await _api.getPaginated('/treasuries/$treasuryId/transactions', query: const {'page': 1});
      if (!mounted) return;
      state = PaginatedTreasuryTxState(
        items: res.items,
        currentPage: res.currentPage,
        lastPage: res.lastPage,
        total: res.total,
        isLoading: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = PaginatedTreasuryTxState(isLoading: false, error: '$e');
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    state = PaginatedTreasuryTxState(
      items: state.items,
      currentPage: state.currentPage,
      lastPage: state.lastPage,
      total: state.total,
      isLoading: false,
      isLoadingMore: true,
    );
    try {
      final res = await _api.getPaginated(
        '/treasuries/$treasuryId/transactions',
        query: {'page': state.currentPage + 1},
      );
      if (!mounted) return;
      final existingIds = {for (final x in state.items) '${x['id'] ?? ''}'};
      final merged = <Map<String, dynamic>>[
        ...state.items,
        for (final x in res.items)
          if ('${x['id'] ?? ''}'.isEmpty || !existingIds.contains('${x['id']}')) x,
      ];
      state = PaginatedTreasuryTxState(
        items: merged,
        currentPage: res.currentPage,
        lastPage: res.lastPage,
        total: res.total,
        isLoading: false,
        isLoadingMore: false,
      );
    } catch (e) {
      if (!mounted) return;
      state = PaginatedTreasuryTxState(
        items: state.items,
        currentPage: state.currentPage,
        lastPage: state.lastPage,
        total: state.total,
        isLoading: false,
        isLoadingMore: false,
        errorMore: '$e',
      );
    }
  }
}

final paginatedTreasuryTxProvider =
    StateNotifierProvider.family.autoDispose<PaginatedTreasuryTxNotifier, PaginatedTreasuryTxState, int>((ref, treasuryId) {
  ref.watch(dataRefreshTickProvider);
  return PaginatedTreasuryTxNotifier(ref.watch(apiClientProvider), treasuryId);
});
