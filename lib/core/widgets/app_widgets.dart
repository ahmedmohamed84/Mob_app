import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/settings/server_settings_sheet.dart';
import '../config/app_config.dart';
import '../data/sync_status.dart';
import '../license/license.dart';
import '../theme/app_colors.dart';
import '../util/fmt.dart';

class AerqonLogo extends StatelessWidget {
  const AerqonLogo({super.key, this.scale = 1});
  final double scale;
  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.change_history_rounded, size: 44 * scale, color: AppColors.gold),
          SizedBox(height: 2 * scale),
          Text('AERQON',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 28 * scale,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 5,
                  height: 1.1)),
          Text('READY MIX CONCRETE ERP',
              style: TextStyle(
                  color: Colors.white70, fontSize: 10 * scale, fontWeight: FontWeight.w600, letterSpacing: 2)),
        ]),
      );
}

class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, required this.enabled});
  final Widget child;
  final bool enabled;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  void _set(bool v) {
    if (widget.enabled && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? .96 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: AnimatedOpacity(
              opacity: _down ? .88 : 1, duration: const Duration(milliseconds: 110), child: widget.child),
        ),
      );
}

class PFilledButton extends StatelessWidget {
  const PFilledButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) =>
      PressScale(enabled: onPressed != null, child: FilledButton(onPressed: onPressed, style: style, child: child));
}

class POutlinedButton extends StatelessWidget {
  const POutlinedButton({super.key, required this.onPressed, required this.child, this.style});
  final VoidCallback? onPressed;
  final Widget child;
  final ButtonStyle? style;
  @override
  Widget build(BuildContext context) => PressScale(
      enabled: onPressed != null, child: OutlinedButton(onPressed: onPressed, style: style, child: child));
}

class SyncBadge extends ConsumerWidget {
  const SyncBadge({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(syncStatusProvider).valueOrNull ?? SyncStatus.synced;
    final (icon, text, color) = switch (st) {
      SyncStatus.synced => (Icons.cloud_done_rounded, 'متصل بالسيرفر', AppColors.success),
      SyncStatus.syncing => (Icons.cloud_sync_rounded, 'جاري التحديث...', AppColors.warning),
      SyncStatus.offline => (Icons.cloud_off_rounded, 'غير متصل بالشبكة', AppColors.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: light ? .92 : 1), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      ]),
    );
  }
}

/// Interactive Branch Badge shown in headers when user can switch branches.
class BranchChipButton extends ConsumerWidget {
  const BranchChipButton({super.key, this.light = true});
  final bool light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final sel = ref.watch(selectedBranchProvider);
    if (user == null || sel == null) return const SizedBox.shrink();
    final canSwitch = user.canSwitchBranch && user.branches.length > 1;

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: canSwitch ? () => showSheet(context, const BranchSwitcherSheet()) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: light ? Colors.white.withValues(alpha: .16) : AppColors.blueTint,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: light ? Colors.white30 : AppColors.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.hub_rounded, size: 14, color: light ? AppColors.gold : AppColors.blue),
          const SizedBox(width: 5),
          Text(
            sel.displayName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: light ? Colors.white : AppColors.navy,
            ),
          ),
          if (canSwitch) ...[
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: light ? Colors.white70 : AppColors.navy),
          ],
        ]),
      ),
    );
  }
}

class NavyScaffold extends ConsumerWidget {
  const NavyScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.bottom,
    this.scroll = true,
    this.tab,
    this.onRefresh,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;
  final Widget? bottom;
  final bool scroll;
  final int? tab;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canPop = Navigator.of(context).canPop();
    final showBack = canPop || tab == null;
    Widget content = scroll
        ? SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: child,
          )
        : Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: child);

    if (onRefresh != null && scroll) {
      content = RefreshIndicator(onRefresh: onRefresh!, child: content);
    }

    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: showBack
            ? IconButton(
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_back_rounded, size: 24),
                onPressed: () {
                  if (canPop) {
                    context.pop();
                  } else {
                    context.go('/dashboard');
                  }
                },
              )
            : null,
        title: Text(title),
        actions: [
          ...?actions,
          IconButton(
            tooltip: 'تحديث البيانات',
            icon: const Icon(Icons.refresh_rounded, size: 22),
            onPressed: () {
              if (onRefresh != null) {
                onRefresh!();
              } else {
                ref.read(dataRefreshTickProvider.notifier).update((v) => v + 1);
              }
            },
          ),
        ],
      ),
      bottomNavigationBar: tab == null ? null : AppBottomNav(current: tab!),
      body: Container(
        decoration: const BoxDecoration(
          color: AppColors.lightGray,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          Expanded(child: content),
          if (bottom != null)
            SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: bottom)),
        ]),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.accent});
  final Widget child;
  final EdgeInsets padding;
  final Color? accent;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accent != null ? accent!.withValues(alpha: .45) : AppColors.border,
            width: accent != null ? 1.4 : 1,
          ),
          boxShadow: const [BoxShadow(color: Color(0x0A0B1F4B), blurRadius: 10, offset: Offset(0, 3))],
        ),
        child: child,
      );
}

class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 240 + index.clamp(0, 8) * 35),
        curve: Curves.easeOut,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c)),
        child: child,
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Colors.black26),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          ]),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.navy)),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
      );
}

class NavyButton extends StatelessWidget {
  const NavyButton(this.label, {super.key, this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => PFilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.navy, foregroundColor: Colors.white),
        onPressed: onPressed,
        child: Text(label),
      );
}

Widget appField(
  TextEditingController c,
  String label, {
  bool number = false,
  bool required = true,
  bool allowZero = false,
  int lines = 1,
}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        maxLines: lines,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : (lines > 1 ? TextInputType.multiline : TextInputType.text),
        decoration: InputDecoration(labelText: label),
        validator: (v) {
          final t = (v ?? '').trim();
          if (t.isEmpty) return required ? 'مطلوب' : null;
          if (number) {
            final n = parseNum(t);
            if (n == null) return 'أدخل رقماً صحيحاً';
            if (required && !allowZero && n <= 0) return 'يجب أن يكون أكبر من صفر';
          }
          return null;
        },
      ),
    );

class DateField extends StatefulWidget {
  const DateField({super.key, required this.label, required this.onChanged, this.initial});
  final String label;
  final DateTime? initial;
  final ValueChanged<DateTime> onChanged;
  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late DateTime _d = widget.initial ?? DateTime.now();
  late final _c = TextEditingController(text: dateStr(_d));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: _c,
          readOnly: true,
          decoration: InputDecoration(labelText: widget.label, suffixIcon: const Icon(Icons.calendar_today_outlined)),
          onTap: () async {
            final p = await showDatePicker(
                context: context, initialDate: _d, firstDate: DateTime(2020), lastDate: DateTime(2100));
            if (p != null) {
              setState(() {
                _d = p;
                _c.text = dateStr(p);
              });
              widget.onChanged(p);
            }
          },
        ),
      );
}

Future<T?> showSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(sheetCtx).viewInsets.bottom + 16),
        child: SingleChildScrollView(child: child),
      ),
    );

class SheetForm extends StatefulWidget {
  const SheetForm({super.key, required this.title, required this.children, required this.onSave, this.button = 'حفظ'});
  final String title, button;
  final List<Widget> children;
  final Future<void> Function() onSave;
  @override
  State<SheetForm> createState() => _SheetFormState();
}

class _SheetFormState extends State<SheetForm> {
  final _key = GlobalKey<FormState>();
  bool _busy = false;
  String? _err;

  Future<void> _go() async {
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.onSave();
      HapticFeedback.lightImpact();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تم الحفظ بنجاح'), duration: Duration(seconds: 2)));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          ...widget.children,
          if (_err != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(_err!, style: const TextStyle(color: AppColors.danger, fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ),
          PFilledButton(
            onPressed: _busy ? null : _go,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : Text(widget.button),
          ),
        ]),
      );
}

class KpiTile extends StatelessWidget {
  const KpiTile(this.label, this.value, this.unit, this.icon, this.color, this.tint, {super.key, this.sub, this.onTap});
  final String label, value, unit;
  final String? sub;
  final IconData icon;
  final Color color, tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Appear(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(icon, color: color, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppColors.ink))),
                  ]),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      const SizedBox(width: 5),
                      Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(unit, style: const TextStyle(fontSize: 11.5, color: Colors.black54))),
                    ]),
                  ),
                  Text(sub ?? ' ', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ]),
          ),
        ),
      );
}

class AppBottomNav extends ConsumerWidget {
  const AppBottomNav({super.key, required this.current});
  final int current;
  static const _tabs = <(String, IconData, String, String?)>[
    ('الرئيسية', Icons.home_rounded, '/dashboard', null),
    ('العملاء', Icons.groups_rounded, '/customers', 'customers'),
    ('التنفيذ', Icons.factory_rounded, '/execution', 'execution'),
    ('الأسطول', Icons.local_shipping_rounded, '/equipment', 'equipment'),
    ('المزيد', Icons.grid_view_rounded, '/more', null),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final lic = ref.watch(licenseProvider);
    final visible = [
      for (var i = 0; i < _tabs.length; i++)
        if (_tabs[i].$4 == null ||
            ((user?.can(_tabs[i].$4!) ?? false) && lic.has(kModuleFeature[_tabs[i].$4!])))
          i,
    ];
    final sel = visible.indexOf(current);
    return NavigationBar(
      selectedIndex: sel < 0 ? 0 : sel,
      onDestinationSelected: (i) {
        if (visible[i] != current) context.go(_tabs[visible[i]].$3);
      },
      destinations: [for (final i in visible) NavigationDestination(icon: Icon(_tabs[i].$2), label: _tabs[i].$1)],
    );
  }
}

/// Hero image + white rounded card; includes a top-end Server Settings button for instant URL editing.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.child, this.back = false, this.showServerAction = true});
  final Widget child;
  final bool back;
  final bool showServerAction;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.navy,
        body: Stack(fit: StackFit.expand, children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 250,
            child: Image.asset('assets/images/aerqon_home.jpg', fit: BoxFit.cover, alignment: Alignment.center),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 250,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: .48), Colors.transparent],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showServerAction)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.black.withValues(alpha: .38),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      onPressed: () => showSheet(context, const ServerSettingsSheet()),
                      icon: const Icon(Icons.dns_rounded, size: 18, color: AppColors.gold),
                      label: const Text('إعدادات السيرفر', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    )
                  else
                    const SizedBox.shrink(),
                  if (back)
                    IconButton(
                      icon: const Icon(Icons.chevron_left, color: Colors.white, size: 30),
                      onPressed: () => context.pop(),
                    ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            top: 205,
            child: Container(
              decoration: const BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child)),
              ),
            ),
          ),
        ]),
      );
}

class PaginationFooter extends StatelessWidget {
  const PaginationFooter({
    super.key,
    required this.loadedCount,
    required this.totalCount,
    required this.currentPage,
    required this.lastPage,
    required this.hasMore,
    required this.isLoadingMore,
    required this.onLoadMore,
    this.errorMore,
  });

  final int loadedCount;
  final int totalCount;
  final int currentPage;
  final int lastPage;
  final bool hasMore;
  final bool isLoadingMore;
  final VoidCallback onLoadMore;
  final String? errorMore;

  @override
  Widget build(BuildContext context) {
    if (loadedCount == 0 && !hasMore) return const SizedBox.shrink();

    final displayTotal = totalCount > loadedCount ? totalCount : loadedCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 20),
      child: Column(
        children: [
          Text(
            hasMore
                ? 'عرض $loadedCount من أصل $displayTotal سجل  •  صفحة $currentPage من $lastPage'
                : 'تم عرض جميع السجلات ($displayTotal)',
            style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          if (errorMore != null && errorMore!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              errorMore!,
              style: const TextStyle(fontSize: 12, color: AppColors.danger),
              textAlign: TextAlign.center,
            ),
          ],
          if (hasMore) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: 220,
              child: POutlinedButton(
                onPressed: isLoadingMore ? null : onLoadMore,
                child: isLoadingMore
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.expand_more_rounded, size: 20),
                          SizedBox(width: 6),
                          Text('تحميل المزيد'),
                        ],
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
