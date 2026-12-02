import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../reports/in_app_pdf_viewer.dart';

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
        onTap: (d) => openInAppPdf(
          context,
          ref,
          title: 'عرض سعر ${d.s('quotation_number')}',
          type: 'quotation',
          id: d.intId,
        ),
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

/// Rich Mix Designs Manager connected to `/api/v1/mix-designs` supporting view, create, edit, and delete.
class MixesPage extends ConsumerWidget {
  const MixesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paginatedDocsProvider('mixDesigns'));
    final currency = ref.watch(currencySymbolProvider);

    return NavyScaffold(
      title: 'تصميم الخلطات الخرسانية',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      bottom: PFilledButton(
        onPressed: () => showSheet(context, const _MixDesignEditorSheet()),
        child: const Text('+ إضافة خلطة خرسانية جديدة'),
      ),
      child: Builder(
        builder: (_) {
          if (state.isLoading && state.items.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.items.isEmpty) {
            return Center(child: Text(state.error!, style: const TextStyle(color: AppColors.danger)));
          }
          final list = state.items;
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
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'تعديل الخلطة',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.blue),
                      onPressed: () => showSheet(context, _MixDesignEditorSheet(existing: m)),
                    ),
                    IconButton(
                      tooltip: 'حذف الخلطة',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.danger),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('حذف خلطة خرسانية'),
                            content: Text('هل تريد حذف الخلطة "${m.s('name')}"؟'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                              PFilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.danger,
                                  minimumSize: const Size(90, 40),
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('حذف'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await ref.read(apiClientProvider).delete('/mix-designs/${m.intId}');
                          ref.read(entityRepoProvider).refreshAll();
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                          }
                        }
                      },
                    ),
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
            PaginationFooter(
              loadedCount: list.length,
              totalCount: state.total,
              currentPage: state.currentPage,
              lastPage: state.lastPage,
              hasMore: state.hasMore,
              isLoadingMore: state.isLoadingMore,
              errorMore: state.errorMore,
              onLoadMore: () => ref.read(paginatedDocsProvider('mixDesigns').notifier).loadMore(),
            ),
          ]);
        },
      ),
    );
  }
}

class _MixCompDraft {
  _MixCompDraft({this.materialId, String qty = ''}) : qtyCtrl = TextEditingController(text: qty);
  int? materialId;
  final TextEditingController qtyCtrl;
  void dispose() => qtyCtrl.dispose();
}

class _MixDesignEditorSheet extends ConsumerStatefulWidget {
  const _MixDesignEditorSheet({this.existing});
  final Doc? existing;

  @override
  ConsumerState<_MixDesignEditorSheet> createState() => _MixDesignEditorSheetState();
}

class _MixDesignEditorSheetState extends ConsumerState<_MixDesignEditorSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.existing?.s('name') ?? '');
  late final TextEditingController _code = TextEditingController(text: widget.existing?.s('code') ?? '');
  late final TextEditingController _effort = TextEditingController(text: widget.existing?.s('effort_content') ?? '');
  late final TextEditingController _cement = TextEditingController(text: widget.existing?.s('cement_content') ?? '');
  late final TextEditingController _price = TextEditingController(
    text: (widget.existing != null && widget.existing!.n('base_price_per_m3') > 0)
        ? '${widget.existing!.n('base_price_per_m3')}'
        : '',
  );
  late final TextEditingController _desc = TextEditingController(text: widget.existing?.s('description') ?? '');
  late bool _active = widget.existing == null
      ? true
      : (widget.existing!.data['is_active'] == true || widget.existing!.data['is_active'] == 1);
  late final List<_MixCompDraft> _comps = [
    if (widget.existing != null)
      for (final c in widget.existing!.listOf('components'))
        _MixCompDraft(
          materialId: intOf(c['material_id'] ?? (c['material'] is Map ? (c['material'] as Map)['id'] : null)),
          qty: '${numOf(c['qty_per_m3'])}',
        ),
  ];

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _effort.dispose();
    _cement.dispose();
    _price.dispose();
    _desc.dispose();
    for (final c in _comps) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    final isEdit = widget.existing != null;

    return SheetForm(
      title: isEdit ? 'تعديل خلطة خرسانية' : 'إضافة خلطة خرسانية جديدة',
      button: isEdit ? 'حفظ التعديلات' : 'حفظ الخلطة',
      onSave: () async {
        final compsPayload = <Map<String, dynamic>>[];
        for (final c in _comps) {
          final q = parseNum(c.qtyCtrl.text) ?? 0;
          if (c.materialId != null && c.materialId! > 0 && q > 0) {
            compsPayload.add({'material_id': c.materialId, 'qty_per_m3': q});
          }
        }

        final payload = <String, dynamic>{
          'name': _name.text.trim(),
          if (_code.text.trim().isNotEmpty) 'code': _code.text.trim(),
          'effort_content': _effort.text.trim().isEmpty ? null : _effort.text.trim(),
          'cement_content': _cement.text.trim().isEmpty ? null : _cement.text.trim(),
          'base_price_per_m3': parseNum(_price.text) ?? 0,
          'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          'is_active': _active,
          'components': compsPayload,
        };

        final api = ref.read(apiClientProvider);
        if (isEdit) {
          await api.put('/mix-designs/${widget.existing!.intId}', data: payload);
        } else {
          await api.post('/mix-designs', data: payload);
        }
        ref.read(entityRepoProvider).refreshAll();
      },
      children: [
        appField(_name, 'اسم الخلطة (مثال: C25 - 350 كجم)'),
        Row(children: [
          Expanded(child: appField(_code, 'الكود (اختياري)', required: false)),
          const SizedBox(width: 10),
          Expanded(child: appField(_price, 'السعر الأساسي / م³', number: true, required: false, allowZero: true)),
        ]),
        Row(children: [
          Expanded(child: appField(_effort, 'الجهد (مثال: C25)', required: false)),
          const SizedBox(width: 10),
          Expanded(child: appField(_cement, 'محتوى الأسمنت (كجم)', required: false)),
        ]),
        appField(_desc, 'وصف / ملاحظات (اختياري)', required: false, lines: 2),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('الخلطة نشطة ومتاحة للاستخدام', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        const Divider(height: 18),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('مكونات الخلطة لكل 1 م³', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy)),
          TextButton.icon(
            onPressed: () => setState(() => _comps.add(_MixCompDraft())),
            icon: const Icon(Icons.add_circle_outline, size: 18),
            label: const Text('إضافة خامة'),
          ),
        ]),
        for (var i = 0; i < _comps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  initialValue: mats.any((m) => m.intId == _comps[i].materialId) ? _comps[i].materialId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'الخامة', isDense: true),
                  items: [
                    for (final m in mats)
                      DropdownMenuItem(value: m.intId, child: Text(m.s('name'), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _comps[i].materialId = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  controller: _comps[i].qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'الكمية / م³', isDense: true),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _comps.removeAt(i).dispose()),
                icon: const Icon(Icons.close_rounded, color: AppColors.danger, size: 20),
              ),
            ]),
          ),
      ],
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
