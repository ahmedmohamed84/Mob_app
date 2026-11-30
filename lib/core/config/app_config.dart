import 'package:flutter/material.dart';

class AppConfig {
  static const appName = 'AERQON';
  static const appSubtitle = 'نظام إدارة محطات الخرسانة الجاهزة';
  static const defaultCurrencySymbol = 'د.ل.';
}

/// Paid/licensed feature slug matching Laravel SystemDiagnosticProvider::getAvailableFeatures()
class Feature {
  const Feature(this.slug, this.title, this.desc, this.icon);
  final String slug, title, desc;
  final IconData icon;
}

const kFeatures = <Feature>[
  Feature(
    'mobile_api',
    'ربط تطبيق الموبايل (REST API)',
    'الاتصال المباشر بسيرفر المحطة ومزامنة العمليات لحظياً',
    Icons.smartphone_rounded,
  ),
  Feature(
    'multi_branch',
    'إدارة الفروع المتعددة',
    'التبديل اللحظي بين فروع ومواقع المحطات وتقارير الفروع الموحدة',
    Icons.hub_rounded,
  ),
  Feature(
    'fleet_maintenance',
    'الأسطول والصيانة والوقود',
    'متابعة الخلاطات والمضخات والمعدات واستهلاك الوقود وسجلات الصيانة',
    Icons.local_shipping_rounded,
  ),
  Feature(
    'qc_lab',
    'المختبر وضبط الجودة',
    'فحوصات الخرسانة (7 و 28 يوم) وتصميم الخلطات ومكوناتها',
    Icons.science_rounded,
  ),
  Feature(
    'advanced_payroll',
    'شؤون الموظفين والرواتب المتقدمة',
    'الحضور والانصراف، السلف، الإجازات، الجزاءات، ومسيرات الرواتب',
    Icons.badge_rounded,
  ),
  Feature(
    'pump_scheduling',
    'جدولة وحجز المضخات',
    'إدارة مواعيد وحجوزات مضخات الخرسانة في مواقع الصب',
    Icons.water_rounded,
  ),
  Feature(
    'plc_sync',
    'الربط بمحطة الخلط (PLC)',
    'استقبال تذاكر الإنتاج آلياً من وحدة تحكم المحطة',
    Icons.memory_rounded,
  ),
];

/// Module key -> Laravel enabled_features slug (null = core ERP module always included).
const kModuleFeature = <String, String?>{
  'execution': null,
  'customers': null,
  'sales': null,
  'treasury': null,
  'suppliers': null,
  'warehouse': null,
  'expenses': null,
  'cheques': null,
  'quotations': null,
  'reports': null,
  'intelligence': null,
  'equipment': 'fleet_maintenance',
  'pumps': 'pump_scheduling',
  'lab': 'qc_lab',
  'mixes': null,
  'hr': 'advanced_payroll',
};
