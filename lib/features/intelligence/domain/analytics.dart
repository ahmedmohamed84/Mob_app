import 'optimizer.dart';

/// Real-data analytics for Mixora Intelligence (pure Dart).
/// Rule: a number is returned only when every input it needs exists; otherwise null + a list of what is missing.

class MixComponent {
  const MixComponent(this.materialId, this.qtyPerM3);
  final String materialId;
  final double qtyPerM3;
}

class Mix {
  const Mix(this.id, this.name, this.strength, this.components, {this.basePrice = 0});
  final String id, name;
  final double strength;
  final List<MixComponent> components;
  final double basePrice;
}

class PurchaseLine {
  const PurchaseLine(this.materialId, this.qty, this.unitPrice);
  final String materialId;
  final double qty, unitPrice;
}

class SaleLine {
  const SaleLine(this.customerId, this.customerName, this.strength, this.qty, this.unitPrice, {this.mixId = ''});
  final String customerId, customerName, mixId;
  final double strength, qty, unitPrice;
}

/// Weighted average purchase price per material, with fallback to material's last_purchase_price when provided.
Map<String, double> weightedUnitCost(Iterable<PurchaseLine> purchases, {Map<String, double> fallbackCost = const {}}) {
  final qty = <String, double>{}, value = <String, double>{};
  for (final p in purchases) {
    if (p.qty <= 0 || p.unitPrice <= 0) continue;
    qty[p.materialId] = (qty[p.materialId] ?? 0) + p.qty;
    value[p.materialId] = (value[p.materialId] ?? 0) + p.qty * p.unitPrice;
  }
  final out = <String, double>{for (final k in qty.keys) k: value[k]! / qty[k]!};
  for (final e in fallbackCost.entries) {
    if (e.value > 0) out.putIfAbsent(e.key, () => e.value);
  }
  return out;
}

class CostResult {
  const CostResult(this.perM3, this.missing);
  final double? perM3;
  final List<String> missing;
  bool get complete => perM3 != null;
}

CostResult mixCost(Mix m, Map<String, double> unitCost, Map<String, String> names) {
  if (m.components.isEmpty) return const CostResult(null, ['مكونات الخلطة']);
  var total = 0.0;
  final missing = <String>[];
  for (final c in m.components) {
    final u = unitCost[c.materialId];
    if (u == null) {
      missing.add('سعر ${names[c.materialId] ?? c.materialId}');
    } else {
      total += u * c.qtyPerM3;
    }
  }
  return missing.isEmpty ? CostResult(total, const []) : CostResult(null, missing);
}

class ProfitRow {
  const ProfitRow(this.key, this.name, this.qty, this.revenue, this.costedQty, this.costedRevenue, this.cost);
  final String key, name;
  final double qty, revenue, costedQty, costedRevenue;
  final double? cost;
  double? get contribution => cost == null ? null : costedRevenue - cost!;
  double? get contributionPct => (cost == null || costedRevenue == 0) ? null : contribution! / costedRevenue;
  bool get partial => cost != null && costedQty < qty - 1e-9;
}

class _Acc {
  double qty = 0, revenue = 0, costedQty = 0, costedRevenue = 0, cost = 0;
  String name = '';
}

List<ProfitRow> profitByCustomer(
  Iterable<SaleLine> sales,
  Map<double, double> costByStrength, {
  Map<String, double> costByMixId = const {},
}) {
  final acc = <String, _Acc>{};
  for (final s in sales) {
    final a = acc.putIfAbsent(s.customerId, () => _Acc()..name = s.customerName);
    a.qty += s.qty;
    a.revenue += s.qty * s.unitPrice;
    final c = (s.mixId.isNotEmpty ? costByMixId[s.mixId] : null) ?? costByStrength[s.strength];
    if (c != null) {
      a.costedQty += s.qty;
      a.costedRevenue += s.qty * s.unitPrice;
      a.cost += s.qty * c;
    }
  }
  final rows = [
    for (final e in acc.entries)
      ProfitRow(e.key, e.value.name, e.value.qty, e.value.revenue, e.value.costedQty, e.value.costedRevenue,
          e.value.costedQty > 0 ? e.value.cost : null)
  ];
  rows.sort((a, b) => (b.contribution ?? -1e18).compareTo(a.contribution ?? -1e18));
  return rows;
}

class SensitivityRow {
  const SensitivityRow(this.materialId, this.name, this.marginChange);
  final String materialId, name;
  final double marginChange;
}

class Scenario {
  const Scenario({this.materialPct = const {}, this.sellingPricePct = 0, this.volumePct = 0});
  final Map<String, double> materialPct;
  final double sellingPricePct, volumePct;
}

class ScenarioResult {
  const ScenarioResult(this.baseline, this.scenario);
  final double baseline, scenario;
  double get delta => scenario - baseline;
}

ScenarioResult whatIf({
  required List<SaleLine> sales,
  required List<Mix> mixes,
  required Map<String, double> unitCost,
  required Scenario sc,
}) {
  double total(Scenario s) {
    final costsByStrength = <double, double>{};
    final costsById = <String, double>{};
    for (final m in mixes) {
      var c = 0.0;
      var ok = m.components.isNotEmpty;
      for (final comp in m.components) {
        final u = unitCost[comp.materialId];
        if (u == null) {
          ok = false;
          break;
        }
        c += u * (1 + (s.materialPct[comp.materialId] ?? 0) / 100) * comp.qtyPerM3;
      }
      if (ok) {
        costsById[m.id] = c;
        if (m.strength > 0) costsByStrength.putIfAbsent(m.strength, () => c);
      }
    }
    var sum = 0.0;
    for (final x in sales) {
      final c = (x.mixId.isNotEmpty ? costsById[x.mixId] : null) ?? costsByStrength[x.strength];
      if (c == null) continue;
      final q = x.qty * (1 + s.volumePct / 100);
      sum += q * (x.unitPrice * (1 + s.sellingPricePct / 100) - c);
    }
    return sum;
  }

  return ScenarioResult(total(const Scenario()), total(sc));
}

List<SensitivityRow> sensitivity({
  required List<SaleLine> sales,
  required List<Mix> mixes,
  required Map<String, double> unitCost,
  required Map<String, String> names,
  double pct = 10,
}) {
  final rows = <SensitivityRow>[];
  for (final id in unitCost.keys) {
    final r = whatIf(sales: sales, mixes: mixes, unitCost: unitCost, sc: Scenario(materialPct: {id: pct}));
    rows.add(SensitivityRow(id, names[id] ?? id, r.delta));
  }
  rows.sort((a, b) => a.marginChange.compareTo(b.marginChange));
  return rows;
}

class PlanInput {
  const PlanInput({required this.mix, required this.cost, required this.price, required this.demandCap});
  final Mix mix;
  final double cost, price, demandCap;
}

class PlanResult {
  const PlanResult(this.lp, this.items, this.excluded);
  final LpResult lp;
  final List<(Mix, double)> items;
  final List<String> excluded;
}

PlanResult optimizeProduction({required List<PlanInput> inputs, required Map<String, double> stock}) {
  if (inputs.isEmpty) {
    return const PlanResult(LpResult(LpStatus.invalid, [], 0, 'لا توجد خلطات مكتملة البيانات'), [], []);
  }
  final materials = <String>{for (final i in inputs) for (final c in i.mix.components) c.materialId};
  final a = <List<double>>[], b = <double>[];
  for (final m in materials) {
    a.add([
      for (final i in inputs)
        i.mix.components.where((c) => c.materialId == m).fold<double>(0, (s, c) => s + c.qtyPerM3)
    ]);
    b.add(stock[m] ?? 0);
  }
  for (var j = 0; j < inputs.length; j++) {
    a.add([for (var k = 0; k < inputs.length; k++) k == j ? 1.0 : 0.0]);
    b.add(inputs[j].demandCap);
  }
  final lp = simplexMax([for (final i in inputs) i.price - i.cost], a, b);
  final items = <(Mix, double)>[];
  if (lp.status == LpStatus.optimal) {
    for (var j = 0; j < inputs.length; j++) {
      if (lp.x[j] > 1e-6) items.add((inputs[j].mix, lp.x[j]));
    }
  }
  return PlanResult(lp, items, const []);
}
