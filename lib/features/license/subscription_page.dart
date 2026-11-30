import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/config/server_config.dart';
import '../../core/license/license.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../auth/data/auth_repository.dart';

class SubscriptionPage extends ConsumerWidget {
  const SubscriptionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lic = ref.watch(licenseProvider);
    final user = ref.watch(currentUserProvider);
    final plant = ref.watch(plantNameProvider);
    final cfg = ref.watch(serverConfigProvider);

    return NavyScaffold(
      title: 'حالة الترخيص والوحدات',
      onRefresh: () => ref.read(authControllerProvider.notifier).refreshProfile(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          accent: AppColors.success,
          child: Column(children: [
            const Icon(Icons.verified_rounded, size: 48, color: AppColors.success),
            const SizedBox(height: 8),
            Text(plant, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.navy)),
            const SizedBox(height: 4),
            Text(
              'متصل بسيرفر: ${cfg.displayHost}',
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            if (user != null) ...[
              const SizedBox(height: 6),
              Pill('الدور الوظيفي: ${user.primaryRole.labelAr}', AppColors.blue),
            ],
          ]),
        ),
        const SectionTitle('الوحدات المفعّلة في ترخيص السيرفر'),
        for (final f in kFeatures)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            accent: lic.has(f.slug) ? AppColors.success : null,
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: lic.has(f.slug) ? AppColors.greenTint : AppColors.lightGray,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(f.icon, color: lic.has(f.slug) ? AppColors.success : Colors.black38),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(f.desc, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
              ),
              Pill(lic.has(f.slug) ? 'مفعّلة' : 'غير مفعّلة', lic.has(f.slug) ? AppColors.success : Colors.black45),
            ]),
          ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'يتم التحكم في تفعيل الوحدات الإضافية مركزياً من لوحة تحكم إدارة النظام (الترخيص) على السيرفر، وتنعكس تلقائياً في التطبيق.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        if (Navigator.of(context).canPop())
          POutlinedButton(onPressed: () => context.pop(), child: const Text('رجوع')),
      ]),
    );
  }
}
