import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/data/entity_repo.dart';
import '../../core/theme/app_colors.dart';
import '../../core/util/fmt.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../reports/in_app_pdf_viewer.dart';

class ProductionPage extends ConsumerStatefulWidget {
  const ProductionPage({super.key});
  @override
  ConsumerState<ProductionPage> createState() => _ProductionPageState();
}

class _ProductionPageState extends ConsumerState<ProductionPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final canWrite = user?.canCreate('execution') ?? false;

    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'تحديث',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => ref.read(entityRepoProvider).refreshAll(),
        ),
        title: const Text('التنفيذ والمبيعات'),
        actions: Navigator.of(context).canPop()
            ? [IconButton(icon: const Icon(Icons.chevron_left, size: 30), onPressed: () => context.pop())]
            : null,
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: AppColors.gold,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(text: 'تذاكر الإنتاج (البونات)'),
            Tab(text: 'فواتير المبيعات'),
          ],
        ),
      ),
      bottomNavigationBar: const AppBottomNav(current: 2),
      body: Container(
        decoration: const BoxDecoration(
          color: AppColors.lightGray,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _TicketsTab(canWrite: canWrite),
                _SalesInvoicesTab(canWrite: canWrite),
              ],
            ),
          ),
          if (canWrite)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: PFilledButton(
                  onPressed: () => showSheet(
                    context,
                    _tabs.index == 0 ? const CreateTicketSheet() : const CreateSalesInvoiceSheet(),
                  ),
                  child: Text(_tabs.index == 0 ? '+ إصدار بون إنتاج جديد' : '+ إنشاء فاتورة مبيعات'),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _TicketsTab extends ConsumerWidget {
  const _TicketsTab({required this.canWrite});
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paginatedDocsProvider('tickets'));
    final currency = ref.watch(currencySymbolProvider);

    if (state.isLoading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return Center(child: Text(state.error!, style: const TextStyle(color: AppColors.danger)));
    }
    final list = state.items;
    if (list.isEmpty) {
      return const EmptyState(icon: Icons.receipt_long_outlined, text: 'لا توجد تذاكر إنتاج مسجلة بعد');
    }
    return RefreshIndicator(
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: list.length + 1,
        itemBuilder: (_, i) {
          if (i == list.length) {
            return PaginationFooter(
              loadedCount: list.length,
              totalCount: state.total,
              currentPage: state.currentPage,
              lastPage: state.lastPage,
              hasMore: state.hasMore,
              isLoadingMore: state.isLoadingMore,
              errorMore: state.errorMore,
              onLoadMore: () => ref.read(paginatedDocsProvider('tickets').notifier).loadMore(),
            );
          }
          final t = list[i];
          final isPump = t.s('casting_method') == 'pump';
          return Appear(
            index: i,
            child: Panel(
              accent: AppColors.blue,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      t.s('ticket_number').isNotEmpty ? t.s('ticket_number') : 'بون #${t.id}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                  ),
                  Pill('${money(t.n('quantity_m3'))} م³', AppColors.success),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${t.s('customerName')}${t.s('siteLocation').isEmpty ? '' : ' • ${t.s('siteLocation')}'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  [
                    t.s('mixName'),
                    t.s('pump_name').isNotEmpty ? t.s('pump_name') : (isPump ? 'مضخة' : 'مزراب'),
                    dateStr(t.data['ticket_date']),
                  ].where((e) => e.isNotEmpty).join(' • '),
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                if (t.s('truckNo').isNotEmpty || t.s('driverName').isNotEmpty)
                  Text(
                    [
                      if (t.s('truckNo').isNotEmpty) 'شاحنة: ${t.s('truckNo')}',
                      if (t.s('driverName').isNotEmpty) 'سائق: ${t.s('driverName')}',
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                if (t.n('price_per_m3') > 0)
                  Text(
                    'سعر المتر: ${money(t.n('price_per_m3'))} $currency',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.blue),
                  ),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton.icon(
                    onPressed: () => openInAppPdf(
                      context,
                      ref,
                      title: 'تذكرة إنتاج ${t.s('ticket_number')}',
                      type: 'ticket',
                      id: t.intId,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('عرض وطباعة PDF'),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _SalesInvoicesTab extends ConsumerWidget {
  const _SalesInvoicesTab({required this.canWrite});
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paginatedDocsProvider('salesInvoices'));
    final currency = ref.watch(currencySymbolProvider);

    if (state.isLoading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.items.isEmpty) {
      return Center(child: Text(state.error!, style: const TextStyle(color: AppColors.danger)));
    }
    final list = state.items;
    if (list.isEmpty) {
      return const EmptyState(icon: Icons.point_of_sale_rounded, text: 'لا توجد فواتير مبيعات مسجلة بعد');
    }
    return RefreshIndicator(
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: list.length + 1,
        itemBuilder: (_, i) {
          if (i == list.length) {
            return PaginationFooter(
              loadedCount: list.length,
              totalCount: state.total,
              currentPage: state.currentPage,
              lastPage: state.lastPage,
              hasMore: state.hasMore,
              isLoadingMore: state.isLoadingMore,
              errorMore: state.errorMore,
              onLoadMore: () => ref.read(paginatedDocsProvider('salesInvoices').notifier).loadMore(),
            );
          }
          final inv = list[i];
          final cur = inv.s('currencySymbol').isNotEmpty ? inv.s('currencySymbol') : currency;
          final custCement = inv.data['use_customer_cement'] == true || inv.data['use_customer_cement'] == 1;
          return Appear(
            index: i,
            child: Panel(
              accent: AppColors.success,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(
                      inv.s('invoice_number').isNotEmpty ? inv.s('invoice_number') : 'فاتورة #${inv.id}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy),
                    ),
                  ),
                  Text(
                    '${money(inv.n('total_amount'))} $cur',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.success),
                  ),
                ]),
                const SizedBox(height: 4),
                Text(inv.s('customerName'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  [
                    '${money(inv.n('quantity_m3'))} م³',
                    inv.s('casting_method') == 'pump' ? 'صب بمضخة' : 'صب مزراب',
                    if (custCement) 'أسمنت عميل',
                    dateStr(inv.data['invoice_date']),
                  ].join(' • '),
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton.icon(
                    onPressed: () => openInAppPdf(
                      context,
                      ref,
                      title: 'فاتورة مبيعات ${inv.s('invoice_number')}',
                      type: 'sales_invoice',
                      id: inv.intId,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('معاينة وطباعة PDF'),
                  ),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class CreateTicketSheet extends ConsumerStatefulWidget {
  const CreateTicketSheet({super.key, this.preselectedCustomerId});
  final String? preselectedCustomerId;

  @override
  ConsumerState<CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends ConsumerState<CreateTicketSheet> {
  late String? _customerId = widget.preselectedCustomerId;
  String? _mixId;
  String? _truckId;
  String? _driverId;
  String _method = 'pump';
  DateTime _date = DateTime.now();
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _site = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_qty, _price, _site, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final mixes = ref.watch(docsProvider('mixDesigns')).valueOrNull ?? const <Doc>[];
    final trucks = ref.watch(docsProvider('trucks')).valueOrNull ?? const <Doc>[];
    final drivers = ref.watch(docsProvider('drivers')).valueOrNull ?? const <Doc>[];

    return SheetForm(
      title: 'إصدار تذكرة إنتاج (بون)',
      button: 'حفظ البون',
      onSave: () => ref.read(entityRepoProvider).createProductionTicket(
            customerId: intOf(_customerId),
            mixDesignId: intOf(_mixId),
            date: _date,
            quantityM3: parseNum(_qty.text)!,
            pricePerM3: parseNum(_price.text),
            truckId: intOf(_truckId),
            driverId: intOf(_driverId),
            siteLocation: _site.text.trim(),
            castingMethod: _method,
            notes: _notes.text.trim(),
          ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: customers.any((c) => c.id == _customerId) ? _customerId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'العميل'),
            items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
            onChanged: (v) => setState(() => _customerId = v),
            validator: (v) => v == null ? 'اختر العميل' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: mixes.any((m) => m.id == _mixId) ? _mixId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخلطة الخرسانية'),
            items: [
              for (final m in mixes)
                DropdownMenuItem(
                  value: m.id,
                  child: Text('${m.s('name')}${m.s('effort_content').isEmpty ? '' : ' (${m.s('effort_content')})'}'),
                ),
            ],
            onChanged: (v) {
              setState(() {
                _mixId = v;
                final picked = mixes.where((m) => m.id == v).firstOrNull;
                if (picked != null && picked.n('base_price_per_m3') > 0 && _price.text.isEmpty) {
                  _price.text = '${picked.n('base_price_per_m3')}';
                }
              });
            },
            validator: (v) => v == null ? 'اختر الخلطة' : null,
          ),
        ),
        appField(_qty, 'الكمية المنتجة (م³)', number: true),
        appField(_price, 'سعر المتر (اختياري)', number: true, required: false, allowZero: true),
        appField(_site, 'موقع الصب', required: false),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'طريقة الصب'),
            items: const [
              DropdownMenuItem(value: 'pump', child: Text('مضخة')),
              DropdownMenuItem(value: 'chute', child: Text('مزراب')),
            ],
            onChanged: (v) => setState(() => _method = v ?? _method),
          ),
        ),
        if (trucks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _truckId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'الشاحنة / الخلاطة (اختياري)'),
              items: [for (final t in trucks) DropdownMenuItem(value: t.id, child: Text(t.s('displayPlate')))],
              onChanged: (v) => setState(() => _truckId = v),
            ),
          ),
        if (drivers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: DropdownButtonFormField<String>(
              initialValue: _driverId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'السائق (اختياري)'),
              items: [for (final d in drivers) DropdownMenuItem(value: d.id, child: Text(d.s('name')))],
              onChanged: (v) => setState(() => _driverId = v),
            ),
          ),
        DateField(label: 'تاريخ البون', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات', required: false),
      ],
    );
  }
}

class CreateSalesInvoiceSheet extends ConsumerStatefulWidget {
  const CreateSalesInvoiceSheet({super.key, this.preselectedCustomerId});
  final String? preselectedCustomerId;

  @override
  ConsumerState<CreateSalesInvoiceSheet> createState() => _CreateSalesInvoiceSheetState();
}

class _CreateSalesInvoiceSheetState extends ConsumerState<CreateSalesInvoiceSheet> {
  late String? _customerId = widget.preselectedCustomerId;
  String? _mixId;
  String _casting = 'pump';
  bool _useCustomerCement = false;
  DateTime _date = DateTime.now();
  final _desc = TextEditingController(text: 'توريد خرسانة جاهزة');
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _pumpPrice = TextEditingController(text: '0');
  final _discount = TextEditingController(text: '0');
  final _notes = TextEditingController();

  @override
  void dispose() {
    for (final c in [_desc, _qty, _price, _pumpPrice, _discount, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(docsProvider('customers')).valueOrNull ?? const <Doc>[];
    final mixes = ref.watch(docsProvider('mixDesigns')).valueOrNull ?? const <Doc>[];
    final currency = ref.watch(currencySymbolProvider);

    final q = parseNum(_qty.text) ?? 0;
    final p = parseNum(_price.text) ?? 0;
    final pumpP = _casting == 'pump' ? (parseNum(_pumpPrice.text) ?? 0) : 0.0;
    final disc = parseNum(_discount.text) ?? 0;
    final previewTotal = ((q * p) + (q * pumpP) - disc).clamp(0, double.infinity);

    return SheetForm(
      title: 'إنشاء فاتورة مبيعات',
      button: 'اعتماد وحفظ الفاتورة',
      onSave: () {
        final mix = mixes.where((m) => m.id == _mixId).firstOrNull;
        return ref.read(entityRepoProvider).createSalesInvoice(
              customerId: intOf(_customerId),
              date: _date,
              castingMethod: _casting,
              pumpCostPerM3: pumpP,
              discountAmount: disc,
              useCustomerCement: _useCustomerCement,
              notes: _notes.text.trim(),
              items: [
                {
                  if (_mixId != null) 'mix_design_id': intOf(_mixId),
                  if (mix != null && mix.s('effort_content').isNotEmpty) 'effort_content': mix.s('effort_content'),
                  if (mix != null && mix.s('cement_content').isNotEmpty) 'cement_content': mix.s('cement_content'),
                  'description': _desc.text.trim().isEmpty ? (mix?.s('name') ?? 'خرسانة جاهزة') : _desc.text.trim(),
                  'quantity': q,
                  'unit_price': p,
                },
              ],
            );
      },
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: customers.any((c) => c.id == _customerId) ? _customerId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'العميل'),
            items: [for (final c in customers) DropdownMenuItem(value: c.id, child: Text(c.s('name')))],
            onChanged: (v) => setState(() => _customerId = v),
            validator: (v) => v == null ? 'اختر العميل' : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: mixes.any((m) => m.id == _mixId) ? _mixId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الخلطة الخرسانية (اختياري)'),
            items: [for (final m in mixes) DropdownMenuItem(value: m.id, child: Text(m.s('name')))],
            onChanged: (v) {
              setState(() {
                _mixId = v;
                final picked = mixes.where((m) => m.id == v).firstOrNull;
                if (picked != null) {
                  _desc.text = picked.s('name');
                  if (picked.n('base_price_per_m3') > 0 && _price.text.isEmpty) {
                    _price.text = '${picked.n('base_price_per_m3')}';
                  }
                }
              });
            },
          ),
        ),
        appField(_desc, 'البيان / الصنف'),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_qty, 'الكمية (م³)', number: true)),
        Focus(onFocusChange: (_) => setState(() {}), child: appField(_price, 'سعر المتر ($currency)', number: true)),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _casting,
            decoration: const InputDecoration(labelText: 'طريقة الصب'),
            items: const [
              DropdownMenuItem(value: 'pump', child: Text('مضخة')),
              DropdownMenuItem(value: 'chute', child: Text('مزراب')),
            ],
            onChanged: (v) => setState(() => _casting = v ?? _casting),
          ),
        ),
        if (_casting == 'pump')
          Focus(
            onFocusChange: (_) => setState(() {}),
            child: appField(_pumpPrice, 'أجرة المضخة للمتر ($currency)', number: true, required: false, allowZero: true),
          ),
        Focus(
          onFocusChange: (_) => setState(() {}),
          child: appField(_discount, 'مبلغ الخصم (إن وجد)', number: true, required: false, allowZero: true),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _useCustomerCement,
          onChanged: (v) => setState(() => _useCustomerCement = v),
          title: const Text('خصم الأسمنت من عهدة العميل', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ),
        DateField(label: 'تاريخ الفاتورة', onChanged: (d) => _date = d),
        appField(_notes, 'ملاحظات الفاتورة', required: false),
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(color: AppColors.greenTint, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('إجمالي الفاتورة:', style: TextStyle(fontWeight: FontWeight.w800)),
            Text(
              '${money(previewTotal)} $currency',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: AppColors.success),
            ),
          ]),
        ),
      ],
    );
  }
}
