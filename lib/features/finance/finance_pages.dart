import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/defs.dart';
import '../../core/data/entity_page.dart';
import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../operations/production_page.dart';

const _methods = [
  ('cash', 'نقدي'),
  ('bank_transfer', 'تحويل مصرفي'),
  ('cheque', 'شيك'),
];

class CustomersPage extends StatelessWidget {
  const CustomersPage({super.key});
  @override
  Widget build(BuildContext context) =>
      EntityPage(customerDef, tab: 1, onTap: (d) => context.push('/customers/${d.id}'));
}

class SuppliersPage extends StatelessWidget {
  const SuppliersPage({super.key});
  @override
  Widget build(BuildContext context) =>
      EntityPage(supplierDef, onTap: (d) => context.push('/suppliers/${d.id}'));
}

class _SumCard extends StatelessWidget {
  const _SumCard(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Panel(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54)),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
            ),
          ]),
        ),
      );
}

// =====================================================================
// Customer Detail + Official Server SOA + Cement Custody Movements
// =====================================================================

class CustomerDetailPage extends ConsumerStatefulWidget {
  const CustomerDetailPage(this.id, {super.key});
  final String id;

  @override
  ConsumerState<CustomerDetailPage> createState() => _CustomerDetailPageState();
}

class _CustomerDetailPageState extends ConsumerState<CustomerDetailPage> {
  int _tab = 0; // 0 = SOA Ledger, 1 = Cement Custody
  String _cementFilter = 'all'; // 'all' | 'in' | 'out'

  Future<void> _openDoc(Future<void> Function() action) async {
    try {
      await action();
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final custId = intOf(widget.id);
    final stmtAsync = ref.watch(customerStatementProvider(custId));
    final currency = ref.watch(currencySymbolProvider);
    final fallbackMovs = (ref.watch(docsProvider('customerMaterialMovements')).valueOrNull ?? const <Doc>[])
        .where((m) => intOf(m.data['customer_id']) == custId)
        .map((m) => <String, dynamic>{
              'id': m.intId,
              'material_name': m.mapOf('material')?['name']?.toString() ?? 'أسمنت',
              'type': m.s('type'),
              'quantity': m.n('quantity'),
              'balance_after': m.n('balance_after'),
              'movement_date': m.data['movement_date'] ?? m.data['created_at'],
              'notes': m.s('notes'),
            })
        .toList();

    return stmtAsync.when(
      loading: () => const NavyScaffold(title: 'كشف حساب العميل', child: Center(child: CircularProgressIndicator())),
      error: (e, _) => NavyScaffold(
        title: 'العميل',
        child: Center(child: Text('$e', style: const TextStyle(color: AppColors.danger))),
      ),
      data: (stmt) {
        final cust = stmt['customer'] is Map ? Map<String, dynamic>.from(stmt['customer'] as Map) : const <String, dynamic>{};
        final name = '${cust['name'] ?? 'عميل #${widget.id}'}';
        final opening = numOf(stmt['opening_balance']);
        final totalDebit = numOf(stmt['total_debit']);
        final totalCredit = numOf(stmt['total_credit']);
        final closing = numOf(stmt['closing_balance']);
        final txs = stmt['transactions'] is List
            ? (stmt['transactions'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
                .reversed
                .toList()
            : const <Map<String, dynamic>>[];

        final cementMap = stmt['cement_custody'] is Map
            ? Map<String, dynamic>.from(stmt['cement_custody'] as Map)
            : null;
        final allCementMovs = cementMap != null && cementMap['movements'] is List
            ? (cementMap['movements'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : fallbackMovs;
        final cementIn = cementMap != null
            ? numOf(cementMap['total_in'])
            : allCementMovs.where((m) => m['type'] == 'in').fold<double>(0, (s, m) => s + numOf(m['quantity']));
        final cementOut = cementMap != null
            ? numOf(cementMap['total_out'])
            : allCementMovs.where((m) => m['type'] == 'out').fold<double>(0, (s, m) => s + numOf(m['quantity']));
        final cementNet = cementMap != null ? numOf(cementMap['net_balance']) : (cementIn - cementOut);
        final filteredCement = _cementFilter == 'all'
            ? allCementMovs
            : allCementMovs.where((m) => '${m['type'] ?? ''}' == _cementFilter).toList();

        return NavyScaffold(
          title: name,
          onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
          bottom: Row(children: [
            Expanded(
              child: PFilledButton(
                onPressed: () => showSheet(
                  context,
                  _tab == 0
                      ? _PaymentSheet(customer: true, partyId: custId, partyName: name)
                      : _CementCustodySheet(customerId: custId, customerName: name),
                ),
                child: Text(_tab == 0 ? '+ سند قبض' : '+ إيداع أسمنت'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: POutlinedButton(
                onPressed: () => showSheet(
                  context,
                  _tab == 0
                      ? CreateSalesInvoiceSheet(preselectedCustomerId: widget.id)
                      : _CementAdjustmentSheet(customerId: custId, customerName: name),
                ),
                child: Text(_tab == 0 ? '+ فاتورة' : 'تسوية عهدة'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'إشعار خصم / إضافة',
              onPressed: () => showSheet(context, _CreditNoteSheet(customerId: custId, customerName: name)),
              icon: const Icon(Icons.tune_rounded),
            ),
          ]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _SumCard('إجمالي المسحوبات', '${money(totalDebit)} $currency', AppColors.navy),
              const SizedBox(width: 8),
              _SumCard('إجمالي المدفوع', '${money(totalCredit)} $currency', AppColors.success),
              const SizedBox(width: 8),
              _SumCard('الرصيد النهائي', '${money(closing)} $currency', closing > 0 ? AppColors.danger : AppColors.success),
            ]),
            // Print & Export Bar
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                ActionChip(
                  avatar: const Icon(Icons.picture_as_pdf_rounded, size: 17, color: AppColors.danger),
                  label: const Text('طباعة كشف الحساب PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  onPressed: () => _openDoc(() => ref.read(entityRepoProvider).openPdf('customer_soa', custId)),
                ),
                ActionChip(
                  avatar: const Icon(Icons.table_view_rounded, size: 17, color: AppColors.success),
                  label: const Text('تصدير Excel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  onPressed: () => _openDoc(() => ref.read(entityRepoProvider).openExcel('customer_soa', custId)),
                ),
                ActionChip(
                  avatar: const Icon(Icons.inventory_2_rounded, size: 17, color: AppColors.blue),
                  label: const Text('طباعة عهدة الأسمنت PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  onPressed: () => _openDoc(() => ref.read(entityRepoProvider).openPdf('customer_cement_soa', custId)),
                ),
              ]),
            ),
            Row(children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('كشف الحساب المالي')),
                  selected: _tab == 0,
                  onSelected: (_) => setState(() => _tab = 0),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('عهدة الأسمنت والمواد')),
                  selected: _tab == 1,
                  onSelected: (_) => setState(() => _tab = 1),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            if (_tab == 0) ...[
              if (opening != 0)
                Panel(
                  padding: const EdgeInsets.all(12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('الرصيد الافتتاحي', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text('${money(opening)} $currency', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
                ),
              if (txs.isEmpty)
                const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد حركات مالية مسجلة لهذا العميل'),
              for (final r in txs)
                Panel(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  accent: numOf(r['debit']) > 0 ? AppColors.warning : AppColors.success,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    onTap: r['type'] == 'invoice' && intOf(r['id']) > 0
                        ? () => _openDoc(() => ref.read(entityRepoProvider).openPdf('sales_invoice', intOf(r['id'])))
                        : null,
                    title: Text('${r['description'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${dateStr(r['date'])} • ${r['reference'] ?? ''}${r['type'] == 'invoice' ? ' (اضغط للطباعة)' : ''}'),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          numOf(r['debit']) > 0
                              ? '+ ${money(numOf(r['debit']))}'
                              : '- ${money(numOf(r['credit']))}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: numOf(r['debit']) > 0 ? AppColors.warning : AppColors.success,
                          ),
                        ),
                        Text(
                          'الرصيد: ${money(numOf(r['balance']))}',
                          style: const TextStyle(fontSize: 11, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ),
            ] else ...[
              // Cement Custody Summary Cards (Deposits / Withdrawals / Net Balance)
              Row(children: [
                _SumCard('إجمالي الإيداعات', '+ ${money(cementIn)} طن', AppColors.success),
                const SizedBox(width: 8),
                _SumCard('إجمالي المسحوب', '- ${money(cementOut)} طن', AppColors.danger),
                const SizedBox(width: 8),
                _SumCard('الرصيد المتبقي', '${money(cementNet)} طن', cementNet >= 0 ? AppColors.blue : AppColors.danger),
              ]),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(spacing: 8, children: [
                  ChoiceChip(
                    label: Text('الكل (${allCementMovs.length})'),
                    selected: _cementFilter == 'all',
                    onSelected: (_) => setState(() => _cementFilter = 'all'),
                  ),
                  ChoiceChip(
                    label: Text('الإيداعات (${allCementMovs.where((m) => m['type'] == 'in').length})'),
                    selected: _cementFilter == 'in',
                    onSelected: (_) => setState(() => _cementFilter = 'in'),
                  ),
                  ChoiceChip(
                    label: Text('المسحوبات (${allCementMovs.where((m) => m['type'] == 'out').length})'),
                    selected: _cementFilter == 'out',
                    onSelected: (_) => setState(() => _cementFilter = 'out'),
                  ),
                ]),
              ),
              if (filteredCement.isEmpty)
                const EmptyState(icon: Icons.inventory_2_outlined, text: 'لا توجد حركات عهدة أسمنت مطابقة لهذا الفلتر'),
              for (final m in filteredCement)
                Builder(builder: (_) {
                  final isOut = '${m['type'] ?? ''}' == 'out';
                  final balAfter = numOf(m['balance_after']);
                  return Panel(
                    padding: const EdgeInsets.all(12),
                    accent: isOut ? AppColors.danger : AppColors.success,
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(
                              '${m['material_name'] ?? 'أسمنت'}',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(width: 8),
                            Pill(isOut ? 'سحب / خصم' : 'إيداع عهدة', isOut ? AppColors.danger : AppColors.success),
                          ]),
                          const SizedBox(height: 4),
                          Text(
                            '${dateStr(m['movement_date'])} • ${m['notes'] ?? ''}',
                            style: const TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ]),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Pill(
                          '${isOut ? '-' : '+'} ${money(numOf(m['quantity']))}',
                          isOut ? AppColors.danger : AppColors.success,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'الرصيد: ${money(balAfter)}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black54),
                        ),
                      ]),
                    ]),
                  );
                }),
            ],
          ]),
        );
      },
    );
  }
}

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.customer, required this.partyId, required this.partyName});
  final bool customer;
  final int partyId;
  final String partyName;
  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String _method = 'cash';
  String? _treasuryId;
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final treasuries = ref.watch(docsProvider('treasuries')).valueOrNull ?? const <Doc>[];
    final currency = ref.watch(currencySymbolProvider);
    _treasuryId ??= treasuries.isNotEmpty ? treasuries.first.id : null;

    return SheetForm(
      title: widget.customer ? 'سند قبض من ${widget.partyName}' : 'سند صرف إلى ${widget.partyName}',
      onSave: () {
        if (_treasuryId == null) throw 'اختر الخزينة أولاً';
        final repo = ref.read(entityRepoProvider);
        return widget.customer
            ? repo.createCustomerPayment(
                customerId: widget.partyId,
                amount: parseNum(_amount.text)!,
                date: _date,
                method: _method,
                treasuryId: intOf(_treasuryId),
                notes: _notes.text.trim(),
              )
            : repo.createSupplierPayment(
                supplierId: widget.partyId,
                amount: parseNum(_amount.text)!,
                date: _date,
                method: _method,
                treasuryId: intOf(_treasuryId),
                notes: _notes.text.trim(),
              );
      },
      children: [
        appField(_amount, 'المبلغ ($currency)', number: true),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: treasuries.any((t) => t.id == _treasuryId) ? _treasuryId : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: widget.customer ? 'الخزينة المستلمة' : 'الخزينة المنصرف منها'),
            items: [
              for (final t in treasuries)
                DropdownMenuItem(
                  value: t.id,
                  child: Text('${t.s('name')} (${money(t.n('balance'))} $currency)'),
                ),
            ],
            onChanged: (v) => setState(() => _treasuryId = v),
            validator: (v) => v == null ? 'اختر الخزينة' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'طريقة الدفع'),
            items: [for (final m in _methods) DropdownMenuItem(value: m.$1, child: Text(m.$2))],
            onChanged: (v) => setState(() => _method = v ?? _method),
          ),
        ),
        DateField(label: 'التاريخ', onChanged: (d) => _date = d),
        appField(_notes, 'البيان / الملاحظات', required: false),
      ],
    );
  }
}

class _CreditNoteSheet extends ConsumerStatefulWidget {
  const _CreditNoteSheet({required this.customerId, required this.customerName});
  final int customerId;
  final String customerName;
  @override
  ConsumerState<_CreditNoteSheet> createState() => _CreditNoteSheetState();
}

class _CreditNoteSheetState extends ConsumerState<_CreditNoteSheet> {
  String _type = 'deduction';
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'إشعار تسوية حساب - ${widget.customerName}',
        onSave: () => ref.read(entityRepoProvider).createCreditNote(
              customerId: widget.customerId,
              type: _type,
              amount: parseNum(_amount.text)!,
              date: _date,
              reason: _reason.text.trim(),
            ),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'نوع الإشعار'),
              items: const [
                DropdownMenuItem(value: 'deduction', child: Text('إشعار خصم (يخفّض المديونية)')),
                DropdownMenuItem(value: 'addition', child: Text('إشعار إضافة (يزيد المديونية)')),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
          ),
          appField(_amount, 'المبلغ', number: true),
          DateField(label: 'التاريخ', onChanged: (d) => _date = d),
          appField(_reason, 'السبب / البيان', required: false),
        ],
      );
}

class _CementCustodySheet extends ConsumerStatefulWidget {
  const _CementCustodySheet({required this.customerId, required this.customerName});
  final int customerId;
  final String customerName;
  @override
  ConsumerState<_CementCustodySheet> createState() => _CementCustodySheetState();
}

class _CementCustodySheetState extends ConsumerState<_CementCustodySheet> {
  String? _materialId;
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
      title: 'إيداع عهدة مواد - ${widget.customerName}',
      onSave: () => ref.read(entityRepoProvider).createCementDeposit(
            customerId: widget.customerId,
            materialId: intOf(_materialId),
            quantity: parseNum(_qty.text)!,
            date: _date,
            notes: _notes.text.trim(),
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _materialId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة (الأسمنت)'),
            items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text('${m.s('name')} (${m.s('unitName')})'))],
            onChanged: (v) => setState(() => _materialId = v),
            validator: (v) => v == null ? 'اختر المادة' : null,
          ),
        ),
        appField(_qty, 'الكمية المودعة', number: true),
        DateField(label: 'تاريخ الإيداع', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات / رقم البوليصة', required: false),
      ],
    );
  }
}

class _CementAdjustmentSheet extends ConsumerStatefulWidget {
  const _CementAdjustmentSheet({required this.customerId, required this.customerName});
  final int customerId;
  final String customerName;
  @override
  ConsumerState<_CementAdjustmentSheet> createState() => _CementAdjustmentSheetState();
}

class _CementAdjustmentSheetState extends ConsumerState<_CementAdjustmentSheet> {
  String? _materialId;
  String _type = 'in';
  final _qty = TextEditingController();
  final _reason = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _qty.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    return SheetForm(
      title: 'تسوية عهدة أسمنت - ${widget.customerName}',
      onSave: () => ref.read(entityRepoProvider).createCementAdjustment(
            customerId: widget.customerId,
            materialId: intOf(_materialId),
            type: _type,
            quantity: parseNum(_qty.text)!,
            date: _date,
            reason: _reason.text.trim(),
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _materialId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة (الأسمنت)'),
            items: [for (final m in mats) DropdownMenuItem(value: m.id, child: Text('${m.s('name')} (${m.s('unitName')})'))],
            onChanged: (v) => setState(() => _materialId = v),
            validator: (v) => v == null ? 'اختر المادة' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'نوع التسوية'),
            items: const [
              DropdownMenuItem(value: 'in', child: Text('إضافة لرصيد العميل (+)')),
              DropdownMenuItem(value: 'out', child: Text('خصم من رصيد العميل (-)')),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
        ),
        appField(_qty, 'الكمية', number: true),
        DateField(label: 'تاريخ التسوية', onChanged: (d) => _date = d),
        appField(_reason, 'سبب التسوية / ملاحظات', required: false),
      ],
    );
  }
}

// =====================================================================
// Supplier Detail + Official Server SOA + Purchase Invoice Creation
// =====================================================================

class SupplierDetailPage extends ConsumerWidget {
  const SupplierDetailPage(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supId = intOf(id);
    final stmtAsync = ref.watch(supplierStatementProvider(supId));
    final currency = ref.watch(currencySymbolProvider);

    return stmtAsync.when(
      loading: () => const NavyScaffold(title: 'كشف حساب المورد', child: Center(child: CircularProgressIndicator())),
      error: (e, _) => NavyScaffold(
        title: 'المورد',
        child: Center(child: Text('$e', style: const TextStyle(color: AppColors.danger))),
      ),
      data: (stmt) {
        final sup = stmt['supplier'] is Map ? Map<String, dynamic>.from(stmt['supplier'] as Map) : const <String, dynamic>{};
        final name = '${sup['name'] ?? 'مورد #$id'}';
        final currentBalance = numOf(stmt['current_balance']);
        final txs = stmt['transactions'] is List
            ? (stmt['transactions'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
                .reversed
                .toList()
            : const <Map<String, dynamic>>[];

        final totalPurchases = txs.fold<double>(0, (s, r) => s + numOf(r['credit']));
        final totalPaid = txs.fold<double>(0, (s, r) => s + numOf(r['debit']));

        return NavyScaffold(
          title: name,
          onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
          bottom: Row(children: [
            Expanded(
              child: PFilledButton(
                onPressed: () => showSheet(context, _PurchaseInvoiceSheet(supplierId: supId, supplierName: name)),
                child: const Text('+ فاتورة توريد'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: POutlinedButton(
                onPressed: () => showSheet(
                  context,
                  _PaymentSheet(customer: false, partyId: supId, partyName: name),
                ),
                child: const Text('+ سند صرف'),
              ),
            ),
          ]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _SumCard('التوريدات', '${money(totalPurchases)} $currency', AppColors.navy),
              const SizedBox(width: 8),
              _SumCard('المسدّد', '${money(totalPaid)} $currency', AppColors.success),
              const SizedBox(width: 8),
              _SumCard('الرصيد الحالي له', '${money(currentBalance)} $currency', AppColors.danger),
            ]),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(spacing: 8, runSpacing: 6, children: [
                ActionChip(
                  avatar: const Icon(Icons.picture_as_pdf_rounded, size: 17, color: AppColors.danger),
                  label: const Text('طباعة كشف المورد PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  onPressed: () async {
                    try {
                      await ref.read(entityRepoProvider).openPdf('supplier_soa', supId);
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
                      await ref.read(entityRepoProvider).openExcel('supplier_soa', supId);
                    } catch (err) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                      }
                    }
                  },
                ),
              ]),
            ),
            const SectionTitle('كشف حركات المورد'),
            if (txs.isEmpty)
              const EmptyState(icon: Icons.store_mall_directory_outlined, text: 'لا توجد حركات مسجلة لهذا المورد'),
            for (final r in txs)
              Panel(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                accent: numOf(r['credit']) > 0 ? AppColors.warning : AppColors.success,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${r['description'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${dateStr(r['date'])} • ${r['reference'] ?? ''}'),
                  trailing: Text(
                    numOf(r['credit']) > 0
                        ? '+ ${money(numOf(r['credit']))} $currency'
                        : '- ${money(numOf(r['debit']))} $currency',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: numOf(r['credit']) > 0 ? AppColors.warning : AppColors.success,
                    ),
                  ),
                ),
              ),
          ]),
        );
      },
    );
  }
}

class _PurchaseInvoiceSheet extends ConsumerStatefulWidget {
  const _PurchaseInvoiceSheet({required this.supplierId, required this.supplierName});
  final int supplierId;
  final String supplierName;
  @override
  ConsumerState<_PurchaseInvoiceSheet> createState() => _PurchaseInvoiceSheetState();
}

class _PurchaseInvoiceSheetState extends ConsumerState<_PurchaseInvoiceSheet> {
  String? _matId;
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _invNo = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    for (final c in [_qty, _price, _invNo, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mats = ref.watch(docsProvider('materials')).valueOrNull ?? const <Doc>[];
    final currency = ref.watch(currencySymbolProvider);
    final total = (parseNum(_qty.text) ?? 0) * (parseNum(_price.text) ?? 0);

    return SheetForm(
      title: 'فاتورة مشتريات - ${widget.supplierName}',
      onSave: () => ref.read(entityRepoProvider).createPurchaseInvoice(
            supplierId: widget.supplierId,
            date: _date,
            invoiceNumber: _invNo.text.trim(),
            notes: _notes.text.trim(),
            items: [
              {
                'material_id': intOf(_matId),
                'quantity': parseNum(_qty.text)!,
                'unit_price': parseNum(_price.text)!,
              },
            ],
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _matId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخامة المورّدة'),
            items: [
              for (final m in mats)
                DropdownMenuItem(value: m.id, child: Text('${m.s('name')} (${m.s('unitName')})')),
            ],
            onChanged: (v) {
              setState(() {
                _matId = v;
                final picked = mats.where((m) => m.id == v).firstOrNull;
                if (picked != null && picked.n('last_purchase_price') > 0 && _price.text.isEmpty) {
                  _price.text = '${picked.n('last_purchase_price')}';
                }
              });
            },
            validator: (v) => v == null ? 'اختر الخامة' : null,
          ),
        ),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_qty, 'الكمية', number: true)),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_price, 'سعر الوحدة ($currency)', number: true)),
        appField(_invNo, 'رقم فاتورة المورد (اختياري)', required: false),
        DateField(label: 'تاريخ الفاتورة', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات', required: false),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            'الإجمالي: ${money(total)} $currency (تُضاف الكمية تلقائياً لرصيد المخزن)',
            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.navy),
          ),
        ),
      ],
    );
  }
}

// =====================================================================
// Multi-Treasury + Transactions + Inter-Treasury Transfers
// =====================================================================

class TreasuryPage extends ConsumerStatefulWidget {
  const TreasuryPage({super.key});
  @override
  ConsumerState<TreasuryPage> createState() => _TreasuryPageState();
}

class _TreasuryPageState extends ConsumerState<TreasuryPage> {
  int? _selectedTreasuryId;

  @override
  Widget build(BuildContext context) {
    final treasuriesAsync = ref.watch(docsProvider('treasuries'));
    final currency = ref.watch(currencySymbolProvider);

    return NavyScaffold(
      title: 'الخزائن والعُهد المالية',
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      bottom: Row(children: [
        Expanded(
          child: PFilledButton(
            onPressed: () => showSheet(context, EntityForm(expenseDef)),
            child: const Text('+ تسجيل مصروف'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: POutlinedButton(
            onPressed: () => showSheet(context, const _TreasuryTransferSheet()),
            child: const Text('تحويل بين خزائن'),
          ),
        ),
      ]),
      child: treasuriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e', style: const TextStyle(color: AppColors.danger))),
        data: (treasuries) {
          if (treasuries.isEmpty) {
            return const EmptyState(icon: Icons.savings_outlined, text: 'لا توجد خزائن معرفة حالياً');
          }
          _selectedTreasuryId ??= treasuries.first.intId;
          final active = treasuries.where((t) => t.intId == _selectedTreasuryId).firstOrNull ?? treasuries.first;
          final totalAll = treasuries.fold<double>(0, (s, t) => s + t.n('balance'));
          final txsAsync = ref.watch(treasuryTransactionsProvider(active.intId));

          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              accent: AppColors.gold,
              child: Column(children: [
                const Text('إجمالي السيولة بجميع الخزائن', style: TextStyle(fontSize: 12, color: Colors.black54)),
                const SizedBox(height: 4),
                Text(
                  '${money(totalAll)} $currency',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.navy),
                ),
              ]),
            ),
            const SectionTitle('اختر الخزينة لعرض دفتر حركاتها'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final t in treasuries)
                  ChoiceChip(
                    selected: t.intId == active.intId,
                    onSelected: (_) => setState(() => _selectedTreasuryId = t.intId),
                    label: Text('${t.s('name')} (${money(t.n('balance'))})'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Panel(
              accent: AppColors.blue,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(active.s('name'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (active.mapOf('branch') != null)
                      Text('${active.mapOf('branch')!['name'] ?? ''}',
                          style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(
                    '${money(active.n('balance'))} $currency',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.blue),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await ref.read(entityRepoProvider).openPdf('treasury_statement', active.intId);
                      } catch (err) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                        }
                      }
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                    label: const Text('طباعة كشف الخزينة PDF', style: TextStyle(fontSize: 12)),
                  ),
                ]),
              ]),
            ),
            const SectionTitle('آخر حركات الخزينة المختارة'),
            txsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('$e', style: const TextStyle(color: AppColors.danger)),
              data: (txs) {
                if (txs.isEmpty) {
                  return const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد حركات في هذه الخزينة');
                }
                return Column(children: [
                  for (final tx in txs)
                    Builder(builder: (_) {
                      final type = '${tx['type'] ?? ''}';
                      final isIn = type == 'in' || type == 'deposit' || type == 'income';
                      return Panel(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        accent: isIn ? AppColors.success : AppColors.danger,
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${tx['notes'] ?? tx['description'] ?? (isIn ? 'حركة إيداع / قبض' : 'حركة صرف')}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(dateStr(tx['transaction_date'] ?? tx['created_at'])),
                          trailing: Text(
                            '${isIn ? '+' : '-'} ${money(numOf(tx['amount']))} $currency',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: isIn ? AppColors.success : AppColors.danger,
                            ),
                          ),
                        ),
                      );
                    }),
                ]);
              },
            ),
          ]);
        },
      ),
    );
  }
}

class _TreasuryTransferSheet extends ConsumerStatefulWidget {
  const _TreasuryTransferSheet();
  @override
  ConsumerState<_TreasuryTransferSheet> createState() => _TreasuryTransferSheetState();
}

class _TreasuryTransferSheetState extends ConsumerState<_TreasuryTransferSheet> {
  String? _fromId;
  String? _toId;
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final treasuries = ref.watch(docsProvider('treasuries')).valueOrNull ?? const <Doc>[];
    final currency = ref.watch(currencySymbolProvider);

    return SheetForm(
      title: 'تحويل مالي بين خزينتين',
      onSave: () {
        if (_fromId == _toId) throw 'لا يمكن التحويل لنفس الخزينة.';
        return ref.read(entityRepoProvider).createTreasuryTransfer(
              fromTreasuryId: intOf(_fromId),
              toTreasuryId: intOf(_toId),
              amount: parseNum(_amount.text)!,
              date: _date,
              notes: _notes.text.trim(),
            );
      },
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _fromId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'من الخزينة (المحول منها)'),
            items: [
              for (final t in treasuries)
                DropdownMenuItem(value: t.id, child: Text('${t.s('name')} (${money(t.n('balance'))} $currency)')),
            ],
            onChanged: (v) => setState(() => _fromId = v),
            validator: (v) => v == null ? 'اختر الخزينة المصدر' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _toId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'إلى الخزينة (المستلمة)'),
            items: [
              for (final t in treasuries)
                DropdownMenuItem(value: t.id, child: Text('${t.s('name')} (${money(t.n('balance'))} $currency)')),
            ],
            onChanged: (v) => setState(() => _toId = v),
            validator: (v) => v == null ? 'اختر الخزينة المستلمة' : null,
          ),
        ),
        appField(_amount, 'المبلغ المحوّل ($currency)', number: true),
        DateField(label: 'تاريخ التحويل', onChanged: (d) => _date = d),
        appField(_notes, 'بيان / ملاحظات التحويل', required: false),
      ],
    );
  }
}
