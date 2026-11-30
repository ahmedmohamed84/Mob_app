import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import 'in_app_pdf_viewer.dart';

/// Monthly Financial Summary Report powered directly by `GET /api/v1/reports/financial-summary`.
class FinanceReportPage extends ConsumerStatefulWidget {
  const FinanceReportPage({super.key});
  @override
  ConsumerState<FinanceReportPage> createState() => _FinanceReportPageState();
}

class _FinanceReportPageState extends ConsumerState<FinanceReportPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final from = dayKey(DateTime(_m.year, _m.month, 1));
    final lastDay = DateTime(_m.year, _m.month + 1, 0);
    final to = dayKey(lastDay);
    final summaryAsync = ref.watch(financialSummaryProvider((from, to)));
    final currency = ref.watch(currencySymbolProvider);

    Widget row(String l, double v, {Color? c, bool bold = false, String? suffix}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500))),
            Text(
              '${money(v)} ${suffix ?? currency}',
              style: TextStyle(fontWeight: FontWeight.w800, color: c ?? AppColors.ink),
            ),
          ]),
        );

    return NavyScaffold(
      title: 'الملخص والتقارير المالية',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            onPressed: () => setState(() => _m = DateTime(_m.year, _m.month - 1)),
            icon: const Icon(Icons.chevron_right),
          ),
          Text(monthKey(_m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(
            onPressed: () => setState(() => _m = DateTime(_m.year, _m.month + 1)),
            icon: const Icon(Icons.chevron_left),
          ),
        ]),
        summaryAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Panel(
            accent: AppColors.danger,
            child: Text('$e', style: const TextStyle(color: AppColors.danger)),
          ),
          data: (d) {
            final sales = numOf(d['sales_total']);
            final collections = numOf(d['collections_total']);
            final purchases = numOf(d['purchases_total']);
            final supPayments = numOf(d['supplier_payments_total']);
            final expenses = numOf(d['expenses_total']);
            final netCashflow = numOf(d['net_cashflow']);
            final prodM3 = numOf(d['production_m3']);
            final receivables = numOf(d['total_customer_receivables']);
            final payables = numOf(d['total_supplier_payables']);

            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('الإنتاج والمبيعات والتحصيل', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  row('إجمالي الإنتاج المنفذ', prodM3, suffix: 'م³', c: AppColors.blue),
                  row('إجمالي فواتير المبيعات', sales, c: AppColors.success),
                  row('إجمالي التحصيلات من العملاء', collections, c: AppColors.success),
                ]),
              ),
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('المشتريات والمدفوعات والمصروفات', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  row('فواتير مشتريات الخامات', purchases),
                  row('المسدّد للموردين', supPayments),
                  row('المصروفات التشغيلية والعامة', expenses, c: AppColors.warning),
                ]),
              ),
              Panel(
                accent: netCashflow >= 0 ? AppColors.success : AppColors.danger,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  row(
                    'صافي التدفق النقدي للفترة',
                    netCashflow,
                    c: netCashflow >= 0 ? AppColors.success : AppColors.danger,
                    bold: true,
                  ),
                  const Text(
                    'يُحسب من السيرفر = التحصيلات الفعليّة - مدفوعات الموردين - المصروفات خلال الفترة المختارة.',
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ]),
              ),
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('إجمالي المديونيات الحالية بالنظام', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 6),
                  row('مستحقات على العملاء (مدينون)', receivables, c: AppColors.blue, bold: true),
                  row('مستحقات للموردين (دائنون)', payables, c: AppColors.danger, bold: true),
                ]),
              ),
              Panel(
                accent: AppColors.blue,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('معاينة وطباعة التقارير الرسمية داخل التطبيق', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ActionChip(
                      avatar: const Icon(Icons.picture_as_pdf_rounded, size: 18, color: AppColors.danger),
                      label: const Text('ميزان المراجعة'),
                      onPressed: () => showReportOptionsAndOpen(
                        context,
                        ref,
                        title: 'ميزان المراجعة',
                        type: 'trial_balance',
                        defaultFromDate: from,
                        defaultToDate: to,
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.local_shipping_rounded, size: 18, color: AppColors.blue),
                      label: const Text('تقرير رحلات السائقين'),
                      onPressed: () => showReportOptionsAndOpen(
                        context,
                        ref,
                        title: 'تقرير رحلات السائقين',
                        type: 'driver_trips',
                        showDriverPicker: true,
                        defaultFromDate: from,
                        defaultToDate: to,
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.inventory_2_rounded, size: 18, color: AppColors.warning),
                      label: const Text('عهدة الأسمنت العام'),
                      onPressed: () => showReportOptionsAndOpen(
                        context,
                        ref,
                        title: 'كشف عهدة الأسمنت العام',
                        type: 'general_cement_soa',
                        showMaterialPicker: true,
                        defaultFromDate: from,
                        defaultToDate: to,
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.point_of_sale_rounded, size: 18, color: AppColors.success),
                      label: const Text('ملخص المبيعات'),
                      onPressed: () => showReportOptionsAndOpen(
                        context,
                        ref,
                        title: 'تقرير ملخص المبيعات',
                        type: 'sales_summary_report',
                        defaultFromDate: from,
                        defaultToDate: to,
                      ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.apartment_rounded, size: 18, color: AppColors.navy),
                      label: const Text('أرصدة العملاء'),
                      onPressed: () => openInAppPdf(context, ref, title: 'قائمة أرصدة العملاء', type: 'customers_list'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.store_rounded, size: 18, color: AppColors.navy),
                      label: const Text('أرصدة الموردين'),
                      onPressed: () => openInAppPdf(context, ref, title: 'قائمة أرصدة الموردين', type: 'suppliers_list'),
                    ),
                  ]),
                ]),
              ),
            ]);
          },
        ),
      ]),
    );
  }
}
