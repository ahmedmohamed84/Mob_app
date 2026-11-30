import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class WarehousePage extends StatelessWidget {
  const WarehousePage({super.key});
  @override
  Widget build(BuildContext context) => EntityPage(
        materialDef,
        extra: Row(children: [
          Expanded(
            child: PFilledButton(
              onPressed: () => showSheet(context, const _MaterialIssueSheet()),
              child: const Text('+ إذن صرف خامة'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: POutlinedButton(
              onPressed: () => showSheet(context, const _StockAdjustmentSheet()),
              child: const Text('تسوية جرد'),
            ),
          ),
        ]),
      );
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
  static const _tabs = ['الشاحنات', 'المضخات', 'المعدات', 'السائقون', 'الوقود', 'الصيانة'];

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencySymbolProvider);
    final trucks = ref.watch(docsProvider('trucks')).valueOrNull ?? const <Doc>[];
    final pumps = ref.watch(docsProvider('pumps')).valueOrNull ?? const <Doc>[];
    final equip = ref.watch(docsProvider('equipment')).valueOrNull ?? const <Doc>[];
    final drivers = ref.watch(docsProvider('drivers')).valueOrNull ?? const <Doc>[];
    final fuel = ref.watch(docsProvider('fuel')).valueOrNull ?? const <Doc>[];
    final maint = ref.watch(docsProvider('maintenance')).valueOrNull ?? const <Doc>[];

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
        ] else ...[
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
        ],
      ]),
    );
  }
}
