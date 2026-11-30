import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/server_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../settings/server_settings_sheet.dart';
import '../data/auth_repository.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cfg = ref.read(serverConfigProvider);
    if (!cfg.isConfigured) {
      final saved = await showSheet<bool>(context, const ServerSettingsSheet());
      if (saved != true || !ref.read(serverConfigProvider).isConfigured) return;
    }

    if (!_form.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) setState(() => _error = AuthControllerNotifier.messageFor(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(serverConfigProvider);

    return AuthShell(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text(
            'تسجيل الدخول',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.ink),
          ),
          const SizedBox(height: 6),
          const Text(
            'أدخل بيانات حسابك في نظام إدارة المحطة للمتابعة',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
          const SizedBox(height: 16),

          // Interactive Server URL Status Banner
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => showSheet(context, const ServerSettingsSheet()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cfg.isConfigured ? AppColors.blueTint : AppColors.orangeTint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: cfg.isConfigured
                      ? AppColors.blue.withValues(alpha: .3)
                      : AppColors.warning.withValues(alpha: .4),
                ),
              ),
              child: Row(children: [
                Icon(
                  cfg.isConfigured ? Icons.cloud_done_rounded : Icons.warning_amber_rounded,
                  size: 20,
                  color: cfg.isConfigured ? AppColors.blue : AppColors.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      cfg.isConfigured ? 'السيرفر المتصل (اضغط للتعديل)' : 'لم يتم تحديد رابط السيرفر بعد',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cfg.isConfigured ? AppColors.blue : AppColors.warning,
                      ),
                    ),
                    Text(
                      cfg.displayHost,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                  ]),
                ),
                const Icon(Icons.edit_outlined, size: 18, color: AppColors.navy),
              ]),
            ),
          ),

          const SizedBox(height: 18),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'البريد الإلكتروني',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) {
              final s = v?.trim() ?? '';
              if (s.isEmpty) return 'أدخل البريد الإلكتروني';
              return s.contains('@') ? null : 'صيغة البريد غير صحيحة';
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            textDirection: TextDirection.ltr,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: (v) => (v == null || v.isEmpty) ? 'أدخل كلمة المرور' : null,
          ),
          const SizedBox(height: 16),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.danger, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          PFilledButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  )
                : const Text('تسجيل الدخول'),
          ),
          const SizedBox(height: 14),
          TextButton.icon(
            onPressed: () => showSheet(context, const ServerSettingsSheet()),
            icon: const Icon(Icons.settings_ethernet_rounded, size: 18),
            label: const Text('إعداد أو تغيير رابط سيرفر المحطة'),
          ),
        ]),
      ),
    );
  }
}
