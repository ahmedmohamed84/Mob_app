import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/defs.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/util/fmt.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../modules/module_pages.dart';
import '../domain/analytics.dart';
import '../domain/optimizer.dart';

/// Mixora Intelligence wired 100% to live ERP API v1 data (`materials`, `purchaseInvoices`, `mixDesigns`, `salesInvoices`, `tickets`, `materialIssues`).
class IntelligencePage extends ConsumerStatefulWidget {
  const IntelligencePage({super.key});
  @override
  ConsumerState<IntelligencePage> createState() => _IntelligencePageState();
}

const _tabs = ['الملخص', 'ربحية العملاء', 'المخزون EOQ', 'خطة الإنتاج LP', 'ماذا لو', 'التوصيات'];

double _extractStrength(String effortOrName) {
  final m = RegExp(r'(\d{2,3}(?:\.\d+)?)').firstMatch(effortOrName);
  return m == null ? 0 : (double.tryParse(m.group(1)!) ?? 0);
}

class _Inputs {
  _Inputs(this.materials, this.purchaseInvoices, this.mixDocs, this.salesInvoices, this.tickets, this.issues);

  final List<Doc> materials, purchaseInvoices, mixDocs, salesInvoices, tickets, issues;
  static final _cutoff = DateTime.now().subtract(const Duration(days: 90));

  late final Map<String, String> names = {for (final m in materials) m.id: m.s('name')};

  late final Map<String, double> unitCost = () {
    final lines = <PurchaseLine>[];
    for (final inv in purchaseInvoices) {
      for (final item in inv.listOf('items')) {
        final matId = '${item['material_id'] ?? ''}';
        if (matId.isNotEmpty) {
          lines.add(PurchaseLine(matId, numOf(item['quantity']), numOf(item['unit_price'])));
        }
      }
    }
    final fallback = <String, double>{
      for (final m in materials)
        if (m.n('last_purchase_price') > 0) m.id: m.n('last_purchase_price'),
    };
    return weightedUnitCost(lines, fallbackCost: fallback);
  }();

  late final List<Mix> mixes = [
    for (final d in mixDocs)
      Mix(
        d.id,
        d.s('name'),
        _extractStrength(d.s('effort_content').isNotEmpty ? d.s('effort_content') : d.s('name')),
        [
          for (final c in d.listOf('components'))
            if ('${c['material_id'] ?? ''}'.isNotEmpty && numOf(c['qty_per_m3']) > 0)
              MixComponent('${c['material_id']}', numOf(c['qty_per_m3'])),
        ],
        basePrice: d.n('base_price_per_m3'),
      ),
  ];

  late final List<SaleLine> sales = () {
    final out = <SaleLine>[];
    for (final inv in salesInvoices) {
      final dt = inv.d('invoice_date') ?? inv.d('created_at') ?? DateTime.now();
      if (!dt.isAfter(_cutoff)) continue;
      final cid = '${inv.data['customer_id'] ?? ''}';
      final cname = inv.s('customerName');
      for (final item in inv.listOf('items')) {
        final q = numOf(item['quantity']);
        final p = numOf(item['unit_price']);
        if (q > 0 && p > 0) {
          final mixId = '${item['mix_design_id'] ?? ''}';
          final str = _extractStrength('${item['effort_content'] ?? item['description'] ?? ''}');
          out.add(SaleLine(cid, cname, str, q, p, mixId: mixId));
        }
      }
    }
    if (out.isEmpty) {
      for (final t in tickets) {
        final dt = t.d('ticket_date') ?? t.d('created_at') ?? DateTime.now();
        if (t.n('quantity_m3') > 0 && t.n('price_per_m3') > 0 && dt.isAfter(_cutoff)) {
          out.add(SaleLine(
            '${t.data['customer_id'] ?? ''}',
            t.s('customerName'),
            _extractStrength(t.s('mixName')),
            t.n('quantity_m3'),
            t.n('price_per_m3'),
            mixId: '${t.data['mix_design_id'] ?? ''}',
          ));
        }
      }
    }
    return out;
  }();

  late final Map<String, double> costByMixId = () {
    final r = <String, double>{};
    for (final m in mixes) {
      final c = mixCost(m, unitCost, names).perM3;
      if (c != null) r[m.id] = c;
    }
    return r;
  }();

  late final Map<double, double> costByStrength = () {
    final r = <double, double>{};
    for (final m in mixes) {
      final c = costByMixId[m.id];
      if (c != null && m.strength > 0) r.putIfAbsent(m.strength, () => c);
    }
    return r;
  }();

  late final Map<String, double> stock = {for (final m in materials) m.id: m.n('stockQty')};
}

class _IntelligencePageState extends ConsumerState<IntelligencePage> {
  int _tab = 0;
  final _lead = TextEditingController(text: '3');
  final _orderCost = TextEditingController();
  final _holdCost = TextEditingController();
  final _matPct = TextEditingController(text: '0');
  final _pricePct = TextEditingController(text: '0');
  final _volPct = TextEditingController(text: '0');

  @override
  void dispose() {
    for (final c in [_lead, _orderCost, _holdCost, _matPct, _pricePct, _volPct]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    List<Doc> docs(String c) => ref.watch(docsProvider(c)).valueOrNull ?? const <Doc>[];
    final currency = ref.watch(currencySymbolProvider);
    final inp = _Inputs(
      docs('materials'),
      docs('purchaseInvoices'),
      docs('mixDesigns'),
      docs('salesInvoices'),
      docs('tickets'),
      docs('materialIssues'),
    );
    final owner = ref.watch(activeRoleProvider)?.isOwnerLevel ?? false;

    final body = switch (_tab) {
      0 => _summary(inp, currency),
      1 => _profit(inp, currency),
      2 => _inventory(inp, currency),
      3 => _plan(inp, owner, currency),
      4 => _whatIf(inp, currency),
      _ => _recs(owner),
    };

    return NavyScaffold(
      title: 'Mixora للتحليل واتخاذ القرار',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 44,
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
        const SizedBox(height: 12),
        body,
      ]),
    );
  }

  Widget _note(String t, {Color color = Colors.black54}) =>
      Padding(padding: const EdgeInsets.only(top: 6), child: Text(t, style: TextStyle(fontSize: 12, color: color)));

  Widget _missing(List<String> items) => items.isEmpty
      ? const SizedBox.shrink()
      : Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 20),
              SizedBox(width: 6),
              Text('تنبيهات اكتمال البيانات', style: TextStyle(fontWeight: FontWeight.w800)),
            ]),
            for (final m in items)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $m', style: const TextStyle(fontSize: 12))),
          ]),
        );

  List<String> _gaps(_Inputs i) {
    final g = <String>[];
    if (i.mixDocs.isEmpty) g.add('لا توجد خلطات مسجلة في النظام');
    for (final m in i.mixes) {
      final c = mixCost(m, i.unitCost, i.names);
      if (!c.complete) g.add('الخلطة ${m.name}: ينقص ${c.missing.join('، ')}');
    }
    if (i.sales.isEmpty) g.add('لا توجد فواتير مبيعات أو بونات مسعّرة خلال آخر 90 يوماً');
    return g;
  }

  Widget _summary(_Inputs i, String cur) {
    final rev = i.sales.fold<double>(0, (a, s) => a + s.qty * s.unitPrice);
    final qty = i.sales.fold<double>(0, (a, s) => a + s.qty);
    final costed = i.sales
        .where((s) => (s.mixId.isNotEmpty && i.costByMixId.containsKey(s.mixId)) || i.costByStrength.containsKey(s.strength))
        .toList();
    final cQty = costed.fold<double>(0, (a, s) => a + s.qty);
    final cRev = costed.fold<double>(0, (a, s) => a + s.qty * s.unitPrice);
    final cCost = costed.fold<double>(
      0,
      (a, s) => a + s.qty * ((s.mixId.isNotEmpty ? i.costByMixId[s.mixId] : null) ?? i.costByStrength[s.strength]!),
    );
    final share = qty == 0 ? 0.0 : cQty / qty;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.42,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        children: [
          KpiTile('إيراد آخر 90 يوم', money(rev), cur, Icons.trending_up_rounded, AppColors.success, AppColors.greenTint,
              sub: '${money(qty)} م³'),
          KpiTile('متوسط سعر المتر', qty == 0 ? '-' : money(rev / qty), cur, Icons.sell_rounded, AppColors.blue, AppColors.blueTint),
          KpiTile('تكلفة خامات المتر', cQty == 0 ? '-' : money(cCost / cQty), cur, Icons.layers_rounded, AppColors.warning, AppColors.orangeTint,
              sub: 'على ${(share * 100).toStringAsFixed(0)}% من الكمية'),
          KpiTile('هامش المساهمة', cQty == 0 ? '-' : money(cRev - cCost), cur, Icons.savings_rounded, AppColors.blue, AppColors.blueTint,
              sub: 'فوق تكلفة الخامات'),
        ],
      ),
      _note('يُحسب آلياً من فواتير المشتريات ومكونات الخلطات وفواتير المبيعات المسجلة بالسيرفر خلال آخر 90 يوماً.'),
      const SizedBox(height: 12),
      _missing(_gaps(i)),
    ]);
  }

  Widget _profit(_Inputs i, String cur) {
    final rows = profitByCustomer(i.sales, i.costByStrength, costByMixId: i.costByMixId);
    if (rows.isEmpty) return const EmptyState(icon: Icons.people_alt_outlined, text: 'لا توجد مبيعات مسعّرة للتحليل');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in rows)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              if (r.contributionPct != null)
                Pill('${(r.contributionPct! * 100).toStringAsFixed(0)}%',
                    r.contributionPct! >= .2 ? AppColors.success : AppColors.warning),
            ]),
            Text('${money(r.qty)} م³ • إيراد ${money(r.revenue)} $cur'),
            if (r.contribution == null)
              const Text('لا يمكن حساب الهامش: تكلفة الخلطة غير مكتملة',
                  style: TextStyle(color: AppColors.danger, fontSize: 12))
            else
              Text('هامش المساهمة فوق الخامات: ${money(r.contribution!)} $cur',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.success)),
          ]),
        ),
    ]);
  }

  Widget _inventory(_Inputs i, String cur) {
    final lead = parseNum(_lead.text);
    final oc = parseNum(_orderCost.text);
    final hc = parseNum(_holdCost.text);
    final since = DateTime.now().subtract(const Duration(days: 30));

    Widget field(TextEditingController c, String l) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('معاملات إعادة الطلب الاقتصادية (EOQ)', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          field(_lead, 'مدة التوريد المعتادة (أيام)'),
          field(_orderCost, 'تكلفة إصدار أمر التوريد ($cur)'),
          field(_holdCost, 'تكلفة تخزين الوحدة سنوياً ($cur)'),
        ]),
      ),
      for (final m in i.materials)
        Builder(builder: (_) {
          final used = i.issues
              .where((x) => '${x.data['material_id']}' == m.id && (x.d('issue_date') ?? x.d('created_at') ?? DateTime(2000)).isAfter(since))
              .fold<double>(0, (a, x) => a + x.n('quantity'));
          final daily = used > 0 ? used / 30 : null;
          final stock = m.n('stockQty');
          final rop = reorderPoint(dailyUse: daily, leadDays: lead);
          final q = eoq(annualDemand: daily == null ? null : daily * 365, orderCost: oc, holdingCostPerUnit: hc);
          final low = rop != null && stock <= rop;
          return Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(m.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                if (low) const Pill('تحت حد الطلب', AppColors.danger),
              ]),
              Text('الرصيد الحالي: ${money(stock)} ${m.s('unitName')}'),
              if (rop != null) Text('نقطة إعادة الطلب: ${money(rop)} ${m.s('unitName')}'),
              if (q != null)
                Text('الكمية الاقتصادية للطلب (EOQ): ${money(q)} ${m.s('unitName')}',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.blue)),
            ]),
          );
        }),
    ]);
  }

  Widget _plan(_Inputs i, bool owner, String cur) {
    final inputs = <PlanInput>[];
    final excluded = <String>[];

    for (final m in i.mixes) {
      final c = mixCost(m, i.unitCost, i.names);
      if (!c.complete) {
        excluded.add('${m.name}: ينقص ${c.missing.join('، ')}');
        continue;
      }
      final recentSales = i.sales.where((s) => s.mixId == m.id || (m.strength > 0 && s.strength == m.strength)).toList();
      final avgPrice = recentSales.isNotEmpty
          ? recentSales.fold<double>(0, (s, x) => s + x.unitPrice * x.qty) /
              recentSales.fold<double>(0, (s, x) => s + x.qty)
          : m.basePrice;
      final cap = recentSales.isNotEmpty
          ? recentSales.fold<double>(0, (s, x) => s + x.qty)
          : 500.0;
      if (avgPrice <= c.perM3!) {
        excluded.add('${m.name}: سعر البيع غير محدد أو أقل من التكلفة');
        continue;
      }
      inputs.add(PlanInput(mix: m, cost: c.perM3!, price: avgPrice, demandCap: cap));
    }

    final res = optimizeProduction(inputs: inputs, stock: i.stock);
    final lp = res.lp;
    final (label, color) = switch (lp.status) {
      LpStatus.optimal => ('حل أمثل (Simplex Optimal)', AppColors.success),
      LpStatus.unbounded => ('غير محدود', AppColors.warning),
      LpStatus.invalid => ('بيانات غير كافية', AppColors.danger),
    };

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('تعظيم الربحية حسب أرصدة المخزن الحالية', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            Pill(label, color),
          ]),
          if (lp.status == LpStatus.optimal) ...[
            const SizedBox(height: 8),
            if (res.items.isEmpty) const Text('أرصدة الخامات الحالية صفر أو غير كافية للإنتاج.'),
            for (final it in res.items)
              Text('• ${it.$1.name}: ${money(it.$2)} م³', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('أقصى هامش مساهمة متاح بالمخزون الحالي: ${money(lp.objective)} $cur',
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success)),
          ] else
            _note(lp.note, color: AppColors.danger),
        ]),
      ),
      _missing(excluded),
      if (lp.status == LpStatus.optimal && res.items.isNotEmpty && owner)
        PFilledButton(
          onPressed: () async {
            final text = res.items.map((e) => '${e.$1.name}: ${money(e.$2)} م³').join(' | ');
            await ref.read(entityRepoProvider).add('recommendations', {
              'title': 'خطة إنتاج مثلى بالمخزون الحالي',
              'description': '$text — هامش متوقع: ${money(lp.objective)} $cur',
              'impact': '${money(lp.objective)} $cur',
              'model': 'Simplex LP',
            });
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ التوصية')));
            }
          },
          child: const Text('حفظ الخطة كتوصية للاعتماد'),
        ),
    ]);
  }

  Widget _whatIf(_Inputs i, String cur) {
    final mat = parseNum(_matPct.text) ?? 0;
    final price = parseNum(_pricePct.text) ?? 0;
    final vol = parseNum(_volPct.text) ?? 0;
    final sc = Scenario(
      materialPct: {for (final k in i.unitCost.keys) k: mat},
      sellingPricePct: price,
      volumePct: vol,
    );
    final r = whatIf(sales: i.sales, mixes: i.mixes, unitCost: i.unitCost, sc: sc);
    final sens = sensitivity(sales: i.sales, mixes: i.mixes, unitCost: i.unitCost, names: i.names);

    Widget f(TextEditingController c, String l) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: l),
          ),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('محاكاة سيناريو ماذا لو (تفاعلي)', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          f(_matPct, 'تغير أسعار الخامات %'),
          f(_pricePct, 'تغير سعر بيع المتر %'),
          f(_volPct, 'تغير حجم المبيعات %'),
          const Divider(),
          Text('الهامش الأساسي: ${money(r.baseline)} $cur'),
          Text('الهامش بعد المحاكاة: ${money(r.scenario)} $cur'),
          Text(
            'الأثر الصافي: ${r.delta >= 0 ? '+' : ''}${money(r.delta)} $cur',
            style: TextStyle(fontWeight: FontWeight.w800, color: r.delta >= 0 ? AppColors.success : AppColors.danger),
          ),
        ]),
      ),
      const SectionTitle('تحليل الحساسية: أثر ارتفاع 10% في سعر كل خامة'),
      for (final s in sens)
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${money(s.marginChange)} $cur',
                style: TextStyle(fontWeight: FontWeight.w800, color: s.marginChange < 0 ? AppColors.danger : AppColors.ink)),
          ]),
        ),
    ]);
  }

  Widget _recs(bool owner) {
    final list = ref.watch(docsProvider('recommendations')).valueOrNull ?? const <Doc>[];
    if (list.isEmpty) {
      return const EmptyState(icon: Icons.lightbulb_outline_rounded, text: 'لا توجد توصيات محفوظة بعد');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final d in list)
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: owner ? () => reviewRecommendation(context, ref, d) : null,
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(d.s('title'), style: const TextStyle(fontWeight: FontWeight.w800))),
                Pill(
                  recStatusAr[d.s('status')] ?? '',
                  d.s('status') == 'approved' || d.s('status') == 'executed' ? AppColors.success : AppColors.warning,
                ),
              ]),
              Text(d.s('description'), style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
    ]);
  }
}
