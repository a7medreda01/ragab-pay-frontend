import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/services/account_service.dart';
import '../../../data/services/auth_service.dart';
import '../../../shared/widgets/ragab_image.dart';

/// Matches `src/app/account/account-profile.ts` & `.html`:
/// - Profile hero card with uploadable avatar photo (`POST /api/v1/account/phone/profile-image`)
/// - Editable phone number (`GET/PUT /api/v1/account/phone`)
/// - Quick links to Trips, Favorites, Notifications, Verification/KYC, Support, Corporate Contracts,
///   and Host Portal (`/host`)
class AccountProfileScreen extends ConsumerStatefulWidget {
  const AccountProfileScreen({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  ConsumerState<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends ConsumerState<AccountProfileScreen> {
  final _phoneCtrl = TextEditingController();
  bool _phoneReady = false;
  bool _phoneBusy = false;
  bool _phoneSaved = false;
  bool _phoneFailed = false;
  bool _photoBusy = false;
  bool _photoFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPhone());
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPhone() async {
    if (!ref.read(authProvider).isAuthenticated) return;
    setState(() => _phoneFailed = false);
    try {
      final phone = await ref.read(accountServiceProvider).getPhone();
      if (!mounted) return;
      _phoneCtrl.text = phone;
      setState(() => _phoneReady = true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _phoneFailed = true);
    }
  }

  Future<void> _savePhone() async {
    if (_phoneBusy || !_phoneReady) return;
    setState(() {
      _phoneBusy = true;
      _phoneFailed = false;
      _phoneSaved = false;
    });
    try {
      final saved = await ref.read(accountServiceProvider).savePhone(_phoneCtrl.text.trim());
      if (!mounted) return;
      _phoneCtrl.text = saved;
      setState(() {
        _phoneSaved = true;
        _phoneBusy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phoneFailed = true;
        _phoneBusy = false;
      });
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    if (_photoBusy) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() {
      _photoBusy = true;
      _photoFailed = false;
    });
    try {
      final url = await ref
          .read(accountServiceProvider)
          .uploadProfileImage(File(picked.path));
      if (!mounted) return;
      if (url.isNotEmpty) {
        ref.read(authProvider.notifier).updateProfileImage(url);
      }
      setState(() => _photoBusy = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _photoBusy = false;
        _photoFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);
    final user = auth.user;

    if (user == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIcon(AppIconName.person, size: 42, color: AppColors.blue),
              const SizedBox(height: 12),
              Text(
                i18n.text('account.loginHint'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14.5, color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => context.push('/account/login?returnUrl=%2Faccount'),
                child: Text(i18n.text('account.login')),
              ),
            ],
          ),
        ),
      );
    }

    final hasPhoto = user.profileImageUrl != null && user.profileImageUrl!.trim().isNotEmpty;

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        // Profile Hero Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: _photoBusy ? null : _pickAndUploadPhoto,
                    child: Stack(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: const BoxDecoration(
                            color: AppColors.navy,
                            shape: BoxShape.circle,
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: hasPhoto
                              ? RagabImage(
                                  url: user.profileImageUrl!,
                                  width: 62,
                                  height: 62,
                                  fit: BoxFit.cover,
                                )
                              : Text(
                                  user.initial,
                                  style: const TextStyle(
                                    fontSize: 23,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.surface,
                                  ),
                                ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: AppColors.blue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            alignment: Alignment.center,
                            child: _photoBusy
                                ? const SizedBox(
                                    width: 11,
                                    height: 11,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.camera_alt_rounded,
                                    size: 13, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          i18n.text('account.profile'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.blue,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          i18n.text('account.welcome', {'name': user.firstName}),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.email,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (_photoFailed) ...[
                const SizedBox(height: 8),
                Text(
                  i18n.isArabic ? 'تعذر رفع الصورة الشخصية.' : 'Could not upload profile photo.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.errorText),
                ),
              ],
              const SizedBox(height: 14),
              // Phone section
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phoneCtrl,
                      enabled: _phoneReady && !_phoneBusy,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: i18n.isArabic ? 'رقم الهاتف' : 'Phone number',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton(
                      onPressed: (_phoneReady && !_phoneBusy) ? _savePhone : null,
                      child: Text(
                        _phoneBusy
                            ? '...'
                            : (i18n.isArabic ? 'حفظ' : 'Save'),
                      ),
                    ),
                  ),
                ],
              ),
              if (_phoneSaved) ...[
                const SizedBox(height: 6),
                Text(
                  i18n.isArabic ? 'تم حفظ رقم الهاتف بنجاح.' : 'Phone number saved.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.verifiedText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              if (_phoneFailed) ...[
                const SizedBox(height: 6),
                Text(
                  i18n.text('account.invalidPhone'),
                  style: const TextStyle(fontSize: 12.5, color: AppColors.errorText),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => ref.read(i18nProvider.notifier).toggleLanguage(),
                      icon: const AppIcon(AppIconName.globe, size: 16, color: AppColors.blue),
                      label: Text(
                        i18n.isArabic ? 'English (EN)' : 'العربية (AR)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).logout();
                        if (context.mounted) {
                          context.go('/account/login');
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.errorText,
                        side: const BorderSide(color: AppColors.errorBorder),
                      ),
                      child: Text(i18n.text('account.logout')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Quick Links Section
        Text(
          i18n.text('account.quickLinks'),
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),

        if (auth.isHost)
          _ProfileLinkTile(
            icon: AppIconName.home,
            title: i18n.text('owner.dashboard'),
            subtitle: i18n.text('account.hostHint'),
            highlight: true,
            onTap: () => context.push('/host'),
          ),
        _ProfileLinkTile(
          icon: AppIconName.trips,
          title: i18n.text('nav.trips'),
          subtitle: i18n.text('account.tripsHint'),
          onTap: () => context.go('/trips'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.heart,
          title: i18n.text('favorites.title'),
          subtitle: i18n.text('account.favoritesHint'),
          onTap: () => context.push('/favorites'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.priceTag,
          title: i18n.text('offers.title'),
          subtitle: i18n.isArabic ? 'عروض الأسعار والمفاوضات' : 'Price offers & negotiations',
          onTap: () => context.go('/offers'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.bell,
          title: i18n.text('notice.title'),
          subtitle: i18n.text('account.notificationsHint'),
          onTap: () => context.push('/account/notifications'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.check,
          title: i18n.text('kyc.title'),
          subtitle: i18n.text('account.verificationHint'),
          onTap: () => context.push('/account/verification'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.messages,
          title: i18n.text('support.title'),
          subtitle: i18n.text('dispute.incoming'),
          onTap: () => context.push('/support'),
        ),
        _ProfileLinkTile(
          icon: AppIconName.ticket,
          title: i18n.text('corporate.title'),
          subtitle: i18n.text('corporate.agreements'),
          onTap: () => context.push('/corporate/contracts'),
        ),
      ],
    );
  }
}

class _ProfileLinkTile extends StatelessWidget {
  const _ProfileLinkTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final AppIconName icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: highlight ? AppColors.surfaceTint : AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(
          color: highlight ? AppColors.blue : AppColors.lineCard,
        ),
        boxShadow: AppShadows.card,
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.cardRadius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: highlight ? AppColors.blue : AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: AppIcon(
                  icon,
                  size: 20,
                  color: highlight ? AppColors.surface : AppColors.blue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const AppIcon(
                AppIconName.forward,
                size: 18,
                color: AppColors.muted,
                matchTextDirection: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
