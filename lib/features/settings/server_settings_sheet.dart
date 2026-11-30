import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/server_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';
import '../auth/domain/app_user.dart';

/// Bottom sheet & reusable form for editing and testing the ERP Server Base URL.
class ServerSettingsSheet extends ConsumerStatefulWidget {
  const ServerSettingsSheet({super.key});

  @override
  ConsumerState<ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends ConsumerState<ServerSettingsSheet> {
  late final TextEditingController _urlCtrl;
  bool _testing = false;
  bool _saving = false;
  ServerTestResult? _testResult;

  @override
  void initState() {
    super.initState();
    final cur = ref.read(serverConfigProvider).baseUrl;
    _urlCtrl = TextEditingController(text: cur);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final res = await ref.read(serverConfigProvider.notifier).testConnection(_urlCtrl.text);
    if (mounted) {
      setState(() {
        _testing = false;
        _testResult = res;
        if (res.normalizedUrl != null && res.normalizedUrl!.isNotEmpty) {
          _urlCtrl.text = res.normalizedUrl!;
        }
      });
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final raw = _urlCtrl.text.trim();
    final normalized = ServerConfigNotifier.normalizeUrl(raw);
    if (normalized.isEmpty) {
      setState(() {
        _testResult = const ServerTestResult(
          ok: false,
          message: 'الرجاء إدخال رابط موقع صحيح (مثال: https://erp.example.com)',
        );
      });
      return;
    }

    setState(() => _saving = true);
    final previousUrl = ref.read(serverConfigProvider).baseUrl;
    final currentUser = ref.read(currentUserProvider);

    await ref.read(serverConfigProvider.notifier).saveUrl(normalized);

    // If user changed the server URL while signed in to another server, sign out local session cleanly
    if (currentUser != null && previousUrl.isNotEmpty && previousUrl != normalized) {
      await ref.read(authControllerProvider.notifier).clearLocalSession();
    }

    if (mounted) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ رابط السيرفر: $normalized')),
      );
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = ServerConfigNotifier.normalizeUrl(_urlCtrl.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: AppColors.blueTint, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.dns_rounded, color: AppColors.blue),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('إعدادات رابط السيرفر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink)),
              Text('اربط التطبيق بدومين موقع المحطة الخاص بك', style: TextStyle(fontSize: 12, color: Colors.black54)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _urlCtrl,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'رابط موقع النظام (Server URL)',
            hintText: kDefaultServerUrl,
            prefixIcon: Icon(Icons.link_rounded),
          ),
        ),
        const SizedBox(height: 8),
        if (preview.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: AppColors.lightGray, borderRadius: BorderRadius.circular(10)),
            child: Text(
              'مسار الربط التلقائي: $preview/api/v1',
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 11, color: AppColors.navy, fontWeight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          '• يمكنك لصق رابط الموقع مباشرة (مثل https://concrete.com) أو عنوان الشبكة المحلية (مثل http://192.168.1.100/bestchoice/public).',
          style: TextStyle(fontSize: 11, color: Colors.black54),
        ),
        if (_testResult != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (_testResult!.ok ? AppColors.success : AppColors.danger).withValues(alpha: .1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (_testResult!.ok ? AppColors.success : AppColors.danger).withValues(alpha: .4),
              ),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                _testResult!.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                color: _testResult!.ok ? AppColors.success : AppColors.danger,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _testResult!.message,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _testResult!.ok ? AppColors.success : AppColors.danger,
                  ),
                ),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: POutlinedButton(
              onPressed: _testing || _saving ? null : _test,
              child: _testing
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('فحص الاتصال'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PFilledButton(
              onPressed: _saving || _testing ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('حفظ الرابط'),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Full-page settings screen accessible from MorePage (`إعدادات الاتصال والحساب`).
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(serverConfigProvider);
    final user = ref.watch(currentUserProvider);
    final branch = ref.watch(selectedBranchProvider);
    final plant = ref.watch(plantNameProvider);
    final currency = ref.watch(currencySymbolProvider);

    return NavyScaffold(
      title: 'إعدادات النظام والسيرفر',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionTitle('اتصال السيرفر (API v1)'),
        Panel(
          accent: cfg.isConfigured ? AppColors.blue : AppColors.warning,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.dns_rounded, color: AppColors.blue),
              SizedBox(width: 8),
              Expanded(
                child: Text('رابط السيرفر الحالي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              SyncBadge(),
            ]),
            const SizedBox(height: 8),
            SelectableText(
              cfg.isConfigured ? cfg.baseUrl : 'لم يتم ضبط الرابط بعد',
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.navy),
            ),
            if (cfg.isConfigured)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'نقطة الربط: ${cfg.apiV1Url}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ),
            const SizedBox(height: 12),
            PFilledButton(
              onPressed: () => showSheet(context, const ServerSettingsSheet()),
              child: const Text('تعديل رابط السيرفر / فحص الاتصال'),
            ),
          ]),
        ),
        const SectionTitle('بيانات المحطة والفرع النشط'),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _infoRow('اسم المحطة / الشركة', plant),
            _infoRow('العملة الافتراضية', currency),
            _infoRow('الفرع النشط حالياً', branch?.displayName ?? '-'),
            if (user != null && user.canSwitchBranch && user.branches.length > 1) ...[
              const SizedBox(height: 10),
              POutlinedButton(
                onPressed: () => showSheet(context, const BranchSwitcherSheet()),
                child: const Text('تغيير الفرع النشط'),
              ),
            ],
          ]),
        ),
        if (user != null) ...[
          const SectionTitle('الأمان والحساب'),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _infoRow('المستخدم', user.name),
              _infoRow('البريد الإلكتروني', user.email),
              _infoRow('الصلاحية', user.primaryRole.labelAr),
              const SizedBox(height: 12),
              POutlinedButton(
                onPressed: () => showSheet(context, const ChangePasswordSheet()),
                child: const Text('تغيير كلمة المرور'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('تسجيل الخروج من كل الأجهزة'),
                      content: const Text('سيتم إبطال جميع رموز الدخول النشطة لحسابك على كافة الهواتف والأجهزة. متابعة؟'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                        PFilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            minimumSize: const Size(110, 44),
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تأكيد'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await ref.read(authControllerProvider.notifier).signOut(allDevices: true);
                  }
                },
                icon: const Icon(Icons.phonelink_erase_rounded, color: AppColors.danger),
                label: const Text('تسجيل الخروج من جميع الأجهزة', style: TextStyle(color: AppColors.danger)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(k, style: const TextStyle(color: Colors.black54, fontSize: 13))),
          Flexible(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink))),
        ]),
      );
}

/// Branch switcher bottom sheet (`كل الفروع` + user's permitted branches).
class BranchSwitcherSheet extends ConsumerWidget {
  const BranchSwitcherSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final current = ref.watch(selectedBranchProvider);
    if (user == null) return const SizedBox.shrink();

    Future<void> pick(BranchSelection sel) async {
      await ref.read(authControllerProvider.notifier).selectBranch(sel);
      if (context.mounted) Navigator.pop(context);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('اختر الفرع النشط', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('يتم تصفية كافة الحسابات والبونات والخزائن حسب الفرع المختار',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 14),
        if (user.canSwitchBranch)
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            tileColor: (current?.isAll ?? false) ? AppColors.blueTint : Colors.white,
            leading: const Icon(Icons.public_rounded, color: AppColors.blue),
            title: const Text('كل الفروع (عرض موحّد)', style: TextStyle(fontWeight: FontWeight.w800)),
            trailing: (current?.isAll ?? false) ? const Icon(Icons.check_circle, color: AppColors.blue) : null,
            onTap: () => pick(const BranchSelection(isAll: true)),
          ),
        const SizedBox(height: 6),
        for (final b in user.branches) ...[
          ListTile(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            tileColor: (!((current?.isAll) ?? true) && current?.branch?.id == b.id) ? AppColors.blueTint : Colors.white,
            leading: const Icon(Icons.factory_rounded, color: AppColors.navy),
            title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: b.code.isEmpty ? null : Text('كود الفرع: ${b.code}', style: const TextStyle(fontSize: 11)),
            trailing: (!((current?.isAll) ?? true) && current?.branch?.id == b.id)
                ? const Icon(Icons.check_circle, color: AppColors.blue)
                : null,
            onTap: () => pick(BranchSelection(branch: b)),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }
}

/// Change password sheet connected to `POST /api/v1/auth/change-password`.
class ChangePasswordSheet extends ConsumerStatefulWidget {
  const ChangePasswordSheet({super.key});

  @override
  ConsumerState<ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<ChangePasswordSheet> {
  final _cur = TextEditingController();
  final _next = TextEditingController();
  final _conf = TextEditingController();

  @override
  void dispose() {
    _cur.dispose();
    _next.dispose();
    _conf.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'تغيير كلمة المرور',
        button: 'تحديث كلمة المرور',
        onSave: () {
          if (_next.text != _conf.text) {
            throw 'تأكيد كلمة المرور الجديدة غير متطابق.';
          }
          return ref.read(authControllerProvider.notifier).changePassword(
                currentPassword: _cur.text,
                newPassword: _next.text,
                confirmPassword: _conf.text,
              );
        },
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _cur,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
              validator: (v) => (v == null || v.isEmpty) ? 'مطلوب' : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _next,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (6 أحرف فأكثر)'),
              validator: (v) => (v == null || v.length < 6) ? '6 أحرف على الأقل' : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextFormField(
              controller: _conf,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة'),
              validator: (v) => v != _next.text ? 'كلمتا المرور غير متطابقتين' : null,
            ),
          ),
        ],
      );
}
