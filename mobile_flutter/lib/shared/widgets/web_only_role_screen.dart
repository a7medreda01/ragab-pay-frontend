import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/i18n/i18n_service.dart';
import '../../core/icons/app_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/services/auth_service.dart';

/// Shown when an `Admin`, `Finance`, or `Support` account signs in on mobile,
/// per scope agreement: staff panels remain web-only.
class WebOnlyRoleScreen extends ConsumerStatefulWidget {
  const WebOnlyRoleScreen({super.key});

  @override
  ConsumerState<WebOnlyRoleScreen> createState() => _WebOnlyRoleScreenState();
}

class _WebOnlyRoleScreenState extends ConsumerState<WebOnlyRoleScreen> {
  bool _signingOut = false;

  Future<void> _logout() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);
    final isAr = i18n.isArabic;

    final staffRoles = (auth.user?.roles ?? const <String>[])
        .where((r) => r == 'Admin' || r == 'Finance' || r == 'Support')
        .join(' • ');

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.cardRadius,
                  border: Border.all(color: AppColors.lineCard),
                  boxShadow: AppShadows.card,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/logo-blue.png',
                      height: 44,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 20),
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.verifiedBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: AppIcon(
                          AppIconName.screen,
                          size: 30,
                          color: AppColors.blue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      isAr
                          ? 'هذه اللوحة متاحة على الويب فقط'
                          : 'This dashboard is available on web only',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isAr
                          ? 'تطبيق الموبايل مخصّص لحسابات الضيوف والمضيفين فقط. يرجى استخدام لوحة الإدارة أو المالية أو الدعم الفني من متصفح الويب.'
                          : 'The mobile app is dedicated to Guest and Host accounts only. Please use the web portal for Admin, Finance, or Support operations.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: AppColors.muted,
                      ),
                    ),
                    if (staffRoles.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: AppRadius.pillRadius,
                        ),
                        child: Text(
                          '${auth.user?.email ?? ''} ($staffRoles)',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navy,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _signingOut ? null : _logout,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: Text(
                          _signingOut
                              ? (isAr ? 'جاري تسجيل الخروج…' : 'Signing out…')
                              : i18n.text('account.logout'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => ref.read(i18nProvider.notifier).toggleLanguage(),
                      child: Text(isAr ? 'Switch to English' : 'التبديل للعربية'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
