import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class WarehousePage extends ConsumerStatefulWidget {
  const WarehousePage({super.key});
  @override
  ConsumerState<WarehousePage> createState() => _WarehousePageState();
}

class _WarehousePageState extends ConsumerState<WarehousePage> {
  int _tab = 0; // 0 = Materials, 1 = Issues, 2 = Adjustments, 3 = Movements

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    final issues = ref.watch(docsProvider('materialIssues')).valueOrNull ?? const <Doc>[];
    final adjs = ref.watch(docsProvider('stockAdjustments')).valueOrNull ?? const <Doc>[];
    final movs = ref.watch(docsProvider('stockMovements')).valueOrNull ?? const <Doc>[];

    return NavyScaffold(
      title: 'المخازن وحركة الخامات',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      bottom: Row(children: [
        Expanded(
          child: PFilledButton(
            onPressed: () => showSheet(context, const _MaterialIssueSheet()),
            child: const Text('+ إذن صرف خامة'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: POutlinedButton(
            onPressed: () => showSheet(context, const _StockAdjustmentSheet()),
            child: const Text('تسوية جرد'),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'إضافة خامة جديدة',
          onPressed: () => showSheet(context, EntityForm(materialDef)),
          icon: const Icon(Icons.add_box_rounded),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final e in [
              (0, 'أرصدة الخامات (${mats.length})'),
              (1, 'أذون الصرف (${issues.length})'),
              (2, 'تسويات الجرد (${adjs.length})'),
              (3, 'سجل الحركات (${movs.length})'),
            ])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(e.$2),
                  selected: _tab == e.$1,
                  onSelected: (_) => setState(() => _tab = e.$1),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        if (_tab == 0) ...[
          if (mats.isEmpty) const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد خامات معرفة حالياً'),
          for (final m in mats)
            Panel(
              accent: (m.n('minQty') > 0 && m.n('stockQty') <= m.n('minQty')) ? AppColors.danger : AppColors.blue,
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(materialDef.titleOf(m.data), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(materialDef.subtitleOf(m.data), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
                Pill(
                  materialDef.trailingOf?.call(m.data, '') ?? '',
                  (m.n('minQty') > 0 && m.n('stockQty') <= m.n('minQty')) ? AppColors.danger : AppColors.success,
                ),
              ]),
            ),
        ] else if (_tab == 1) ...[
          if (issues.isEmpty) const EmptyState(icon: Icons.outbox_outlined, text: 'لا توجد أذون صرف خامات مسجلة'),
          for (final i in issues)
            Panel(
              accent: AppColors.warning,
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.s('materialName').isNotEmpty ? i.s('materialName') : 'صرف #${i.id}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                      [
                        dateStr(i.data['issue_date'] ?? i.data['created_at']),
                        i.s('recipient_name'),
                        i.s('purpose'),
                      ].where((x) => x.isNotEmpty).join(' • '),
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ]),
                ),
                Pill('- ${money(i.n('quantity'))}', AppColors.warning),
              ]),
            ),
        ] else if (_tab == 2) ...[
          if (adjs.isEmpty) const EmptyState(icon: Icons.tune_outlined, text: 'لا توجد تسويات جرد مسجلة'),
          for (final a in adjs)
            Builder(builder: (_) {
              final isAdd = a.s('type') == 'addition' || a.s('type') == 'in';
              return Panel(
                accent: isAdd ? AppColors.success : AppColors.danger,
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.s('materialName').isNotEmpty ? a.s('materialName') : 'تسوية #${a.id}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                        [dateStr(a.data['adjustment_date'] ?? a.data['created_at']), a.s('notes')]
                            .where((x) => x.isNotEmpty)
                            .join(' • '),
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ]),
                  ),
                  Pill('${isAdd ? '+' : '-'} ${money(a.n('quantity'))}', isAdd ? AppColors.success : AppColors.danger),
                ]),
              );
            }),
        ] else ...[
          if (movs.isEmpty) const EmptyState(icon: Icons.swap_vert_rounded, text: 'لا توجد حركات مخزنية مسجلة'),
          for (final mv in movs)
            Builder(builder: (_) {
              final isIn = mv.s('type') == 'in' || mv.s('type') == 'addition';
              return Panel(
                accent: isIn ? AppColors.success : AppColors.danger,
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(mv.s('materialName').isNotEmpty ? mv.s('materialName') : 'حركة #${mv.id}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                        [dateStr(mv.data['created_at']), mv.s('notes')].where((x) => x.isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ]),
                  ),
                  Pill('${isIn ? '+' : '-'} ${money(mv.n('quantity'))}', isIn ? AppColors.success : AppColors.danger),
                ]),
              );
            }),
        ],
      ]),
    );
  }
}

class _MaterialIssueSheet extends ConsumerStatefulWidget {
  const _MaterialIssueSheet();
  @override
  ConsumerState<_MaterialIssueSheet> createState() => _MaterialIssueSheetState();
}

class _MaterialIssueSheetState extends ConsumerState<_MaterialIssueSheet> {
  String? _matId;
  final _qty = TextEditingController();
  final _recipient = TextEditingController();
  final _purpose = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    for (final c in [_qty, _recipient, _purpose]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    return SheetForm(
      title: 'إذن صرف خامة من المخزن',
      onSave: () => ref.read(entityRepoProvider).createMaterialIssue(
            materialId: intOf(_matId),
            quantity: parseNum(_qty.text)!,
            date: _date,
            recipientName: _recipient.text.trim(),
            purpose: _purpose.text.trim(),
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _matId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة'),
            items: [
              for (final m in mats)
                DropdownMenuItem(
                  value: m.id,
                  child: Text('${m.s('name')} - الرصيد: ${money(m.n('stockQty'))} ${m.s('unitName')}'),
                ),
            ],
            onChanged: (v) => setState(() => _matId = v),
            validator: (v) => v == null ? 'اختر الخامة' : null,
          ),
        ),
        appField(_qty, 'الكمية المصروفة', number: true),
        DateField(label: 'تاريخ الصرف', onChanged: (d) => _date = d),
        appField(_recipient, 'اسم المستلم (اختياري)', required: false),
        appField(_purpose, 'الغرض من الصرف / ملاحظات', required: false),
      ],
    );
  }
}

class _StockAdjustmentSheet extends ConsumerStatefulWidget {
  const _StockAdjustmentSheet();
  @override
  ConsumerState<_StockAdjustmentSheet> createState() => _StockAdjustmentSheetState();
}

class _StockAdjustmentSheetState extends ConsumerState<_StockAdjustmentSheet> {
  String? _matId;
  String _type = 'addition';
  final _qty = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _qty.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    return SheetForm(
      title: 'تسوية جرد مخزني',
      onSave: () => ref.read(entityRepoProvider).createStockAdjustment(
            materialId: intOf(_matId),
            type: _type,
            quantity: parseNum(_qty.text)!,
            date: _date,
            notes: _notes.text.trim(),
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _matId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة'),
            items: [
              for (final m in mats)
                DropdownMenuItem(
                  value: m.id,
                  child: Text('${m.s('name')} (${money(m.n('stockQty'))} ${m.s('unitName')})'),
                ),
            ],
            onChanged: (v) => setState(() => _matId = v),
            validator: (v) => v == null ? 'اختر الخامة' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'نوع التسوية'),
            items: const [
              DropdownMenuItem(value: 'addition', child: Text('إضافة (زيادة الرصيد)')),
              DropdownMenuItem(value: 'deduction', child: Text('خصم (عجز / إهلاك)')),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
        ),
        appField(_qty, 'الكمية (الفرق)', number: true),
        DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات التسوية', required: false),
      ],
    );
  }
}

class EquipmentPage extends ConsumerStatefulWidget {
  const EquipmentPage({super.key});
  @override
  ConsumerState<EquipmentPage> createState() => _EquipmentPageState();
}

class _EquipmentPageState extends ConsumerState<EquipmentPage> {
  int _tab = 0;
  static const _tabs = ['الشاحنات', 'المضخات', 'المعدات', 'السائقون', 'الوقود', 'الصيانة', 'دفعات الشاحنات'];

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencySymbolProvider);
    final trucks = ref.watch(docsProvider('trucks')).valueOrNull ?? const <Doc>[];
    final pumps = ref.watch(docsProvider('pumps')).valueOrNull ?? const <Doc>[];
    final equip = ref.watch(docsProvider('equipment')).valueOrNull ?? const <Doc>[];
    final drivers = ref.watch(docsProvider('drivers')).valueOrNull ?? const <Doc>[];
    final fuel = ref.watch(docsProvider('fuel')).valueOrNull ?? const <Doc>[];
    final maint = ref.watch(docsProvider('maintenance')).valueOrNull ?? const <Doc>[];
    final truckPayments = ref.watch(docsProvider('truckPayments')).valueOrNull ?? const <Doc>[];

    return NavyScaffold(
      title: 'الأسطول والوقود والصيانة',
      tab: 3,
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      bottom: Row(children: [
        Expanded(
          child: PFilledButton(
            onPressed: () => showSheet(context, EntityForm(fuelDef)),
            child: const Text('+ تسجيل وقود'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: POutlinedButton(
            onPressed: () => showSheet(context, EntityForm(maintDef)),
            child: const Text('+ تسجيل صيانة'),
          ),
        ),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 42,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < _tabs.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(_tabs[i]),
                  selected: _tab == i,
                  onSelected: (_) => setState(() => _tab = i),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        if (_tab == 0) ...[
          if (trucks.isEmpty) const EmptyState(icon: Icons.local_shipping_outlined, text: 'لا توجد شاحنات مسجلة'),
          for (final t in trucks)
            Panel(
              child: Row(children: [
                const Icon(Icons.local_shipping_rounded, color: AppColors.blue, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.s('displayPlate'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(
                      [
                        t.s('model'),
                        if (t.n('current_odometer') > 0) 'عداد: ${money(t.n('current_odometer'))} كم',
                      ].where((x) => x.isNotEmpty).join(' • '),
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ]),
                ),
              ]),
            ),
        ] else if (_tab == 1) ...[
          if (pumps.isEmpty) const EmptyState(icon: Icons.water_outlined, text: 'لا توجد مضخات مسجلة'),
          for (final p in pumps)
            Panel(
              child: Row(children: [
                const Icon(Icons.water_rounded, color: AppColors.blue, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.s('displayPump'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (p.s('type').isNotEmpty)
                      Text(p.s('type'), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
              ]),
            ),
        ] else if (_tab == 2) ...[
          if (equip.isEmpty) const EmptyState(icon: Icons.precision_manufacturing_outlined, text: 'لا توجد معدات مسجلة'),
          for (final e in equip)
            Panel(
              child: Row(children: [
                const Icon(Icons.precision_manufacturing_rounded, color: AppColors.navy, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.s('displayEquip'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text([e.s('type'), e.s('model_year')].where((x) => x.isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
              ]),
            ),
        ] else if (_tab == 3) ...[
          if (drivers.isEmpty) const EmptyState(icon: Icons.person_pin_outlined, text: 'لا يوجد سائقون مسجلون'),
          for (final d in drivers)
            Panel(
              child: Row(children: [
                const Icon(Icons.badge_rounded, color: AppColors.blue, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text([d.s('phone'), d.s('license_number')].where((x) => x.isNotEmpty).join(' • '),
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
              ]),
            ),
        ] else if (_tab == 4) ...[
          if (fuel.isEmpty) const EmptyState(icon: Icons.local_gas_station_outlined, text: 'لا توجد سجلات وقود'),
          for (final f in fuel)
            Panel(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(fuelDef.titleOf(f.data), style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(fuelDef.subtitleOf(f.data), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
                Text('${money(f.n('total_cost'))} $currency',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.warning)),
              ]),
            ),
        ] else if (_tab == 5) ...[
          if (maint.isEmpty) const EmptyState(icon: Icons.build_outlined, text: 'لا توجد سجلات صيانة'),
          for (final m in maint)
            Panel(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(maintDef.titleOf(m.data), style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(maintDef.subtitleOf(m.data), style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
                Text('${money(m.n('costVal'))} $currency',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.danger)),
              ]),
            ),
        ] else ...[
          if (truckPayments.isEmpty) const EmptyState(icon: Icons.payments_outlined, text: 'لا توجد دفعات شاحنات مسجلة'),
          for (final tp in truckPayments)
            Panel(
              accent: AppColors.blue,
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      tp.mapOf('truck')?['truck_number']?.toString() ?? 'دفعة شاحنة #${tp.id}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      [dateStr(tp.data['payment_date'] ?? tp.data['created_at']), tp.s('notes')]
                          .where((x) => x.isNotEmpty)
                          .join(' • '),
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ]),
                ),
                Text('${money(tp.n('amount'))} $currency',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue)),
              ]),
            ),
        ],
      ]),
    );
  }
}
