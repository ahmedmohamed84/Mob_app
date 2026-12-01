import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/data/auth_repository.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';
import '../widgets/app_widgets.dart';
import 'entity.dart';
import 'entity_repo.dart';

class EntityPage extends ConsumerStatefulWidget {
  const EntityPage(
    this.def, {
    super.key,
    this.onTap,
    this.extra,
    this.canAdd = true,
    this.tab,
    this.tabs,
    this.customAddSheet,
  });

  final EntityDef def;
  final void Function(Doc)? onTap;
  final Widget? extra;
  final bool canAdd;
  final int? tab;
  final List<(String, bool Function(Doc))>? tabs;
  final Widget Function()? customAddSheet;

  @override
  ConsumerState<EntityPage> createState() => _EntityPageState();
}

class _EntityPageState extends ConsumerState<EntityPage> {
  String _q = '';
  int _t = 0;
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String v) {
    final trimmed = v.trim();
    setState(() => _q = trimmed);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      ref.read(paginatedDocsProvider(widget.def.collection).notifier).setSearch(trimmed);
    });
  }

  @override
  Widget build(BuildContext context) {
    final def = widget.def;
    final pageState = ref.watch(paginatedDocsProvider(def.collection));
    final currency = ref.watch(currencySymbolProvider);
    final tabs = widget.tabs;
    final showAdd = widget.canAdd && (def.fields.isNotEmpty || widget.customAddSheet != null);

    return NavyScaffold(
      title: def.title,
      scroll: false,
      tab: widget.tab,
      bottom: widget.extra,
      onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'ابحث في ${def.title}...',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          if (showAdd) ...[
            const SizedBox(width: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => showSheet(
                context,
                widget.customAddSheet != null ? widget.customAddSheet!() : EntityForm(def),
              ),
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
              ),
            ),
          ],
        ]),
        if (tabs != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _t = i),
                    child: Container(
                      margin: EdgeInsetsDirectional.only(end: i == tabs.length - 1 ? 0 : 8),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _t == i ? AppColors.blue : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _t == i ? AppColors.blue : AppColors.border),
                      ),
                      child: Text(
                        tabs[i].$1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _t == i ? Colors.white : AppColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: Builder(
            builder: (_) {
              if (pageState.isLoading && pageState.items.isEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              if (pageState.error != null && pageState.items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 42),
                      const SizedBox(height: 8),
                      Text(pageState.error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger)),
                      const SizedBox(height: 12),
                      POutlinedButton(
                        onPressed: () => ref.read(paginatedDocsProvider(def.collection).notifier).loadFirstPage(),
                        child: const Text('إعادة المحاولة'),
                      ),
                    ]),
                  ),
                );
              }
              final ql = _q.toLowerCase();
              final f = pageState.items
                  .where((d) => tabs == null || tabs[_t].$2(d))
                  .where((d) =>
                      ql.isEmpty ||
                      pageState.search.isNotEmpty ||
                      '${def.titleOf(d.data)} ${def.subtitleOf(d.data)}'.toLowerCase().contains(ql))
                  .toList();
              if (f.isEmpty) {
                return EmptyState(
                  icon: def.icon,
                  text: _q.isEmpty && _t == 0
                      ? 'لا توجد سجلات في ${def.title} حالياً.${showAdd ? '\nاضغط + للإضافة.' : ''}'
                      : 'لا توجد نتائج مطابقة للبحث',
                );
              }
              return RefreshIndicator(
                onRefresh: () async => ref.read(entityRepoProvider).refreshAll(),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: f.length + 1,
                  itemBuilder: (_, i) {
                    if (i == f.length) {
                      return PaginationFooter(
                        loadedCount: pageState.items.length,
                        totalCount: pageState.total,
                        currentPage: pageState.currentPage,
                        lastPage: pageState.lastPage,
                        hasMore: pageState.hasMore,
                        isLoadingMore: pageState.isLoadingMore,
                        errorMore: pageState.errorMore,
                        onLoadMore: () => ref.read(paginatedDocsProvider(def.collection).notifier).loadMore(),
                      );
                    }
                    final d = f[i];
                    final sub = def.subtitleOf(d.data);
                    final tr = def.trailingOf?.call(d.data, currency);
                    return Appear(
                      index: i,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: widget.onTap == null ? null : () => widget.onTap!(d),
                        onLongPress: !def.canDelete
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text('حذف ${def.singular}'),
                                    content: Text('هل تريد حذف "${def.titleOf(d.data)}" نهائياً؟'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                                      PFilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: AppColors.danger,
                                          minimumSize: const Size(100, 42),
                                        ),
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('حذف'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  try {
                                    await ref.read(entityRepoProvider).deleteDoc(def.collection, d.id);
                                  } catch (err) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$err')));
                                    }
                                  }
                                }
                              },
                        child: Panel(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(color: AppColors.blueTint, borderRadius: BorderRadius.circular(12)),
                              child: Icon(def.icon, color: AppColors.blue),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(
                                  def.titleOf(d.data),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink),
                                ),
                                if (sub.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(sub, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                  ),
                              ]),
                            ),
                            if (tr != null && tr.isNotEmpty)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(start: 8),
                                child: Text(
                                  tr,
                                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.blue, fontSize: 13),
                                ),
                              ),
                            if (widget.onTap != null) const Icon(Icons.chevron_left, color: Colors.black26),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class EntityForm extends ConsumerStatefulWidget {
  const EntityForm(this.def, {super.key});
  final EntityDef def;
  @override
  ConsumerState<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends ConsumerState<EntityForm> {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.def.fields)
      if (f.type == FT.text || f.type == FT.multiline || f.type == FT.number)
        f.key: TextEditingController(text: f.initial?.toString() ?? ''),
  };

  late final Map<String, String?> _sel = {
    for (final f in widget.def.fields)
      if (f.type == FT.choice && f.initial != null) f.key: '${f.initial}',
  };

  final _dates = <String, DateTime>{};

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final data = <String, dynamic>{...widget.def.defaults};
    for (final f in widget.def.fields) {
      switch (f.type) {
        case FT.text:
        case FT.multiline:
          data[f.key] = _c[f.key]!.text.trim();
        case FT.number:
          data[f.key] = parseNum(_c[f.key]!.text) ?? 0;
        case FT.date:
          data[f.key] = dayKey(_dates[f.key] ?? DateTime.now());
        case FT.choice:
          data[f.key] = _sel[f.key] ?? '';
        case FT.ref:
          final id = _sel[f.key];
          if (id != null && id.isNotEmpty) {
            final list = ref.read(docsProvider(f.ref!)).valueOrNull ?? const <Doc>[];
            data['${f.key}Id'] = id;
            data['${f.key}Name'] =
                list.where((x) => x.id == id).map((x) => x.s(f.refLabelKey)).firstOrNull ?? '';
          }
      }
    }
    await ref.read(entityRepoProvider).add(widget.def.collection, data);
  }

  Widget _drop(FieldDef f, List<(String, String)> items, {bool loading = false, String? emptyHint}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey('${f.key}_${items.length}_$loading'),
          initialValue: items.any((e) => e.$1 == _sel[f.key]) ? _sel[f.key] : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: f.label,
            helperText: (!loading && items.isEmpty) ? (emptyHint ?? 'لا توجد عناصر معرفة في هذه القائمة على السيرفر') : null,
            helperStyle: const TextStyle(color: AppColors.warning, fontSize: 11, fontWeight: FontWeight.w600),
            suffixIcon: loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
          items: [
            for (final i in items)
              DropdownMenuItem(value: i.$1, child: Text(i.$2, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: loading || items.isEmpty
              ? null
              : (v) {
                  setState(() {
                    _sel[f.key] = v;
                    if (f.key == 'customer' && v != null && _c.containsKey('customer_name')) {
                      final found = items.where((x) => x.$1 == v).firstOrNull;
                      if (found != null && _c['customer_name']!.text.trim().isEmpty) {
                        _c['customer_name']!.text = found.$2;
                      }
                    }
                  });
                },
          validator: (v) => f.required && (v == null || v.isEmpty) ? 'مطلوب' : null,
        ),
      );

  Widget _field(FieldDef f) {
    switch (f.type) {
      case FT.date:
        return DateField(label: f.label, onChanged: (d) => _dates[f.key] = d);
      case FT.choice:
        return _drop(f, f.options);
      case FT.ref:
        final asyncList = ref.watch(docsProvider(f.ref!));
        if (asyncList.isLoading && !asyncList.hasValue) {
          return _drop(f, const [], loading: true);
        }
        final list = asyncList.valueOrNull ?? const <Doc>[];
        return _drop(
          f,
          [
            for (final d in list)
              (
                d.id,
                d.s(f.refLabelKey).isNotEmpty
                    ? d.s(f.refLabelKey)
                    : (d.s('name').isNotEmpty ? d.s('name') : '#${d.id}'),
              ),
          ],
          emptyHint: f.ref == 'expenseCategories'
              ? 'لا توجد بنود حسابات مصروفات راجعة من السيرفر — يرجى رفع تحديث السيرفر v1.2.31'
              : null,
        );
      default:
        return appField(
          _c[f.key]!,
          f.label,
          number: f.type == FT.number,
          required: f.required,
          allowZero: f.allowZero,
          lines: f.type == FT.multiline ? 3 : 1,
        );
    }
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'إضافة ${widget.def.singular}',
        onSave: _save,
        children: [for (final f in widget.def.fields) _field(f)],
      );
}
