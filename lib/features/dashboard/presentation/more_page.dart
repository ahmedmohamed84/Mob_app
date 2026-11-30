import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backup/backup_service.dart';
import '../../../core/config/app_config.dart';
import '../../../core/config/server_config.dart';
import '../../../core/data/entity_repo.dart';
import '../../../core/license/license.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/auth_repository.dart';
import '../../settings/server_settings_sheet.dart';

class _Item {
  const _Item(this.label, this.icon, this.route, this.module);
  final String label, route, module;
  final IconData icon;
}

const _financeItems = <_Item>[
  _Item('الخزائن والتحويلات', Icons.account_balance_wallet_rounded, '/treasury', 'treasury'),
  _Item('المصروفات اليومية', Icons.receipt_long_rounded, '/expenses', 'expenses'),
  _Item('الشيكات والأوراق التجارية', Icons.payments_outlined, '/cheques', 'cheques'),
  _Item('عروض الأسعار', Icons.request_quote_rounded, '/quotations', 'quotations'),
  _Item('التقارير والملخص المالي', Icons.bar_chart_rounded, '/reports', 'reports'),
];

const _opsItems = <_Item>[
  _Item('الموردون والمشتريات', Icons.store_rounded, '/suppliers', 'suppliers'),
  _Item('المخازن وحركة الخامات', Icons.inventory_2_rounded, '/warehouse', 'warehouse'),
  _Item('حجوزات وجدولة المضخات', Icons.water_rounded, '/pumps', 'pumps'),
  _Item('معمل الجودة وفحوصات المكعبات', Icons.science_rounded, '/lab', 'lab'),
  _Item('تصميم الخلطات الخرسانية', Icons.layers_rounded, '/mixes', 'mixes'),
];

const _hrAndAiItems = <_Item>[
  _Item('العاملون والرواتب', Icons.badge_rounded, '/employees', 'hr'),
  _Item('الحضور والانصراف', Icons.fingerprint_rounded, '/attendance', 'hr'),
  _Item('مسير الرواتب المنصرفة', Icons.payments_rounded, '/payroll', 'hr'),
  _Item('سلف العاملين', Icons.request_page_rounded, '/advances', 'hr'),
  _Item('الجزاءات الإدارية', Icons.gavel_rounded, '/penalties', 'hr'),
  _Item('الإجازات والموافقات', Icons.beach_access_rounded, '/leaves', 'hr'),
  _Item('Mixora للتحليل واتخاذ القرار', Icons.insights_rounded, '/intelligence', 'intelligence'),
  _Item('التوصيات والاعتماد', Icons.lightbulb_rounded, '/recommendations', 'intelligence'),
];

class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final branch = ref.watch(selectedBranchProvider);
    final plant = ref.watch(plantNameProvider);
    final lic = ref.watch(licenseProvider);
    final cfg = ref.watch(serverConfigProvider);
    if (user == null) return const SizedBox.shrink();

    final name = user.name.trim().isNotEmpty ? user.name : user.email;

    Widget tile(IconData i, String t, VoidCallback onTap, {Color color = AppColors.blue, String? sub}) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Panel(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                child: Icon(i, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
                  if (sub != null && sub.isNotEmpty)
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                ]),
              ),
              const Icon(Icons.chevron_left, color: Colors.black26),
            ]),
          ),
        );

    List<Widget> renderGroup(String title, List<_Item> group) {
      final allowed = group.where((i) => user.can(i.module)).toList();
      if (allowed.isEmpty) return const [];
      return [
        SectionTitle(title),
        for (final i in allowed)
          if (lic.has(kModuleFeature[i.module]))
            tile(i.icon, i.label, () => context.push(i.route))
          else
            tile(
              Icons.lock_rounded,
              '${i.label} (غير مفعّلة بالترخيص)',
              () => context.push('/subscription'),
              color: Colors.black38,
            ),
      ];
    }

    return NavyScaffold(
      title: 'المزيد والإعدادات',
      tab: 4,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Panel(
          child: Row(children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: AppColors.navy,
              child: Text(
                name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text('${user.primaryRole.labelAr} • $plant', style: const TextStyle(color: Colors.black54, fontSize: 12)),
                const SizedBox(height: 6),
                const Wrap(spacing: 6, runSpacing: 6, children: [
                  SyncBadge(),
                  BranchChipButton(light: false),
                ]),
              ]),
            ),
          ]),
        ),
        ...renderGroup('المالية والحسابات', _financeItems),
        ...renderGroup('المخازن والمشتريات والجودة', _opsItems),
        ...renderGroup('الموارد البشرية ودعم القرار', _hrAndAiItems),
        const SectionTitle('الإعدادات والاتصال'),
        tile(
          Icons.dns_rounded,
          'إعدادات السيرفر والاتصال',
          () => context.push('/settings'),
          color: AppColors.navy,
          sub: cfg.displayHost,
        ),
        if (user.canSwitchBranch && user.branches.length > 1)
          tile(
            Icons.hub_rounded,
            'تبديل الفرع النشط (${branch?.displayName ?? ''})',
            () => showSheet(context, const BranchSwitcherSheet()),
            color: AppColors.blue,
          ),
        tile(
          Icons.workspace_premium_rounded,
          'حالة الترخيص والوحدات المفعّلة',
          () => context.push('/subscription'),
          color: AppColors.gold,
        ),
        if (user.primaryRole.isOwnerLevel)
          tile(
            Icons.ios_share_rounded,
            'تصدير ملخص البيانات (JSON)',
            () => exportSnapshotJson(ref, plant),
            color: AppColors.success,
          ),
        tile(
          Icons.password_rounded,
          'تغيير كلمة المرور',
          () => showSheet(context, const _ChangePasswordSheet()),
          color: AppColors.navy,
        ),
        tile(
          Icons.logout_rounded,
          'تسجيل الخروج',
          () => ref.read(authControllerProvider.notifier).signOut(),
          color: AppColors.danger,
        ),
      ]),
    );
  }
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();
  @override
  ConsumerState<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _cur = TextEditingController();
  final _newPass = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _cur.dispose();
    _newPass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'تغيير كلمة المرور',
        onSave: () async {
          if (_newPass.text.length < 6) throw 'كلمة المرور الجديدة يجب ألا تقل عن 6 أحرف';
          if (_newPass.text != _confirm.text) throw 'تأكيد كلمة المرور غير متطابق';
          await ref.read(entityRepoProvider).changePassword(
                currentPassword: _cur.text,
                newPassword: _newPass.text,
              );
        },
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _cur,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
              validator: (v) => (v == null || v.isEmpty) ? 'مطلوب' : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _newPass,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة'),
              validator: (v) => (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة'),
              validator: (v) => v != _newPass.text ? 'غير متطابق' : null,
            ),
          ),
        ],
      );
}
