import 'package:flutter/material.dart';

import '../util/fmt.dart';
import 'entity.dart';

String _s(Map<String, dynamic> d, String k) => d[k] == null ? '' : '${d[k]}';
String _join(List<String> p) => p.where((e) => e.trim().isNotEmpty).join(' • ');

final customerDef = EntityDef(
  collection: 'customers',
  icon: Icons.apartment_rounded,
  title: 'العملاء',
  singular: 'عميل',
  canDelete: true,
  fields: const [
    FieldDef('name', 'اسم العميل', FT.text),
    FieldDef('phone', 'رقم الهاتف', FT.text, required: false),
    FieldDef('project_name', 'المشروع / الموقع', FT.text, required: false),
    FieldDef('address', 'العنوان', FT.text, required: false),
    FieldDef('opening_balance', 'رصيد افتتاحي', FT.number, required: false, allowZero: true, initial: 0),
    FieldDef(
      'activity_type',
      'نوع النشاط',
      FT.choice,
      initial: 'concrete',
      options: [('concrete', 'خرسانة جاهزة'), ('trading', 'توريدات'), ('both', 'خرسانة وتوريدات')],
    ),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'code'), _s(d, 'project_name'), _s(d, 'phone')]),
  trailingOf: (d, cur) => '${money(numOf(d['balance']))} $cur',
);

final supplierDef = EntityDef(
  collection: 'suppliers',
  icon: Icons.store_rounded,
  title: 'الموردون',
  singular: 'مورد',
  fields: const [
    FieldDef('name', 'اسم المورد', FT.text),
    FieldDef('phone', 'رقم الهاتف', FT.text, required: false),
    FieldDef('address', 'العنوان', FT.text, required: false),
    FieldDef('opening_balance', 'رصيد افتتاحي (له)', FT.number, required: false, allowZero: true, initial: 0),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'code'), _s(d, 'phone')]),
  trailingOf: (d, cur) => '${money(numOf(d['balance']))} $cur',
);

final materialDef = EntityDef(
  collection: 'materials',
  icon: Icons.inventory_2_rounded,
  title: 'المخازن والخامات',
  singular: 'خامة',
  fields: const [
    FieldDef('name', 'اسم الخامة', FT.text),
    FieldDef('code', 'كود الصنف (يُولَّد تلقائياً إذا تُرك فارغاً)', FT.text, required: false),
    FieldDef('min_stock', 'حد التنبيه الأدنى', FT.number, required: false, allowZero: true, initial: 0),
    FieldDef('purchase_price', 'سعر الشراء الاسترشادي', FT.number, required: false, allowZero: true, initial: 0),
  ],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([
        _s(d, 'code'),
        _s(d, 'categoryName'),
        if (_s(d, 'unitName').isNotEmpty) 'الوحدة: ${_s(d, 'unitName')}',
      ]),
  trailingOf: (d, _) {
    final qty = numOf(d['stockQty']);
    final min = numOf(d['minQty']);
    final low = min > 0 && qty <= min;
    return '${money(qty)} ${_s(d, 'unitName')}${low ? ' ⚠️' : ''}';
  },
);

final expenseDef = EntityDef(
  collection: 'expenses',
  icon: Icons.receipt_long_rounded,
  title: 'المصروفات التشغيلية',
  singular: 'مصروف',
  canDelete: true,
  fields: const [
    FieldDef('category', 'بند الحساب الرئيسي (شجرة الحسابات)', FT.ref, ref: 'expenseCategories', refLabelKey: 'displayLabel'),
    FieldDef('treasury', 'من الخزينة', FT.ref, ref: 'treasuries'),
    FieldDef(
      'payment_method',
      'طريقة الدفع',
      FT.choice,
      initial: 'cash',
      options: [
        ('cash', 'نقداً'),
        ('bank_transfer', 'تحويل بنكي (تُحتسب عمولة 1‰ تلقائياً)'),
        ('check', 'شيك'),
      ],
    ),
    FieldDef('description', 'الوصف / التفصيل العام', FT.text),
    FieldDef('amount', 'صافي المبلغ الإجمالي', FT.number),
    FieldDef('expense_date', 'تاريخ الصرف', FT.date),
    FieldDef('notes', 'ملاحظات إضافية', FT.multiline, required: false),
  ],
  titleOf: (d) => _s(d, 'displayTitle').isNotEmpty
      ? _s(d, 'displayTitle')
      : (_s(d, 'accountName').isNotEmpty ? _s(d, 'accountName') : 'مصروف #${_s(d, 'id')}'),
  subtitleOf: (d) => _join([_s(d, 'accountName'), _s(d, 'treasuryName'), dateStr(d['expense_date'])]),
  trailingOf: (d, cur) => '${money(numOf(d['amount']))} $cur',
);

const chequeStatusAr = {
  'pending': 'قيد التحصيل',
  'cleared': 'محصّل / مصروف',
  'bounced': 'مرتد',
  'cancelled': 'ملغى',
};

final chequeDef = EntityDef(
  collection: 'cheques',
  icon: Icons.payments_outlined,
  title: 'الشيكات والأوراق التجارية',
  singular: 'شيك',
  fields: const [
    FieldDef('type', 'نوع الشيك', FT.choice, initial: 'incoming', options: [
      ('incoming', 'شيك وارد (من عميل)'),
      ('outgoing', 'شيك صادر (لمورد)'),
    ]),
    FieldDef('cheque_number', 'رقم الشيك', FT.text),
    FieldDef('bank_name', 'اسم البنك', FT.text, required: false),
    FieldDef('party_name', 'اسم صاحب الشيك / المستفيد', FT.text, required: false),
    FieldDef('customer', 'العميل (للشيك الوارد)', FT.ref, ref: 'customers', required: false),
    FieldDef('supplier', 'المورد (للشيك الصادر)', FT.ref, ref: 'suppliers', required: false),
    FieldDef('amount', 'قيمة الشيك', FT.number),
    FieldDef('due_date', 'تاريخ الاستحقاق', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
  ],
  titleOf: (d) =>
      '${_s(d, 'type') == 'incoming' ? 'وارد' : 'صادر'} #${_s(d, 'cheque_number')}${_s(d, 'partyName').isEmpty ? '' : ' - ${_s(d, 'partyName')}'}',
  subtitleOf: (d) => _join([
        _s(d, 'bank_name'),
        'استحقاق ${dateStr(d['due_date'])}',
        chequeStatusAr[_s(d, 'status')] ?? _s(d, 'status'),
      ]),
  trailingOf: (d, cur) => '${money(numOf(d['amount']))} $cur',
);

const quoteStatusAr = {'draft': 'مسودة', 'sent': 'مرسل', 'accepted': 'مقبول', 'rejected': 'مرفوض'};

final quotationDef = EntityDef(
  collection: 'quotations',
  icon: Icons.request_quote_rounded,
  title: 'عروض الأسعار',
  singular: 'عرض سعر',
  fields: const [
    FieldDef('customer', 'عميل مسجل (اختياري)', FT.ref, ref: 'customers', required: false),
    FieldDef('customer_name', 'اسم الجهة / العميل', FT.text),
    FieldDef('description', 'بيان البند (مثال: خرسانة جهد 350)', FT.text),
    FieldDef('quantity', 'الكمية (م³)', FT.number),
    FieldDef('unit_price', 'سعر الوحدة', FT.number),
    FieldDef('date', 'تاريخ العرض', FT.date),
    FieldDef('valid_until', 'صالح حتى تاريخ', FT.date),
    FieldDef('notes', 'شروط وملاحظات', FT.multiline, required: false),
  ],
  titleOf: (d) => _s(d, 'customer_name').isNotEmpty ? _s(d, 'customer_name') : _s(d, 'quotation_number'),
  subtitleOf: (d) => _join([
        _s(d, 'quotation_number'),
        dateStr(d['date']),
        quoteStatusAr[_s(d, 'status')] ?? _s(d, 'status'),
      ]),
  trailingOf: (d, cur) => '${money(numOf(d['total_amount']))} $cur',
);

final concreteTestDef = EntityDef(
  collection: 'concreteTests',
  icon: Icons.science_rounded,
  title: 'فحوصات المكعبات والجودة',
  singular: 'فحص خرسانة',
  fields: const [
    FieldDef('ticket', 'تذكرة الإنتاج المرتبطة', FT.ref, ref: 'tickets', refLabelKey: 'ticketLabel'),
    FieldDef('slump_value', 'قيمة الهبوط (Slump)', FT.number, required: false, allowZero: true),
    FieldDef('strength_7d', 'مقاومة الكسر 7 أيام', FT.number, required: false, allowZero: true),
    FieldDef('strength_28d', 'مقاومة الكسر 28 يوم', FT.number, required: false, allowZero: true),
    FieldDef('status', 'النتيجة', FT.choice, initial: 'pending', options: [
      ('pending', 'قيد الانتظار'),
      ('pass', 'ناجح'),
      ('fail', 'راسب'),
    ]),
    FieldDef('test_date', 'تاريخ أخذ العينة', FT.date),
    FieldDef('remarks', 'ملاحظات المعمل', FT.text, required: false),
  ],
  titleOf: (d) => 'عينة بون ${_s(d, 'ticketNo')}',
  subtitleOf: (d) => _join([
        _s(d, 'customerName'),
        _s(d, 'mixName'),
        if (numOf(d['slumpVal']) > 0) 'هبوط ${money(numOf(d['slumpVal']))}',
        dateStr(d['test_date']),
      ]),
  trailingOf: (d, _) {
    final s28 = numOf(d['s28']);
    final s7 = numOf(d['s7']);
    if (s28 > 0) return '28ي: ${money(s28)}';
    if (s7 > 0) return '7ي: ${money(s7)}';
    final st = _s(d, 'status');
    return st == 'pass' ? 'ناجح' : (st == 'fail' ? 'راسب' : 'قيد الانتظار');
  },
);

final pumpBookingDef = EntityDef(
  collection: 'pumpBookings',
  icon: Icons.water_rounded,
  title: 'حجوزات وجدولة المضخات',
  singular: 'حجز مضخة',
  fields: const [
    FieldDef('customer', 'العميل', FT.ref, ref: 'customers'),
    FieldDef('pump', 'المضخة', FT.ref, ref: 'pumps', refLabelKey: 'displayPump'),
    FieldDef('site_location', 'موقع الصب', FT.text, required: false),
    FieldDef('scheduled_at', 'تاريخ الحجز', FT.date),
    FieldDef('remarks', 'ملاحظات العمل', FT.text, required: false),
  ],
  titleOf: (d) => _s(d, 'customerName').isNotEmpty ? _s(d, 'customerName') : 'حجز #${_s(d, 'id')}',
  subtitleOf: (d) => _join([_s(d, 'siteLocation'), _s(d, 'pumpName'), dateStr(d['bookingDate'])]),
  trailingOf: (d, _) {
    const map = {'scheduled': 'مجدول', 'on_site': 'بالموقع', 'finished': 'منتهي', 'cancelled': 'ملغي'};
    return map[_s(d, 'status')] ?? _s(d, 'status');
  },
);

final fuelDef = EntityDef(
  collection: 'fuel',
  icon: Icons.local_gas_station_rounded,
  title: 'استهلاك الوقود',
  singular: 'عملية وقود',
  fields: const [
    FieldDef('truck', 'الشاحنة / الخلاطة (اختياري)', FT.ref, ref: 'trucks', refLabelKey: 'displayPlate', required: false),
    FieldDef('equipment', 'المعدة (اختياري)', FT.ref, ref: 'equipment', refLabelKey: 'displayEquip', required: false),
    FieldDef('driver', 'السائق', FT.ref, ref: 'drivers', required: false),
    FieldDef('liters', 'الكمية باللتر', FT.number),
    FieldDef('price_per_liter', 'سعر اللتر (اختياري - يُؤخذ من الإعدادات)', FT.number, required: false, allowZero: true),
    FieldDef('odometer_reading', 'قراءة العداد', FT.number, required: false, allowZero: true),
    FieldDef('date', 'التاريخ', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
  ],
  titleOf: (d) => _s(d, 'assetName').isNotEmpty ? _s(d, 'assetName') : 'وقود #${_s(d, 'id')}',
  subtitleOf: (d) => _join(['${money(numOf(d['liters']))} لتر', _s(d, 'driverName'), dateStr(d['dateVal'])]),
  trailingOf: (d, cur) => '${money(numOf(d['total_cost']))} $cur',
);

final maintDef = EntityDef(
  collection: 'maintenance',
  icon: Icons.build_rounded,
  title: 'سجلات الصيانة',
  singular: 'عملية صيانة',
  fields: const [
    FieldDef('truck', 'الشاحنة / الخلاطة (اختياري)', FT.ref, ref: 'trucks', refLabelKey: 'displayPlate', required: false),
    FieldDef('equipment', 'المعدة (اختياري)', FT.ref, ref: 'equipment', refLabelKey: 'displayEquip', required: false),
    FieldDef('type', 'نوع الصيانة', FT.choice, initial: 'دورية', options: [
      ('دورية', 'صيانة دورية / زيوت'),
      ('إصلاح عطل', 'إصلاح عطل طارئ'),
      ('إطارات وبطاريات', 'إطارات وبطاريات'),
      ('عمرة', 'عمرة ميكانيكية'),
    ]),
    FieldDef('description', 'تفاصيل الصيانة وقطع الغيار', FT.multiline),
    FieldDef('cost', 'التكلفة الإجمالية', FT.number, allowZero: true),
    FieldDef('maintenance_date', 'تاريخ الصيانة', FT.date),
  ],
  titleOf: (d) => _s(d, 'assetName').isNotEmpty ? _s(d, 'assetName') : _s(d, 'description'),
  subtitleOf: (d) => _join([_s(d, 'maintenance_type'), _s(d, 'description'), dateStr(d['maintenance_date'])]),
  trailingOf: (d, cur) => '${money(numOf(d['costVal']))} $cur',
);

final employeeDef = EntityDef(
  collection: 'employees',
  icon: Icons.badge_rounded,
  title: 'سجل الموظفين والعاملين',
  singular: 'موظف',
  fields: const [],
  titleOf: (d) => _s(d, 'name'),
  subtitleOf: (d) => _join([_s(d, 'codeVal'), _s(d, 'jobTitle'), _s(d, 'phone')]),
  trailingOf: (d, cur) => '${money(numOf(d['salaryVal']))} $cur',
);

final advanceDef = EntityDef(
  collection: 'advances',
  icon: Icons.request_page_rounded,
  title: 'سلف العاملين',
  singular: 'سلفة موظف',
  fields: const [
    FieldDef('employee', 'الموظف', FT.ref, ref: 'employees'),
    FieldDef('treasury', 'الخزينة المنصرف منها', FT.ref, ref: 'treasuries', required: false),
    FieldDef('amount', 'مبلغ السلفة', FT.number),
    FieldDef('advance_date', 'تاريخ الصرف', FT.date),
    FieldDef('notes', 'ملاحظات', FT.text, required: false),
  ],
  titleOf: (d) => _s(d, 'employeeName').isNotEmpty ? _s(d, 'employeeName') : 'سلفة #${_s(d, 'id')}',
  subtitleOf: (d) => _join([
        dateStr(d['advance_date']),
        _s(d, 'treasuryName'),
        _s(d, 'notes'),
      ]),
  trailingOf: (d, cur) => '${money(numOf(d['amount']))} $cur',
);

const leaveStatusAr = {'pending': 'قيد المراجعة', 'approved': 'موافق عليها', 'rejected': 'مرفوضة'};

final leaveDef = EntityDef(
  collection: 'leaves',
  icon: Icons.beach_access_rounded,
  title: 'طلبات الإجازات',
  singular: 'طلب إجازة',
  fields: const [
    FieldDef('employee', 'الموظف', FT.ref, ref: 'employees'),
    FieldDef('type', 'نوع الإجازة', FT.choice, initial: 'annual', options: [
      ('annual', 'سنوية'),
      ('sick', 'مرضية'),
      ('casual', 'عارضة'),
      ('unpaid', 'بدون أجر'),
    ]),
    FieldDef('start_date', 'من تاريخ', FT.date),
    FieldDef('end_date', 'إلى تاريخ', FT.date),
    FieldDef('reason', 'السبب / ملاحظات', FT.text, required: false),
  ],
  titleOf: (d) => _s(d, 'employeeName').isNotEmpty ? _s(d, 'employeeName') : 'إجازة #${_s(d, 'id')}',
  subtitleOf: (d) => '${dateStr(d['start_date'])} ← ${dateStr(d['end_date'])}',
  trailingOf: (d, _) => leaveStatusAr[_s(d, 'status')] ?? _s(d, 'status'),
);

const recStatusAr = {
  'pending': 'بانتظار الاعتماد',
  'approved': 'معتمدة',
  'rejected': 'مرفوضة',
  'executed': 'تم التنفيذ',
};

final recommendationDef = EntityDef(
  collection: 'recommendations',
  icon: Icons.lightbulb_rounded,
  title: 'التوصيات والاعتماد',
  singular: 'توصية',
  fields: const [
    FieldDef('title', 'عنوان التوصية', FT.text),
    FieldDef('description', 'التفاصيل والافتراضات', FT.multiline),
    FieldDef('impact', 'الأثر المتوقع', FT.text, required: false),
  ],
  defaults: {'status': 'pending', 'source': 'manual'},
  titleOf: (d) => _s(d, 'title'),
  subtitleOf: (d) => _join([_s(d, 'description'), dateStr(d['createdAt'])]),
  trailingOf: (d, _) => recStatusAr[_s(d, 'status')] ?? '',
);
