import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class EmployeesPage extends ConsumerWidget {
  const EmployeesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        employeeDef,
        canAdd: false,
        onTap: (d) async {
          try {
            await ref.read(entityRepoProvider).openPdf('employee_statement', d.intId);
          } catch (err) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
            }
          }
        },
      );
}

class PenaltiesPage extends ConsumerWidget {
  const PenaltiesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = ref.watch(docsProvider('penalties'));
    final currency = ref.watch(currencySymbolProvider);
    return NavyScaffold(
      title: 'الجزاءات الإدارية للموظفين',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: asyncList.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e', style: const TextStyle(color: AppColors.danger))),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.gavel_outlined, text: 'لا توجد جزاءات إدارية مسجلة');
          }
          return Column(children: [
            for (final p in list)
              Panel(
                accent: AppColors.danger,
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.s('employeeName'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(
                        [
                          dateStr(p.data['date'] ?? p.data['created_at']),
                          if (p.n('penalty_days') > 0) '${money(p.n('penalty_days'))} يوم',
                          p.s('notes'),
                        ].where((x) => x.isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ]),
                  ),
                  if (p.n('penalty') > 0)
                    Pill('${money(p.n('penalty'))} $currency', AppColors.danger)
                  else if (p.n('penalty_days') > 0)
                    Pill('${money(p.n('penalty_days'))} يوم', AppColors.warning),
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

class AdvancesPage extends StatelessWidget {
  const AdvancesPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(advanceDef);
}

class LeavesPage extends ConsumerWidget {
  const LeavesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        leaveDef,
        onTap: (d) async {
          final r = await showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('طلب إجازة - ${d.s('employeeName')}'),
              content: Text('الحالة الحالية: ${leaveStatusAr[d.s('status')] ?? d.s('status')}'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, 'rejected'), child: const Text('رفض')),
                PFilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
                  onPressed: () => Navigator.pop(ctx, 'approved'),
                  child: const Text('موافقة'),
                ),
              ],
            ),
          );
          if (r != null) {
            try {
              await ref.read(entityRepoProvider).updateLeaveStatus(d.intId, r);
            } catch (err) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
              }
            }
          }
        },
      );
}

// =====================================================================
// Daily Attendance & Overtime Connected to POST /api/v1/attendances
// =====================================================================

class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key});
  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  DateTime _day = DateTime.now();

  Future<void> _overtimeDialog(Doc emp, String dateStrKey, Doc? existing) async {
    final c = TextEditingController(
      text: existing != null && existing.n('otVal') > 0 ? '${existing.n('otVal')}' : '',
    );
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ساعات إضافي - ${emp.s('name')}'),
        content: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: 'عدد الساعات الإضافية'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          PFilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(ctx, parseNum(c.text)),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (v != null) {
      await ref.read(entityRepoProvider).recordAttendance(
            employeeId: emp.intId,
            date: dateStrKey,
            status: existing?.s('status').isNotEmpty == true ? existing!.s('status') : 'present',
            overtimeHours: v,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = dayKey(_day);
    final emps = ref.watch(docsProvider('employees')).valueOrNull ?? const <Doc>[];
    final allAtt = ref.watch(docsProvider('attendances')).valueOrNull ?? const <Doc>[];
    final attByEmp = <int, Doc>{
      for (final a in allAtt)
        if (a.s('date').startsWith(key)) intOf(a.data['employee_id']): a,
    };
    final repo = ref.read(entityRepoProvider);
    const statusLabels = {'present': 'حاضر', 'absent': 'غائب', 'late': 'متأخر', 'leave': 'إجازة'};

    return NavyScaffold(
      title: 'الحضور والانصراف اليومي',
      scroll: false,
      onRefresh: () async => repo.refreshAll(),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1))),
            icon: const Icon(Icons.chevron_right),
          ),
          TextButton(
            onPressed: () async {
              final p = await showDatePicker(
                  context: context, initialDate: _day, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (p != null) setState(() => _day = p);
            },
            child: Text(dateStr(_day), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          IconButton(
            onPressed: () => setState(() => _day = _day.add(const Duration(days: 1))),
            icon: const Icon(Icons.chevron_left),
          ),
        ]),
        Expanded(
          child: emps.isEmpty
              ? const EmptyState(icon: Icons.badge_outlined, text: 'لا يوجد عاملون مسجلون حالياً')
              : ListView.builder(
                  itemCount: emps.length,
                  itemBuilder: (_, i) {
                    final e = emps[i];
                    final a = attByEmp[e.intId];
                    final st = a?.s('status') ?? '';
                    final nowTime = DateFormat('HH:mm', 'en').format(DateTime.now());
                    return Appear(
                      index: i,
                      child: Panel(
                        accent: st == 'present'
                            ? AppColors.success
                            : (st == 'absent' ? AppColors.danger : (st.isNotEmpty ? AppColors.warning : null)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text(e.s('name'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            ),
                            Pill(
                              statusLabels[st] ?? 'لم يُسجّل',
                              st == 'present' ? AppColors.success : (st == 'absent' ? AppColors.danger : Colors.black45),
                            ),
                          ]),
                          if (a != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'دخول: ${timeStr(a.data['check_in'])} • انصراف: ${timeStr(a.data['check_out'])} • إضافي: ${money(a.n('otVal'))} س',
                                style: const TextStyle(fontSize: 12, color: Colors.black54),
                              ),
                            ),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 4, children: [
                            ActionChip(
                              label: const Text('حضور الآن'),
                              onPressed: () => repo.recordAttendance(
                                employeeId: e.intId,
                                date: key,
                                status: 'present',
                                checkIn: nowTime,
                              ),
                            ),
                            ActionChip(
                              label: const Text('انصراف الآن'),
                              onPressed: () => repo.recordAttendance(
                                employeeId: e.intId,
                                date: key,
                                status: 'present',
                                checkIn: a?.s('check_in').isNotEmpty == true ? a!.s('check_in') : null,
                                checkOut: nowTime,
                              ),
                            ),
                            ActionChip(
                              label: const Text('غائب'),
                              onPressed: () => repo.recordAttendance(employeeId: e.intId, date: key, status: 'absent'),
                            ),
                            ActionChip(
                              label: const Text('+ إضافي'),
                              onPressed: () => _overtimeDialog(e, key, a),
                            ),
                          ]),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

// =====================================================================
// Official Salary & Overtime Disbursements Viewer (/api/v1/salary-payments)
// =====================================================================

class PayrollPage extends ConsumerStatefulWidget {
  const PayrollPage({super.key});
  @override
  ConsumerState<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends ConsumerState<PayrollPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  Widget build(BuildContext context) {
    final mk = monthKey(_m);
    final mkAlt = '${_m.month.toString().padLeft(2, '0')}-${_m.year}';
    final currency = ref.watch(currencySymbolProvider);
    final payments = (ref.watch(docsProvider('salaryPayments')).valueOrNull ?? const <Doc>[]).where((p) {
      final m = p.s('month_year').isNotEmpty ? p.s('month_year') : p.s('month');
      if (m == mk || m == mkAlt) return true;
      return sameMonth(p.d('payment_date') ?? p.d('created_at'), _m);
    }).toList();

    double amountOf(Doc p) => p.n('paid_amount') > 0
        ? p.n('paid_amount')
        : (p.n('total_amount') > 0 ? p.n('total_amount') : p.n('amount'));

    final totalPaid = payments.fold<double>(0, (s, p) => s + amountOf(p));

    return NavyScaffold(
      title: 'مسير الرواتب والإضافي المنصرف',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            onPressed: () => setState(() => _m = DateTime(_m.year, _m.month - 1)),
            icon: const Icon(Icons.chevron_right),
          ),
          Text(mk, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          IconButton(
            onPressed: () => setState(() => _m = DateTime(_m.year, _m.month + 1)),
            icon: const Icon(Icons.chevron_left),
          ),
        ]),
        Panel(
          accent: AppColors.blue,
          child: Row(children: [
            const Expanded(child: Text('إجمالي المنصرف في هذا الشهر', style: TextStyle(fontWeight: FontWeight.w700))),
            Text(
              '${money(totalPaid)} $currency',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.navy),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Wrap(spacing: 8, runSpacing: 6, children: [
            ActionChip(
              avatar: const Icon(Icons.picture_as_pdf_rounded, size: 17, color: AppColors.danger),
              label: const Text('كشف الرواتب PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onPressed: () async {
                try {
                  await ref.read(entityRepoProvider).openPdf('payroll_sheet', null, {'month_year': mkAlt});
                } catch (err) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                  }
                }
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.picture_as_pdf_rounded, size: 17, color: AppColors.blue),
              label: const Text('كشف الإضافي PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onPressed: () async {
                try {
                  await ref.read(entityRepoProvider).openPdf('overtime_sheet', null, {'month_year': mkAlt});
                } catch (err) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                  }
                }
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.table_view_rounded, size: 17, color: AppColors.success),
              label: const Text('تصدير Excel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              onPressed: () async {
                try {
                  await ref.read(entityRepoProvider).openExcel('payroll_sheet', null, {'month_year': mkAlt});
                } catch (err) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                  }
                }
              },
            ),
          ]),
        ),
        if (payments.isEmpty)
          const EmptyState(icon: Icons.payments_outlined, text: 'لا توجد دفعات رواتب أو إضافي مسجلة لهذا الشهر'),
        for (final p in payments)
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () async {
              try {
                await ref.read(entityRepoProvider).openPdf('salary_payment', p.intId);
              } catch (err) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                }
              }
            },
            child: Panel(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.s('employeeName'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(
                      [
                        if (p.s('accountName').isNotEmpty) p.s('accountName'),
                        if (p.s('treasuryName').isNotEmpty) 'من: ${p.s('treasuryName')}',
                        if (p.n('advance_deduction') > 0) 'خصم سلف: ${money(p.n('advance_deduction'))}',
                        dateStr(p.data['payment_date'] ?? p.data['created_at']),
                        p.s('notes'),
                      ].where((x) => x.isNotEmpty).join(' • '),
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(
                    '${money(amountOf(p))} $currency',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success, fontSize: 15),
                  ),
                  const Icon(Icons.picture_as_pdf_rounded, size: 16, color: Colors.black38),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }
}
