import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

Future<String?> _pickStatus(BuildContext context, String title, Map<String, String> options, String current) =>
    showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(title),
        children: [
          for (final e in options.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, e.key),
              child: Row(children: [
                Icon(e.key == current ? Icons.radio_button_checked : Icons.radio_button_off, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(e.value)),
              ]),
            ),
        ],
      ),
    );

class ExpensesPage extends StatelessWidget {
  const ExpensesPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(expenseDef);
}

class ChequesPage extends ConsumerWidget {
  const ChequesPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        chequeDef,
        tabs: [
          ('الكل', (_) => true),
          ('قيد التحصيل', (d) => d.s('status') == 'pending'),
          ('محصّلة', (d) => d.s('status') == 'cleared'),
          ('مرتدة', (d) => d.s('status') == 'bounced'),
        ],
        onTap: (d) async {
          final s = await _pickStatus(context, 'تحديث حالة شيك #${d.s('cheque_number')}', chequeStatusAr, d.s('status'));
          if (s == null || s == d.s('status')) return;
          try {
            await ref.read(entityRepoProvider).updateChequeStatus(
                  chequeId: d.intId,
                  status: s,
                );
          } catch (err) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
            }
          }
        },
      );
}

class QuotationsPage extends ConsumerWidget {
  const QuotationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        quotationDef,
        onTap: (d) async {
          try {
            await ref.read(entityRepoProvider).openPdf('quotation', d.intId);
          } catch (err) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
            }
          }
        },
      );
}

class PumpsPage extends StatelessWidget {
  const PumpsPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(pumpBookingDef);
}

class LabPage extends StatelessWidget {
  const LabPage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(concreteTestDef);
}

/// Rich Mix Designs Viewer connected to `/api/v1/mix-designs` showing full components & quantities per m³.
class MixesPage extends ConsumerWidget {
  const MixesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mixesAsync = ref.watch(docsProvider('mixDesigns'));
    final currency = ref.watch(currencySymbolProvider);

    return NavyScaffold(
      title: 'تصميم الخلطات الخرسانية',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: mixesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e', style: const TextStyle(color: AppColors.danger))),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(icon: Icons.layers_outlined, text: 'لا توجد خلطات معرفة في النظام');
          }
          return Column(children: [
            for (final m in list)
              Panel(
                accent: AppColors.blue,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text(m.s('name'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                    if (m.n('base_price_per_m3') > 0)
                      Pill('${money(m.n('base_price_per_m3'))} $currency / م³', AppColors.success),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (m.s('code').isNotEmpty) 'كود: ${m.s('code')}',
                      if (m.s('effort_content').isNotEmpty) 'الجهد: ${m.s('effort_content')}',
                      if (m.s('cement_content').isNotEmpty) 'الأسمنت: ${m.s('cement_content')}',
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  if (m.listOf('components').isNotEmpty) ...[
                    const Divider(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final c in m.listOf('components'))
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              '${(c['material'] is Map ? (c['material'] as Map)['name'] : '') ?? 'خامة'}: ${money(numOf(c['qty_per_m3']))}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                      ],
                    ),
                  ],
                ]),
              ),
          ]);
        },
      ),
    );
  }
}

Future<void> reviewRecommendation(BuildContext context, WidgetRef ref, Doc d) async {
  final s = await _pickStatus(context, d.s('title'), recStatusAr, d.s('status'));
  if (s == null) return;
  await ref.read(entityRepoProvider).updateRecommendationStatus(d.id, s);
}

class RecommendationsPage extends ConsumerWidget {
  const RecommendationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => EntityPage(
        recommendationDef,
        tabs: [
          ('الكل', (_) => true),
          ('بانتظار الاعتماد', (d) => d.s('status') == 'pending'),
          ('معتمدة', (d) => d.s('status') == 'approved' || d.s('status') == 'executed'),
        ],
        onTap: (d) => reviewRecommendation(context, ref, d),
      );
}
