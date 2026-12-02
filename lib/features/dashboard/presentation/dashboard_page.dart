import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/entity_repo.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user == null) return const SizedBox.shrink();

    final plantName = ref.watch(plantNameProvider);
    final currency = ref.watch(currencySymbolProvider);
    final dashAsync = ref.watch(dashboardDataProvider);
    final tickets = ref.watch(docsProvider('tickets')).valueOrNull ?? const <Doc>[];
    final first = user.name.trim().isNotEmpty ? user.name.trim().split(' ').first : user.email.split('@').first;
    final now = DateTime.now();

    return Scaffold(
      backgroundColor: AppColors.navy,
      bottomNavigationBar: const AppBottomNav(current: 0),
      body: Column(children: [
        Stack(children: [
          SizedBox(
            height: 220,
            width: double.infinity,
            child: Image.asset('assets/images/aerqon_home.jpg', fit: BoxFit.cover, alignment: Alignment.center),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: .55), AppColors.navy.withValues(alpha: .65)],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        now.hour < 12 ? 'صباح الخير' : 'مساء الخير',
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      Text(
                        first,
                        style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${user.primaryRole.labelAr} • $plantName',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      Text(arabicDate(now), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ]),
                  ),
                  const Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    SyncBadge(light: true),
                    SizedBox(height: 8),
                    BranchChipButton(light: true),
                  ]),
                ]),
              ]),
            ),
          ),
        ]),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.lightGray,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: RefreshIndicator(
              onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: dashAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Panel(
                    accent: AppColors.danger,
                    child: Column(children: [
                      Text('$e', style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      POutlinedButton(
                        onPressed: () => ref.read(entityRepoProvider).refreshAll(),
                        child: const Text('إعادة التحميل'),
                      ),
                    ]),
                  ),
                  data: (dash) {
                    final kpis = dash['kpis'] is Map
                        ? Map<String, dynamic>.from(dash['kpis'] as Map)
                        : const <String, dynamic>{};
                    final treasuries = dash['treasuries'] is List
                        ? (dash['treasuries'] as List)
                            .whereType<Map>()
                            .map((t) => Map<String, dynamic>.from(t))
                            .toList()
                        : const <Map<String, dynamic>>[];

                    final prodToday = numOf(kpis['production_today_m3']);
                    final prodMonth = numOf(kpis['production_month_m3']);
                    final salesToday = numOf(kpis['sales_today']);
                    final salesMonth = numOf(kpis['sales_month']);
                    final colToday = numOf(kpis['collections_today']);
                    final colMonth = numOf(kpis['collections_month']);
                    final expToday = numOf(kpis['expenses_today']);
                    final expMonth = numOf(kpis['expenses_month']);
                    final custCount = intOf(kpis['customers_count']);
                    final supCount = intOf(kpis['suppliers_count']);
                    final pendingCheques = intOf(kpis['pending_cheques_count']);
                    final totalTreasury = treasuries.fold<double>(0, (s, t) => s + numOf(t['balance']));

                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (user.can('execution')) ...[
                        const SectionTitle('مؤشرات الإنتاج والمبيعات'),
                        _grid([
                          KpiTile(
                            'إنتاج اليوم',
                            money(prodToday),
                            'م³',
                            Icons.water_drop_rounded,
                            AppColors.blue,
                            AppColors.blueTint,
                            sub: 'الشهر: ${money(prodMonth)} م³',
                            onTap: () => context.go('/execution'),
                          ),
                          KpiTile(
                            'مبيعات اليوم',
                            money(salesToday),
                            currency,
                            Icons.point_of_sale_rounded,
                            AppColors.success,
                            AppColors.greenTint,
                            sub: 'الشهر: ${money(salesMonth)} $currency',
                            onTap: () => context.go('/execution'),
                          ),
                        ]),
                      ],
                      if (user.can('treasury')) ...[
                        const SectionTitle('الموقف المالي والخزائن'),
                        _grid([
                          KpiTile(
                            'إجمالي الخزائن',
                            money(totalTreasury),
                            currency,
                            Icons.account_balance_wallet_rounded,
                            AppColors.blue,
                            AppColors.blueTint,
                            sub: '${treasuries.length} خزينة نشطة',
                            onTap: () => context.push('/treasury'),
                          ),
                          KpiTile(
                            'تحصيلات اليوم',
                            money(colToday),
                            currency,
                            Icons.trending_up_rounded,
                            AppColors.success,
                            AppColors.greenTint,
                            sub: 'الشهر: ${money(colMonth)} $currency',
                            onTap: () => context.go('/customers'),
                          ),
                          KpiTile(
                            'مصروفات اليوم',
                            money(expToday),
                            currency,
                            Icons.receipt_long_rounded,
                            AppColors.warning,
                            AppColors.orangeTint,
                            sub: 'الشهر: ${money(expMonth)} $currency',
                            onTap: () => context.push('/expenses'),
                          ),
                          KpiTile(
                            'شيكات قيد التحصيل',
                            '$pendingCheques',
                            'شيك',
                            Icons.payments_outlined,
                            AppColors.navy,
                            AppColors.blueTint,
                            sub: '$custCount عميل • $supCount مورد',
                            onTap: () => context.push('/cheques'),
                          ),
                        ]),
                        if (treasuries.isNotEmpty) ...[
                          const SectionTitle('أرصدة الخزائن والعُهد'),
                          SizedBox(
                            height: 92,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: treasuries.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (_, i) {
                                final tr = treasuries[i];
                                final bName = tr['branch'] is Map ? '${(tr['branch'] as Map)['name'] ?? ''}' : '';
                                return InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => context.push('/treasury'),
                                  child: Container(
                                    width: 185,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${tr['name'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                        ),
                                        Text(
                                          '${money(numOf(tr['balance']))} $currency',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 16,
                                            color: AppColors.blue,
                                          ),
                                        ),
                                        if (bName.isNotEmpty)
                                          Text(bName, style: const TextStyle(fontSize: 10, color: Colors.black54)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                      if (user.can('execution')) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SectionTitle('آخر تذاكر الإنتاج (البونات)'),
                            TextButton(onPressed: () => context.go('/execution'), child: const Text('عرض الكل')),
                          ],
                        ),
                        if (tickets.isEmpty)
                          const Panel(child: Text('لا توجد بونات مسجلة بعد. اضغط على تبويب التنفيذ لإصدار بون جديد.')),
                        for (var i = 0; i < tickets.take(5).length; i++)
                          Appear(
                            index: i,
                            child: Panel(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppColors.blueTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.local_shipping_rounded, color: AppColors.blue),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(
                                      tickets[i].s('customerName').isNotEmpty
                                          ? tickets[i].s('customerName')
                                          : tickets[i].s('ticket_number'),
                                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink),
                                    ),
                                    Text(
                                      [
                                        tickets[i].s('ticket_number'),
                                        tickets[i].s('mixName'),
                                        dateStr(tickets[i].data['ticket_date']),
                                      ].where((x) => x.isNotEmpty).join(' • '),
                                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                                    ),
                                  ]),
                                ),
                                Pill('${money(tickets[i].n('quantity_m3'))} م³', AppColors.success),
                              ]),
                            ),
                          ),
                      ],
                    ]);
                  },
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

Widget _grid(List<Widget> kids) => LayoutBuilder(
      builder: (_, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1000
            ? (kids.length >= 4 ? 4 : kids.length)
            : (w >= 640 ? (kids.length >= 3 ? 3 : kids.length) : 2);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: kids.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols.clamp(1, 4),
            mainAxisExtent: 106,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemBuilder: (_, i) => kids[i],
        );
      },
    );
